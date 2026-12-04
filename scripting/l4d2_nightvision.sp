/*
 * Copyright (c) 2026 Faolan Grey
 * SPDX-License-Identifier: MIT
 * Dynamic light implementation adapted from L4D2 Players (nightvision.inc).
 */

#include <sourcemod>
#include <sdktools>
#include <sdkhooks>

#pragma semicolon 1
#pragma newdecls required

#define SURVIVOR_TEAM 2
#define INPUT_COOLDOWN 0.45
#define NO_SHIFT_PRESS -1.0
#define DISTANCE_STEP 125.0
#define MAX_DISTANCE_LEVEL 8
#define MAX_DISTANCE (DISTANCE_STEP * MAX_DISTANCE_LEVEL)

public Plugin myinfo =
{
    name = "L4D2 Night Vision",
    author = "Faolan Grey",
    description = "Personal night vision for L4D2 Survivors",
    version = "1.0.0",
    url = "https://github.com/gofurry/l4d2-plugin-nightvision"
};

ConVar g_Enabled;
ConVar g_Distance;
ConVar g_DoubleTap;

int g_LightRef[MAXPLAYERS + 1];
int g_PersonalLevel[MAXPLAYERS + 1]; // Zero uses the server default.
bool g_ShiftDown[MAXPLAYERS + 1];
float g_LastShiftPress[MAXPLAYERS + 1];
float g_NextToggle[MAXPLAYERS + 1];
bool g_LateLoad;
bool g_MapActive;
bool g_RoundActive;

public APLRes AskPluginLoad2(Handle myself, bool late, char[] error, int errorLength)
{
    if (GetEngineVersion() != Engine_Left4Dead2)
    {
        strcopy(error, errorLength, "L4D2 Night Vision only supports Left 4 Dead 2.");
        return APLRes_SilentFailure;
    }

    g_LateLoad = late;
    return APLRes_Success;
}

public void OnPluginStart()
{
    for (int client = 1; client <= MaxClients; client++)
    {
        g_LightRef[client] = INVALID_ENT_REFERENCE;
        g_LastShiftPress[client] = NO_SHIFT_PRESS;
        if (IsHuman(client))
        {
            g_ShiftDown[client] = (GetClientButtons(client) & IN_SPEED) != 0;
        }
    }

    g_Enabled = CreateConVar("sm_nv_enabled", "1", "Enable personal night vision.",
        0, true, 0.0, true, 1.0);
    g_Distance = CreateConVar("sm_nv_distance", "500.0", "Default night vision light distance.",
        0, true, DISTANCE_STEP, true, MAX_DISTANCE);
    g_DoubleTap = CreateConVar("sm_nv_doubletap", "0.30", "Double-tap window in seconds.",
        0, true, 0.01);
    g_Enabled.AddChangeHook(OnEnabledChanged);
    g_Distance.AddChangeHook(OnDistanceChanged);
    AutoExecConfig(true, "l4d2_nightvision");

    RegConsoleCmd("sm_nv", Command_NightVision, "Toggle personal night vision.");
    RegConsoleCmd("sm_nvmenu", Command_NightVisionMenu, "Open the personal night vision menu.");

    HookEvent("player_death", Event_PlayerDeath);
    HookEvent("player_team", Event_PlayerTeam);
    HookEvent("player_bot_replace", Event_PlayerBotReplace);
    HookEvent("round_start", Event_RoundStart, EventHookMode_PostNoCopy);
    HookEvent("round_end", Event_RoundEnd, EventHookMode_PostNoCopy);
    HookEvent("map_transition", Event_RoundEnd, EventHookMode_PostNoCopy);
}

public void OnMapStart()
{
    g_MapActive = true;
    // The first round can start before SourceMod calls OnMapStart.
    g_RoundActive = !g_LateLoad || GameRules_GetProp("m_bIsTransitioningToNextMap") == 0;
    g_LateLoad = false;
}

public void OnMapEnd()
{
    g_MapActive = false;
    g_RoundActive = false;
    ClearAllLights();
}

public void OnPluginEnd()
{
    ClearAllLights();
}

public void OnClientDisconnect(int client)
{
    ClearClientLight(client);
    g_PersonalLevel[client] = 0;
    g_ShiftDown[client] = false;
    g_NextToggle[client] = 0.0;
}

public Action Command_NightVision(int client, int args)
{
    ToggleNightVision(client);
    return Plugin_Handled;
}

public Action Command_NightVisionMenu(int client, int args)
{
    if (CanToggle(client))
    {
        ShowNightVisionMenu(client);
    }
    return Plugin_Handled;
}

void ShowNightVisionMenu(int client)
{
    float distance = GetLightDistance(client);
    bool active = EntRefToEntIndex(g_LightRef[client]) != INVALID_ENT_REFERENCE;
    Menu menu = new Menu(HandleNightVisionMenu);
    menu.SetTitle("Night Vision\nRange: %.1f%s", distance, g_PersonalLevel[client] == 0 ? " (server default)" : "");
    menu.AddItem("toggle", active ? "Turn off" : "Turn on");
    menu.AddItem("increase", "Increase range", distance < MAX_DISTANCE ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
    menu.AddItem("decrease", "Decrease range", distance > DISTANCE_STEP ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
    menu.AddItem("default", "Use server default", g_PersonalLevel[client] == 0 ? ITEMDRAW_DISABLED : ITEMDRAW_DEFAULT);
    menu.Display(client, 20);
}

public int HandleNightVisionMenu(Menu menu, MenuAction action, int client, int item)
{
    if (action == MenuAction_End)
    {
        delete menu;
        return 0;
    }
    if (action != MenuAction_Select || !CanToggle(client))
    {
        return 0;
    }

    char choice[12];
    menu.GetItem(item, choice, sizeof(choice));
    if (StrEqual(choice, "toggle"))
    {
        ToggleNightVision(client);
    }
    else
    {
        float distance = GetLightDistance(client);
        if (StrEqual(choice, "default"))
        {
            g_PersonalLevel[client] = 0;
        }
        else if (StrEqual(choice, "increase") && distance < MAX_DISTANCE)
        {
            g_PersonalLevel[client] = RoundToFloor(distance / DISTANCE_STEP) + 1;
        }
        else if (StrEqual(choice, "decrease") && distance > DISTANCE_STEP)
        {
            g_PersonalLevel[client] = RoundToCeil(distance / DISTANCE_STEP) - 1;
        }
        ApplyLightDistance(client);
    }

    ShowNightVisionMenu(client);
    return 0;
}

public Action OnPlayerRunCmd(int client, int &buttons, int &impulse, float vel[3], float angles[3],
    int &weapon, int &subtype, int &cmdnum, int &tickcount, int &seed, int mouse[2])
{
    bool shiftDown = (buttons & IN_SPEED) != 0;
    bool pressed = shiftDown && !g_ShiftDown[client];
    g_ShiftDown[client] = shiftDown;
    if (!pressed || !CanToggle(client))
    {
        return Plugin_Continue;
    }

    float now = GetGameTime();
    if (now < g_NextToggle[client])
    {
        return Plugin_Continue;
    }

    if (g_LastShiftPress[client] != NO_SHIFT_PRESS && now - g_LastShiftPress[client] <= g_DoubleTap.FloatValue)
    {
        g_LastShiftPress[client] = NO_SHIFT_PRESS;
        ToggleNightVision(client);
    }
    else
    {
        g_LastShiftPress[client] = now;
    }

    return Plugin_Continue;
}

bool IsHuman(int client)
{
    return client > 0 && IsClientInGame(client) && !IsFakeClient(client);
}

bool CanToggle(int client)
{
    return g_MapActive && g_RoundActive && g_Enabled.BoolValue && IsHuman(client)
        && GetClientTeam(client) == SURVIVOR_TEAM && IsPlayerAlive(client);
}

void ToggleNightVision(int client)
{
    if (!CanToggle(client) || GetGameTime() < g_NextToggle[client])
    {
        return;
    }

    if (EntRefToEntIndex(g_LightRef[client]) != INVALID_ENT_REFERENCE)
    {
        ClearClientLight(client);
        PrintToChat(client, "[Night Vision] Disabled.");
    }
    else if (CreateLight(client))
    {
        PrintToChat(client, "[Night Vision] Enabled.");
    }
    else
    {
        return;
    }

    g_LastShiftPress[client] = NO_SHIFT_PRESS;
    g_NextToggle[client] = GetGameTime() + INPUT_COOLDOWN;
}

public void Event_PlayerDeath(Event event, const char[] name, bool dontBroadcast)
{
    RemovePlayerLight(event.GetInt("userid"));
}

public void Event_PlayerTeam(Event event, const char[] name, bool dontBroadcast)
{
    if (event.GetInt("team") != SURVIVOR_TEAM)
    {
        RemovePlayerLight(event.GetInt("userid"));
    }
}

public void Event_PlayerBotReplace(Event event, const char[] name, bool dontBroadcast)
{
    RemovePlayerLight(event.GetInt("player"));
}

public void Event_RoundStart(Event event, const char[] name, bool dontBroadcast)
{
    g_RoundActive = true;
}

public void Event_RoundEnd(Event event, const char[] name, bool dontBroadcast)
{
    g_RoundActive = false;
    ClearAllLights();
}

public void OnEnabledChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
    if (!convar.BoolValue)
    {
        ClearAllLights();
    }
}

public void OnDistanceChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
    for (int client = 1; client <= MaxClients; client++)
    {
        if (g_PersonalLevel[client] == 0)
        {
            ApplyLightDistance(client);
        }
    }
}

float GetLightDistance(int client)
{
    return g_PersonalLevel[client] == 0 ? g_Distance.FloatValue : g_PersonalLevel[client] * DISTANCE_STEP;
}

void ApplyLightDistance(int client)
{
    int entity = EntRefToEntIndex(g_LightRef[client]);
    if (entity != INVALID_ENT_REFERENCE)
    {
        SetVariantFloat(GetLightDistance(client));
        AcceptEntityInput(entity, "distance");
    }
}

bool CreateLight(int client)
{
    int entity = CreateEntityByName("light_dynamic");
    if (entity == -1)
    {
        LogError("Could not create the night vision light for %N.", client);
        return false;
    }

    char distance[16];
    FloatToString(GetLightDistance(client), distance, sizeof(distance));
    DispatchKeyValue(entity, "_light", "255 255 255 255");
    DispatchKeyValue(entity, "brightness", "1");
    DispatchKeyValue(entity, "style", "0");
    DispatchKeyValue(entity, "distance", distance);
    if (!DispatchSpawn(entity))
    {
        RemoveEntity(entity);
        LogError("Could not spawn the night vision light for %N.", client);
        return false;
    }
    ActivateEntity(entity);

    float origin[3];
    GetClientEyePosition(client, origin);
    TeleportEntity(entity, origin, NULL_VECTOR, NULL_VECTOR);
    SetVariantString("!activator");
    if (!AcceptEntityInput(entity, "SetParent", client, entity) || !SDKHookEx(entity, SDKHook_SetTransmit, OnLightTransmit))
    {
        RemoveEntity(entity);
        LogError("Could not attach or restrict the night vision light for %N.", client);
        return false;
    }

    g_LightRef[client] = EntIndexToEntRef(entity);
    AcceptEntityInput(entity, "TurnOn");
    return true;
}

public Action OnLightTransmit(int entity, int client)
{
    return g_LightRef[client] == EntIndexToEntRef(entity) ? Plugin_Continue : Plugin_Handled;
}

void RemovePlayerLight(int userid)
{
    int client = GetClientOfUserId(userid);
    if (client != 0)
    {
        ClearClientLight(client);
    }
}

void ClearClientLight(int client)
{
    int entity = EntRefToEntIndex(g_LightRef[client]);
    g_LightRef[client] = INVALID_ENT_REFERENCE;
    g_LastShiftPress[client] = NO_SHIFT_PRESS;
    if (entity != INVALID_ENT_REFERENCE)
    {
        RemoveEntity(entity);
    }
}

void ClearAllLights()
{
    for (int client = 1; client <= MaxClients; client++)
    {
        ClearClientLight(client);
        g_PersonalLevel[client] = 0;
    }
}
