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
#define FLARE_STOCK_MAX 2
#define CARRIED_FLARE_MODEL "models/props_lighting/light_flares.mdl"
#define THROWN_FLARE_MODEL "models/props_lighting/flashlight_dropped_01.mdl"
#define FLARE_PHYSICS_MODEL "models/props_junk/garbage_spraypaintcan01a_fullsheet.mdl"
#define FLARE_SPRITE "sprites/glow01.vmt"
#define FLARE_PARTICLE "flare_burning"
#define FLARE_SOUND "ambient/fire/fire_small_loop2.wav"
#define FLARE_ATTACHMENT "pills"
#define FLARE_SPEED 720.0
#define FLARE_LIFT 160.0
#define SOLID_BSP 1

public Plugin myinfo =
{
    name = "L4D2 Night Vision",
    author = "Faolan Grey",
    description = "Personal night vision and shared flare lighting for L4D2 Survivors",
    version = "1.0.0",
    url = "https://github.com/gofurry/l4d2-plugin-nightvision"
};

ConVar g_Enabled;
ConVar g_Distance;
ConVar g_DoubleTap;
ConVar g_FlareEnabled;
ConVar g_FlareRecharge;
ConVar g_FlareDuration;
ConVar g_CarryDistance;
ConVar g_ThrowDistance;

int g_LightRef[MAXPLAYERS + 1];
int g_PersonalLevel[MAXPLAYERS + 1]; // Zero uses the server default.
bool g_MenuOpen[MAXPLAYERS + 1];
bool g_ShiftDown[MAXPLAYERS + 1];
float g_LastShiftPress[MAXPLAYERS + 1];
float g_NextMenuToggle[MAXPLAYERS + 1];
bool g_LateLoad;
bool g_MapActive;
bool g_RoundActive;

int g_CarriedRef[MAXPLAYERS + 1];
bool g_ShowCarriedFlare[MAXPLAYERS + 1];
static const char g_PaletteNames[][] = {"暖橙", "红橙", "白橙"};
static const char g_PaletteRGB[][] = {"255 165 75", "255 65 30", "255 225 180"};

enum struct FlareSupply
{
    int count;
    float nextRefill;
    int color;
}

StringMap g_FlareSupply; // Engine user IDs survive changelevel and identify a connection.

enum struct Flare
{
    int rootRef; // First field is the ArrayList lookup key.
    int modelRef; // The thrown flare's visual model, when separate from the root.
    int lightRef;
    int spriteRef;
    int particleRef;
    int carrier; // Only carried flares are associated with a client slot.
    Handle expiry;
}

ArrayList g_Flares;
bool g_FlareModelsReady;
bool g_FlarePhysicsModelReady;
bool g_FlareParticleReady;
static const float g_CarriedFlareTip[3] = {1.08, 1.46, 0.60}; // Long rod's exposed end, in model space.
static const float g_ThrownFlareTip[3] = {0.0, 5.2, 1.65}; // Stock flashlight lens, in model space.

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
    g_Flares = new ArrayList(sizeof(Flare));
    g_FlareSupply = new StringMap();
    for (int client = 1; client <= MaxClients; client++)
    {
        g_LightRef[client] = INVALID_ENT_REFERENCE;
        g_LastShiftPress[client] = NO_SHIFT_PRESS;
        if (IsHuman(client))
        {
            g_ShiftDown[client] = (GetClientButtons(client) & IN_SPEED) != 0;
        }
    }

    g_Enabled = CreateConVar("sm_nv_enabled", "1", "Enable the night vision menu, personal lights and flares.",
        0, true, 0.0, true, 1.0);
    g_Distance = CreateConVar("sm_nv_distance", "500.0", "Default night vision light distance.",
        0, true, DISTANCE_STEP, true, MAX_DISTANCE);
    g_DoubleTap = CreateConVar("sm_nv_doubletap", "0.30", "Double-tap window in seconds.",
        0, true, 0.01);
    g_FlareEnabled = CreateConVar("sm_nv_flare_enabled", "1", "Enable carried and thrown flares.",
        0, true, 0.0, true, 1.0);
    g_FlareRecharge = CreateConVar("sm_nv_flare_recharge", "600.0", "Seconds per flare resupply cycle.",
        0, true, 1.0);
    g_FlareDuration = CreateConVar("sm_nv_flare_duration", "120.0", "Lifetime of each new flare in seconds.",
        0, true, 1.0);
    g_CarryDistance = CreateConVar("sm_nv_flare_carry_distance", "300.0", "Light radius of new carried flares.",
        0, true, 1.0);
    g_ThrowDistance = CreateConVar("sm_nv_flare_throw_distance", "500.0", "Light radius of new thrown flares.",
        0, true, 1.0);
    g_Enabled.AddChangeHook(OnEnabledChanged);
    g_Distance.AddChangeHook(OnDistanceChanged);
    g_FlareEnabled.AddChangeHook(OnFlareEnabledChanged);
    g_FlareRecharge.AddChangeHook(OnFlareRechargeChanged);
    AutoExecConfig(true, "l4d2_nightvision");

    RegConsoleCmd("sm_nv", Command_NightVision, "Open or close the night vision menu.");
    RegConsoleCmd("sm_nvpreview", Command_FlarePreview, "Show or hide your own carried flare model.");

    HookEvent("player_death", Event_PlayerDeath);
    HookEvent("player_team", Event_PlayerTeam);
    HookEvent("player_bot_replace", Event_PlayerBotReplace);
    HookEvent("player_disconnect", Event_PlayerDisconnect, EventHookMode_Pre);
    HookEvent("round_start", Event_RoundStart, EventHookMode_PostNoCopy);
    HookEvent("round_end", Event_RoundEnd, EventHookMode_PostNoCopy);
    HookEvent("map_transition", Event_RoundEnd, EventHookMode_PostNoCopy);
}

public void OnMapStart()
{
    PrecacheFlareAssets();
    g_MapActive = true;
    // The first round can start before SourceMod calls OnMapStart.
    g_RoundActive = !g_LateLoad || GameRules_GetProp("m_bIsTransitioningToNextMap") == 0;
    g_LateLoad = false;
}

public void OnMapEnd()
{
    g_MapActive = false;
    g_RoundActive = false;
    ClearRoundEffects();
    for (int client = 1; client <= MaxClients; client++)
    {
        g_NextMenuToggle[client] = 0.0;
    }
}

public void OnPluginEnd()
{
    ClearRoundEffects();
    delete g_Flares;
    delete g_FlareSupply;
}

public void OnClientDisconnect(int client)
{
    ClearPlayerEffects(client);
    g_PersonalLevel[client] = 0;
    g_ShiftDown[client] = false;
    g_NextMenuToggle[client] = 0.0;
}

// Menu and input

public Action Command_NightVision(int client, int args)
{
    ToggleNightVisionMenu(client);
    return Plugin_Handled;
}

public Action Command_FlarePreview(int client, int args)
{
    if (!IsHuman(client))
    {
        return Plugin_Handled;
    }
    if (g_CarriedRef[client] == 0 || EntRefToEntIndex(g_CarriedRef[client]) == INVALID_ENT_REFERENCE)
    {
        PrintToChat(client, "[夜视仪] 请先携带照明弹再开启预览。");
        return Plugin_Handled;
    }
    g_ShowCarriedFlare[client] = !g_ShowCarriedFlare[client];
    PrintToChat(client, g_ShowCarriedFlare[client] ? "[夜视仪] 携带模型预览已开启。" : "[夜视仪] 携带模型预览已关闭。");
    return Plugin_Handled;
}

void ToggleNightVisionMenu(int client)
{
    float now = GetGameTime();
    if (!CanToggle(client) || now < g_NextMenuToggle[client])
    {
        return;
    }

    if (g_MenuOpen[client])
    {
        CloseNightVisionMenu(client);
    }
    else if (GetClientMenu(client) == MenuSource_None)
    {
        ShowNightVisionMenu(client);
        if (!g_MenuOpen[client])
        {
            return;
        }
    }
    else
    {
        return;
    }

    g_LastShiftPress[client] = NO_SHIFT_PRESS;
    g_NextMenuToggle[client] = now + INPUT_COOLDOWN;
}

void CloseNightVisionMenu(int client)
{
    if (!g_MenuOpen[client])
    {
        return;
    }
    g_MenuOpen[client] = false;
    if (IsClientInGame(client) && GetClientMenu(client) == MenuSource_RawPanel)
    {
        CancelClientMenu(client);
        HideNightVisionPanel(client);
    }
}

void HideNightVisionPanel(int client)
{
    // SourceMod cancels the server-side panel without clearing the client's HUD.
    Handle message = StartMessageOne("ShowMenu", client, USERMSG_RELIABLE | USERMSG_BLOCKHOOKS);
    if (message != null)
    {
        BfWrite buffer = UserMessageToBfWrite(message);
        buffer.WriteShort(0);
        buffer.WriteChar(0);
        buffer.WriteByte(0);
        buffer.WriteString("");
        EndMessage();
    }
}

void ShowNightVisionMenu(int client)
{
    float now = GetTickedTime();
    FlareSupply supply;
    char supplyKey[12];
    ReadFlareSupply(client, supplyKey, supply, now);
    float distance = GetLightDistance(client);
    bool active = EntRefToEntIndex(g_LightRef[client]) != INVALID_ENT_REFERENCE;
    bool canThrow = g_FlareEnabled.BoolValue && supply.count > 0;
    bool carrying = EntRefToEntIndex(g_CarriedRef[client]) > MaxClients;
    Panel panel = new Panel();
    panel.SetTitle("夜视仪");
    char line[80];
    Format(line, sizeof(line), "照明范围：%.1f", distance);
    panel.DrawText(line);
    Format(line, sizeof(line), "照明弹储备：%d/%d", supply.count, FLARE_STOCK_MAX);
    panel.DrawText(line);
    if (!g_FlareEnabled.BoolValue)
    {
        panel.DrawText("照明弹功能已关闭");
    }
    else if (supply.count == FLARE_STOCK_MAX)
    {
        panel.DrawText("储备已满");
    }
    else
    {
        int seconds = RoundToCeil(supply.nextRefill - now);
        Format(line, sizeof(line), "下次补给：%d:%02d", seconds / 60, seconds % 60);
        panel.DrawText(line);
    }

    panel.DrawText(" ");
    panel.DrawItem(active ? "关闭夜视仪" : "开启夜视仪");
    panel.DrawItem("增大照明范围", distance < MAX_DISTANCE ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
    panel.DrawItem("减小照明范围", distance > DISTANCE_STEP ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
    panel.DrawItem("恢复默认范围", g_PersonalLevel[client] != 0 ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
    panel.DrawItem(carrying ? "携带照明弹（携带中）" : "携带照明弹",
        canThrow && !carrying ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
    panel.DrawItem("发射照明弹", canThrow ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
    Format(line, sizeof(line), "照明弹颜色：%s", g_PaletteNames[supply.color]);
    panel.DrawItem(line);
    panel.DrawText(" ");
    panel.CurrentKey = 9;
    panel.DrawItem("关闭菜单");
    g_MenuOpen[client] = panel.Send(client, HandleNightVisionMenu, 20);
    delete panel;
}

public int HandleNightVisionMenu(Menu menu, MenuAction action, int client, int key)
{
    if (action == MenuAction_Select || action == MenuAction_Cancel)
    {
        g_MenuOpen[client] = false;
    }
    if (action != MenuAction_Select)
    {
        return 0;
    }
    if (key == 9 || !CanToggle(client))
    {
        HideNightVisionPanel(client);
        return 0;
    }

    switch (key)
    {
        case 1: ToggleNightVision(client);
        case 2, 3, 4: ChangePersonalRange(client, key);
        case 5, 6: UseFlare(client, key == 5);
        case 7: CycleFlareColor(client);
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
    if (now < g_NextMenuToggle[client])
    {
        return Plugin_Continue;
    }

    if (g_LastShiftPress[client] != NO_SHIFT_PRESS && now - g_LastShiftPress[client] <= g_DoubleTap.FloatValue)
    {
        g_LastShiftPress[client] = NO_SHIFT_PRESS;
        ToggleNightVisionMenu(client);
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
    if (EntRefToEntIndex(g_LightRef[client]) != INVALID_ENT_REFERENCE)
    {
        ClearClientLight(client);
        PrintToChat(client, "[夜视仪] 已关闭。");
    }
    else if (CreateLight(client))
    {
        PrintToChat(client, "[夜视仪] 已开启。");
    }
}

void ChangePersonalRange(int client, int key)
{
    float distance = GetLightDistance(client);
    if (key == 4)
    {
        g_PersonalLevel[client] = 0;
    }
    else if (key == 2 && distance < MAX_DISTANCE)
    {
        g_PersonalLevel[client] = RoundToFloor(distance / DISTANCE_STEP) + 1;
    }
    else if (key == 3 && distance > DISTANCE_STEP)
    {
        g_PersonalLevel[client] = RoundToCeil(distance / DISTANCE_STEP) - 1;
    }
    ApplyLightDistance(client);
}

public void Event_PlayerDeath(Event event, const char[] name, bool dontBroadcast)
{
    ClearPlayerEffectsByUserId(event.GetInt("userid"));
}

public void Event_PlayerTeam(Event event, const char[] name, bool dontBroadcast)
{
    if (event.GetInt("team") != SURVIVOR_TEAM)
    {
        ClearPlayerEffectsByUserId(event.GetInt("userid"));
    }
}

public void Event_PlayerBotReplace(Event event, const char[] name, bool dontBroadcast)
{
    ClearPlayerEffectsByUserId(event.GetInt("player"));
}

public void Event_PlayerDisconnect(Event event, const char[] name, bool dontBroadcast)
{
    // SourceMod also forwards OnClientDisconnect to clients retained across changelevel.
    char key[12];
    IntToString(event.GetInt("userid"), key, sizeof(key));
    g_FlareSupply.Remove(key);
}

public void Event_RoundStart(Event event, const char[] name, bool dontBroadcast)
{
    g_RoundActive = true;
}

public void Event_RoundEnd(Event event, const char[] name, bool dontBroadcast)
{
    g_RoundActive = false;
    ClearRoundEffects();
}

public void OnEnabledChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
    if (!convar.BoolValue)
    {
        ClearRoundEffects();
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

void ClearPlayerEffectsByUserId(int userid)
{
    int client = GetClientOfUserId(userid);
    if (client != 0)
    {
        ClearPlayerEffects(client);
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

void ClearPlayerEffects(int client)
{
    CloseNightVisionMenu(client);
    ClearClientLight(client);
    ClearFlare(g_CarriedRef[client]);
}

void ClearRoundEffects()
{
    for (int client = 1; client <= MaxClients; client++)
    {
        CloseNightVisionMenu(client);
        ClearClientLight(client);
        g_PersonalLevel[client] = 0;
    }
    ClearAllFlares();
}

// Flare stock and configuration

void ReadFlareSupply(int client, char key[12], FlareSupply supply, float now)
{
    IntToString(GetClientUserId(client), key, sizeof(key));
    if (!g_FlareSupply.GetArray(key, supply, sizeof(FlareSupply)))
    {
        supply.count = FLARE_STOCK_MAX;
        return;
    }
    RefreshFlareStock(supply, now, g_FlareRecharge.FloatValue);
}

void RefreshFlareStock(FlareSupply supply, float now, float period)
{
    while (supply.nextRefill > 0.0 && supply.nextRefill <= now)
    {
        supply.count++;
        supply.nextRefill = supply.count == FLARE_STOCK_MAX ? 0.0 : supply.nextRefill + period;
    }
}

public void OnFlareRechargeChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
    // Settle elapsed cycles at the old rate and keep the current deadline.
    float now = GetTickedTime();
    float period = StringToFloat(oldValue);
    StringMapSnapshot keys = g_FlareSupply.Snapshot();
    FlareSupply supply;
    char key[12];
    for (int index = 0; index < keys.Length; index++)
    {
        keys.GetKey(index, key, sizeof(key));
        g_FlareSupply.GetArray(key, supply, sizeof(FlareSupply));
        RefreshFlareStock(supply, now, period);
        g_FlareSupply.SetArray(key, supply, sizeof(FlareSupply));
    }
    delete keys;
}

public void OnFlareEnabledChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
    if (!convar.BoolValue)
    {
        ClearAllFlares();
    }
}

void UseFlare(int client, bool carry)
{
    FlareSupply supply;
    char key[12];
    ReadFlareSupply(client, key, supply, GetTickedTime());
    if (!g_FlareEnabled.BoolValue || supply.count == 0
        || (carry && EntRefToEntIndex(g_CarriedRef[client]) > MaxClients))
    {
        return;
    }

    bool blocked = false;
    if (!CreateFlare(client, carry, supply.color, blocked))
    {
        if (blocked)
        {
            PrintToChat(client, "[夜视仪] 发射位置被挡住，请远离障碍物。");
        }
        else
        {
            PrintToChat(client, carry ? "[夜视仪] 无法在后腰附着照明弹。" : "[夜视仪] 无法发射照明弹。");
        }
        return;
    }

    if (supply.count == FLARE_STOCK_MAX)
    {
        supply.nextRefill = GetTickedTime() + g_FlareRecharge.FloatValue;
    }
    supply.count--;
    g_FlareSupply.SetArray(key, supply, sizeof(FlareSupply));
}

void CycleFlareColor(int client)
{
    FlareSupply supply;
    char key[12];
    ReadFlareSupply(client, key, supply, GetTickedTime());
    supply.color = (supply.color + 1) % sizeof(g_PaletteNames);
    g_FlareSupply.SetArray(key, supply, sizeof(FlareSupply));
}

// Shared flare entities and cleanup

void PrecacheFlareAssets()
{
    int carriedModel = PrecacheModel(CARRIED_FLARE_MODEL);
    int thrownModel = PrecacheModel(THROWN_FLARE_MODEL);
    int sprite = PrecacheModel(FLARE_SPRITE);
    g_FlareModelsReady = carriedModel > 0 && thrownModel > 0 && sprite > 0;
    g_FlarePhysicsModelReady = PrecacheModel(FLARE_PHYSICS_MODEL) > 0;
    PrecacheSound(FLARE_SOUND);

    int table = FindStringTable("ParticleEffectNames");
    g_FlareParticleReady = false;
    if (table != INVALID_STRING_TABLE)
    {
        if (FindStringIndex(table, FLARE_PARTICLE) == INVALID_STRING_INDEX)
        {
            bool wasLocked = LockStringTables(false);
            AddToStringTable(table, FLARE_PARTICLE);
            LockStringTables(wasLocked);
        }
        g_FlareParticleReady = FindStringIndex(table, FLARE_PARTICLE) != INVALID_STRING_INDEX;
    }
}

bool CreateFlare(int client, bool carry, int color, bool &blocked)
{
    if (!g_FlareModelsReady)
    {
        return false;
    }

    Flare flare;
    float origin[3], velocity[3], angles[3];
    if (carry && !GetCarryOrigin(client, origin))
    {
        return false;
    }
    if (!carry && !GetThrowOrigin(client, origin, velocity, angles))
    {
        blocked = true;
        return false;
    }

    int carrier = 0;
    if (!carry)
    {
        flare.rootRef = CreateFlarePhysicsCarrier(origin, angles);
        if (flare.rootRef == 0)
        {
            return false;
        }
        carrier = EntRefToEntIndex(flare.rootRef);
    }
    int modelRef = CreateFlareModel(carry ? CARRIED_FLARE_MODEL : THROWN_FLARE_MODEL, origin, carrier);
    if (carry)
    {
        flare.rootRef = modelRef;
    }
    else
    {
        flare.modelRef = modelRef;
    }
    if (modelRef == 0)
    {
        LogError("Could not spawn the %s flare model.", carry ? CARRIED_FLARE_MODEL : THROWN_FLARE_MODEL);
        RemoveFlareParts(flare);
        return false;
    }
    int model = EntRefToEntIndex(modelRef);
    if (carry && !AttachCarriedFlare(model, client))
    {
        RemoveFlareParts(flare);
        return false;
    }
    GetEntPropVector(model, Prop_Data, "m_vecAbsOrigin", origin);
    float tip[3];
    tip = carry ? g_CarriedFlareTip : g_ThrownFlareTip;
    flare.lightRef = CreateFlareLight(model, origin, tip, color, carry ? g_CarryDistance.FloatValue : g_ThrowDistance.FloatValue);
    flare.spriteRef = CreateFlareSprite(model, origin, tip, color);
    if (g_FlareParticleReady)
    {
        flare.particleRef = CreateFlareParticle(model, origin, tip);
    }
    if (flare.lightRef == 0 || flare.spriteRef == 0)
    {
        LogError("Could not attach the flare light or sprite.");
        RemoveFlareParts(flare);
        return false;
    }
    if (carry && !SetCarriedFlareVisibility(client, flare))
    {
        RemoveFlareParts(flare);
        return false;
    }

    flare.expiry = CreateTimer(g_FlareDuration.FloatValue, Timer_FlareExpired, flare.rootRef);
    if (flare.expiry == null)
    {
        RemoveFlareParts(flare);
        return false;
    }
    if (carry)
    {
        flare.carrier = client;
        g_ShowCarriedFlare[client] = false;
        g_CarriedRef[client] = flare.rootRef;
    }
    else
    {
        StartThrownFlare(carrier, velocity);
    }
    g_Flares.PushArray(flare, sizeof(Flare));
    return true;
}

int CreateFlareModel(const char[] path, const float origin[3], int carrier)
{
    int entity = CreateEntityByName("prop_dynamic_override");
    if (entity == -1)
    {
        return 0;
    }
    DispatchKeyValue(entity, "model", path);
    DispatchKeyValue(entity, "solid", "0");
    int ref = SpawnFlarePart(entity, origin, carrier);
    if (ref != 0 && carrier != 0)
    {
        // The flashlight's +Y axis follows the can's +Z axis. Center the mesh on the can.
        TeleportEntity(entity, {0.0, 1.5, 0.0}, {0.0, 0.0, 90.0}, NULL_VECTOR);
    }
    return ref;
}

bool ParentFlarePart(int entity, int parent)
{
    SetVariantString("!activator");
    return AcceptEntityInput(entity, "SetParent", parent, entity);
}

int SpawnFlarePart(int entity, const float origin[3], int parent = 0, const float tip[3] = NULL_VECTOR)
{
    int ref = EntIndexToEntRef(entity);
    DispatchKeyValueVector(entity, "origin", origin);
    if (!DispatchSpawn(entity))
    {
        RemoveFlarePart(ref);
        return 0;
    }
    ActivateEntity(entity);
    if (parent != 0)
    {
        if (!ParentFlarePart(entity, parent))
        {
            RemoveFlarePart(ref);
            return 0;
        }
        TeleportEntity(entity, tip, NULL_VECTOR, NULL_VECTOR);
    }
    return ref;
}

int CreateFlareLight(int parent, const float origin[3], const float tip[3], int color, float radius)
{
    int entity = CreateEntityByName("light_dynamic");
    if (entity == -1)
    {
        return 0;
    }
    char value[24];
    Format(value, sizeof(value), "%s 255", g_PaletteRGB[color]);
    DispatchKeyValue(entity, "_light", value);
    DispatchKeyValue(entity, "brightness", "0");
    DispatchKeyValue(entity, "style", "0");
    FloatToString(radius, value, sizeof(value));
    DispatchKeyValue(entity, "distance", value);
    int ref = SpawnFlarePart(entity, origin, parent, tip);
    if (ref != 0)
    {
        AcceptEntityInput(entity, "TurnOn");
    }
    return ref;
}

int CreateFlareSprite(int parent, const float origin[3], const float tip[3], int color)
{
    int entity = CreateEntityByName("env_sprite");
    if (entity == -1)
    {
        return 0;
    }
    DispatchKeyValue(entity, "model", FLARE_SPRITE);
    DispatchKeyValue(entity, "rendercolor", g_PaletteRGB[color]);
    DispatchKeyValue(entity, "spawnflags", "1"); // Start on.
    DispatchKeyValue(entity, "rendermode", "5"); // Additive.
    DispatchKeyValue(entity, "renderamt", "110");
    DispatchKeyValue(entity, "scale", "0.16");
    return SpawnFlarePart(entity, origin, parent, tip);
}

int CreateFlareParticle(int parent, const float origin[3], const float tip[3])
{
    int entity = CreateEntityByName("info_particle_system");
    if (entity == -1)
    {
        return 0;
    }
    DispatchKeyValue(entity, "effect_name", FLARE_PARTICLE);
    int ref = SpawnFlarePart(entity, origin, parent, tip);
    if (ref != 0 && !AcceptEntityInput(entity, "Start"))
    {
        RemoveFlarePart(ref);
        return 0;
    }
    return ref;
}

void RemoveFlarePart(int ref)
{
    int entity = EntRefToEntIndex(ref);
    if (entity > MaxClients)
    {
        RemoveEntity(entity);
    }
}

void RemoveFlareParts(const Flare flare)
{
    RemoveFlarePart(flare.particleRef);
    RemoveFlarePart(flare.spriteRef);
    RemoveFlarePart(flare.lightRef);
    RemoveFlarePart(flare.modelRef);
    RemoveFlarePart(flare.rootRef);
}

void DestroyFlare(int index, bool cancelTimer = true)
{
    Flare flare;
    g_Flares.GetArray(index, flare, sizeof(Flare));
    g_Flares.Erase(index);
    if (flare.carrier != 0 && g_CarriedRef[flare.carrier] == flare.rootRef)
    {
        g_CarriedRef[flare.carrier] = 0;
        g_ShowCarriedFlare[flare.carrier] = false;
    }
    if (cancelTimer)
    {
        delete flare.expiry;
    }
    RemoveFlareParts(flare);
}

void ClearFlare(int ref)
{
    if (ref != 0)
    {
        int index = g_Flares.FindValue(ref);
        if (index != -1)
        {
            DestroyFlare(index);
        }
    }
}

void ClearAllFlares()
{
    for (int index = g_Flares.Length - 1; index >= 0; index--)
    {
        DestroyFlare(index);
    }
}

public Action Timer_FlareExpired(Handle timer, int ref)
{
    int index = g_Flares.FindValue(ref);
    if (index != -1)
    {
        DestroyFlare(index, false);
    }
    return Plugin_Stop;
}

// Carried flare

bool GetCarryOrigin(int client, float origin[3])
{
    int attachment = LookupEntityAttachment(client, FLARE_ATTACHMENT);
    float angles[3];
    return attachment > 0 && GetEntityAttachment(client, attachment, origin, angles);
}

bool AttachCarriedFlare(int entity, int client)
{
    if (!ParentFlarePart(entity, client))
    {
        return false;
    }
    SetVariantString(FLARE_ATTACHMENT);
    if (!AcceptEntityInput(entity, "SetParentAttachment"))
    {
        return false;
    }
    static const char models[][] = {
        "models/survivors/survivor_gambler.mdl",
        "models/survivors/survivor_coach.mdl",
        "models/survivors/survivor_mechanic.mdl",
        "models/survivors/survivor_producer.mdl",
        "models/survivors/survivor_namvet.mdl",
        "models/survivors/survivor_biker.mdl",
        "models/survivors/survivor_manager.mdl",
        "models/survivors/survivor_teenangst.mdl"
    };
    // Attachment-space offsets and angles fitted against each stock survivor's mesh.
    // The long rod sits outside the rear hip and the short pieces sit inside the mesh.
    static const float poses[][2][3] = {
        {{6.63, 2.06, 5.90}, {14.0, 124.0, -100.0}}, // Nick and models using the standard pose.
        {{5.72, 1.91, 6.70}, {22.0, 124.0, -100.0}}, // Coach
        {{5.61, 3.37, 8.22}, {22.0, 124.0, -107.0}}, // Ellis
        {{3.92, 0.34, 4.30}, {6.4, 131.0, -98.8}},   // Rochelle
        {{6.12, 2.10, 8.59}, {15.0, 120.0, -93.0}},  // Bill
        {{6.23, 2.25, 6.80}, {23.0, 112.0, -93.0}},  // Francis
        {{3.90, 1.99, 6.69}, {30.0, 112.0, -100.0}}, // Louis
        {{-1.54, -5.93, 7.30}, {14.0, -52.0, -94.0}} // Zoey
    };
    char model[PLATFORM_MAX_PATH];
    GetClientModel(client, model, sizeof(model));
    int pose = 0;
    for (int candidate = 1; candidate < sizeof(models); candidate++)
    {
        if (StrEqual(model, models[candidate], false))
        {
            pose = candidate;
            break;
        }
    }
    TeleportEntity(entity, poses[pose][0], poses[pose][1], NULL_VECTOR);
    return true;
}

bool SetCarriedFlareVisibility(int client, const Flare flare)
{
    int light = EntRefToEntIndex(flare.lightRef);
    if (!ParentFlarePart(light, client))
    {
        return false;
    }
    SetVariantString(FLARE_ATTACHMENT);
    if (!AcceptEntityInput(light, "SetParentAttachmentMaintainOffset"))
    {
        return false;
    }

    // The owner still receives the shared light, independently of the hidden visuals.
    FilterCarriedFlareVisual(flare.rootRef, client);
    FilterCarriedFlareVisual(flare.spriteRef, client);
    if (flare.particleRef != 0)
    {
        FilterCarriedFlareVisual(flare.particleRef, client);
    }
    return true;
}

void FilterCarriedFlareVisual(int ref, int client)
{
    int entity = EntRefToEntIndex(ref);
    SetEntPropEnt(entity, Prop_Data, "m_hOwnerEntity", client);
    SDKHook(entity, SDKHook_SetTransmit, TransmitCarriedFlareVisual);
}

public Action TransmitCarriedFlareVisual(int entity, int client)
{
    return !g_ShowCarriedFlare[client] && GetEntPropEnt(entity, Prop_Data, "m_hOwnerEntity") == client
        ? Plugin_Handled : Plugin_Continue;
}

// Thrown flare

bool GetThrowOrigin(int client, float origin[3], float velocity[3], float angles[3])
{
    static const float mins[3] = {-6.0, -6.0, -6.0};
    static const float maxs[3] = {6.0, 6.0, 6.0};
    float eye[3], forwardEnd[3];
    GetClientEyePosition(client, eye);
    GetClientEyeAngles(client, angles);
    GetAngleVectors(angles, velocity, NULL_VECTOR, NULL_VECTOR);
    for (int axis = 0; axis < 3; axis++)
    {
        forwardEnd[axis] = eye[axis] + 18.0 * velocity[axis];
    }
    TR_TraceHullFilter(eye, forwardEnd, mins, maxs, MASK_SOLID_BRUSHONLY, TraceFlareSpawn);
    if (TR_StartSolid())
    {
        return false;
    }
    TR_GetEndPosition(origin);
    if (TR_DidHit())
    {
        float normal[3];
        TR_GetPlaneNormal(INVALID_HANDLE, normal);
        for (int axis = 0; axis < 3; axis++)
        {
            origin[axis] += 0.15 * normal[axis];
        }
    }
    ScaleVector(velocity, FLARE_SPEED);
    velocity[2] += FLARE_LIFT;
    // Pitch the carrier's local +Z from vertical toward the launch velocity.
    angles[0] = RadToDeg(ArcCosine(velocity[2] / GetVectorLength(velocity)));
    angles[2] = 0.0;
    return true;
}

public bool TraceFlareSpawn(int entity, int contentsMask, any data)
{
    return entity == 0 || (entity > MaxClients && HasEntProp(entity, Prop_Data, "m_nSolidType")
        && GetEntProp(entity, Prop_Data, "m_nSolidType") == SOLID_BSP);
}

int CreateFlarePhysicsCarrier(const float origin[3], const float angles[3])
{
    if (!g_FlarePhysicsModelReady)
    {
        LogError("Could not precache the flare physics carrier (%s).", FLARE_PHYSICS_MODEL);
        return 0;
    }
    int carrier = CreateEntityByName("prop_physics");
    if (carrier == -1)
    {
        LogError("Could not allocate the flare physics carrier.");
        return 0;
    }
    DispatchKeyValue(carrier, "model", FLARE_PHYSICS_MODEL);
    DispatchKeyValueVector(carrier, "angles", angles);
    DispatchKeyValue(carrier, "spawnflags", "8710"); // Server-side debris; no physics damage taken or pickup.
    DispatchKeyValue(carrier, "nodamageforces", "1");
    DispatchKeyValue(carrier, "massScale", "0.25");
    DispatchKeyValue(carrier, "rendermode", "4"); // Transparent alpha keeps the parent networked.
    DispatchKeyValue(carrier, "renderamt", "0");
    DispatchKeyValue(carrier, "disableshadows", "1");
    int ref = SpawnFlarePart(carrier, origin);
    if (ref == 0)
    {
        LogError("Could not spawn the flare physics carrier (%s).", FLARE_PHYSICS_MODEL);
        return 0;
    }
    MoveType moveType = GetEntityMoveType(carrier);
    if (moveType != MOVETYPE_VPHYSICS)
    {
        LogError("Flare physics carrier %s spawned with move type %d (expected VPhysics).", FLARE_PHYSICS_MODEL, moveType);
        RemoveFlarePart(ref);
        return 0;
    }
    SetEntProp(carrier, Prop_Data, "m_takedamage", 0, 1);
    SDKHookEx(carrier, SDKHook_ShouldCollide, IgnoreFlareInTraces);
    return ref;
}

void StartThrownFlare(int root, const float velocity[3])
{
    // TeleportEntity with only velocity sets the rigid body's linear velocity at launch.
    TeleportEntity(root, NULL_VECTOR, NULL_VECTOR, velocity);
    SetVariantString("self.ApplyLocalAngularVelocityImpulse(Vector(300, 45, 70))");
    if (!AcceptEntityInput(root, "RunScriptCode"))
    {
        LogError("Thrown flare launch spin input is unavailable.");
    }
}

public bool IgnoreFlareInTraces(int entity, int collisionGroup, int contentsMask, bool originalResult)
{
    // Gameplay traces query the entity. The rigid body still uses the VPhysics collision solver.
    return false;
}
