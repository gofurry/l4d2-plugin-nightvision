/*
 * Copyright (c) 2026 Faolan Grey
 * SPDX-License-Identifier: MIT
 * Dynamic light implementation adapted from L4D2 Players (nightvision.inc).
 * Flare healing uses the health-buffer and timing approach from L4D2 Gnome Healer.
 */

#include <sourcemod>
#include <sdktools>
#include <sdkhooks>

#pragma semicolon 1
#pragma newdecls required

#define SURVIVOR_TEAM 2
#define INFECTED_TEAM 3
#define INPUT_COOLDOWN 0.45
#define NO_SHIFT_PRESS -1.0
#define DISTANCE_STEP 125.0
#define MAX_DISTANCE_LEVEL 8
#define MAX_DISTANCE (DISTANCE_STEP * MAX_DISTANCE_LEVEL)
#define FLARE_STOCK_MAX 2
#define FLARE_LIGHT_COLORS 3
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
#define EDICT_RESERVE 32
#define FLARE_LIFECYCLE_INTERVAL 1.0
#define FLARE_DESPAWN_DISTANCE_SQUARED 1000000.0 // 1000 units squared.
#define FLARE_DESPAWN_DELAY 10.0
#define AURA_UPDATE_INTERVAL 0.25
#define AURA_RADIUS 450.0
#define AURA_HEIGHT 128.0
#define AURA_LIGHT_RADIUS 100.0
#define AURA_HEALTH_CAP 80.0
#define AURA_HEAL_AMOUNT 1.0
#define AURA_HEAL_INTERVAL 2.0
#define AURA_CARRIER_HEAL_INTERVAL 2.5
#define AURA_SPEED_MULTIPLIER 1.05
#define AURA_CARRIER_SPEED_MULTIPLIER 1.08
#define AURA_DAMAGE_MULTIPLIER 0.90
#define AURA_CARRIER_DAMAGE_MULTIPLIER 0.85

public Plugin myinfo =
{
    name = "L4D2 Signal Flare",
    author = "Faolan Grey",
    description = "Personal night vision and tactical signal flares with lighting, healing, speed and damage reduction auras.",
    version = "1.0.0",
    url = "https://github.com/gofurry/l4d2-plugin-signal-flare"
};

ConVar g_PluginEnabled;
ConVar g_NightVisionDistance;
ConVar g_DoubleTap;
ConVar g_FlareItemsEnabled;
ConVar g_FlareRecharge;
ConVar g_FlareDuration;
ConVar g_CarryDistance;
ConVar g_ThrowDistance;
ConVar g_PillsDecay;

int g_NightVisionLightRef[MAXPLAYERS + 1];
int g_NightVisionLevel[MAXPLAYERS + 1]; // Zero uses the server default.
bool g_MenuOpen[MAXPLAYERS + 1];
bool g_ShiftDown[MAXPLAYERS + 1];
float g_LastShiftPress[MAXPLAYERS + 1];
float g_NextMenuToggle[MAXPLAYERS + 1];
bool g_LateLoad;
bool g_MapActive;
bool g_RoundActive;

int g_CarriedRef[MAXPLAYERS + 1];
bool g_ShowCarriedFlare[MAXPLAYERS + 1];
static const char g_PaletteNames[][] = {"暖橙", "红橙", "白橙", "绿色", "紫色", "蓝色"};
static const char g_PaletteRGB[][] = {
    "255 165 75", "255 65 30", "255 225 180", "80 220 120", "170 100 255", "70 145 255"
};
static const char g_FlareModeNames[][] = {"照明", "治疗", "加速", "减伤"};

enum FlareMode
{
    Flare_Light,
    Flare_Heal,
    Flare_Speed,
    Flare_Guard,
    Flare_ModeCount
}

enum struct FlareSupply
{
    int count;
    float nextRefill;
    int color;
    FlareMode mode;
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
    FlareMode mode;
    int color;
    float awaySince;
}

ArrayList g_Flares;
Handle g_FlareLifecycleTimer;
bool g_FlareModelsReady;
bool g_FlarePhysicsModelReady;
bool g_FlareParticleReady;
static const float g_CarriedFlareTip[3] = {1.08, 1.46, 0.60}; // Long rod's exposed end, in model space.
static const float g_ThrownFlareTip[3] = {0.0, 5.2, 1.65}; // Stock flashlight lens, in model space.

enum AuraRole
{
    Aura_None,
    Aura_Ally,
    Aura_Carrier
}

enum struct AuraTarget
{
    bool eligible;
    float origin[3];
    int coverage;
    FlareMode carriedMode;
}

enum struct AuraMovement
{
    AuraRole role;
    bool relinquished;
    float baseValue;
    float appliedValue;
}

bool g_AuraGameMode;
Handle g_AuraTimer;
bool g_AuraRefreshQueued;
int g_AuraRefreshGeneration;
AuraRole g_HealRole[MAXPLAYERS + 1];
float g_NextAuraHeal[MAXPLAYERS + 1];
AuraMovement g_AuraMovement[MAXPLAYERS + 1];
AuraRole g_GuardRole[MAXPLAYERS + 1];

public APLRes AskPluginLoad2(Handle myself, bool late, char[] error, int errorLength)
{
    if (GetEngineVersion() != Engine_Left4Dead2)
    {
        strcopy(error, errorLength, "L4D2 Signal Flare only supports Left 4 Dead 2.");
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
        g_NightVisionLightRef[client] = INVALID_ENT_REFERENCE;
        g_LastShiftPress[client] = NO_SHIFT_PRESS;
        if (IsClientInGame(client))
        {
            OnClientPutInServer(client);
        }
        if (IsHuman(client))
        {
            g_ShiftDown[client] = (GetClientButtons(client) & IN_SPEED) != 0;
        }
    }

    g_PluginEnabled = CreateConVar("sm_flare_enabled", "1", "Enable the signal flare menu, personal night vision and signal flares.",
        0, true, 0.0, true, 1.0);
    g_NightVisionDistance = CreateConVar("sm_flare_nightvision_distance", "500.0", "Default night vision light distance.",
        0, true, DISTANCE_STEP, true, MAX_DISTANCE);
    g_DoubleTap = CreateConVar("sm_flare_doubletap", "0.30", "Double-tap window in seconds.",
        0, true, 0.01);
    g_FlareItemsEnabled = CreateConVar("sm_flare_items_enabled", "1", "Enable carried and thrown signal flares.",
        0, true, 0.0, true, 1.0);
    g_FlareRecharge = CreateConVar("sm_flare_recharge", "600.0", "Seconds per flare resupply cycle.",
        0, true, 1.0);
    g_FlareDuration = CreateConVar("sm_flare_duration", "120.0", "Lifetime of each new flare in seconds.",
        0, true, 1.0);
    g_CarryDistance = CreateConVar("sm_flare_carry_distance", "300.0", "Light radius of new carried flares.",
        0, true, 1.0);
    g_ThrowDistance = CreateConVar("sm_flare_throw_distance", "500.0", "Light radius of new thrown flares.",
        0, true, 1.0);
    g_PluginEnabled.AddChangeHook(OnPluginEnabledChanged);
    g_NightVisionDistance.AddChangeHook(OnNightVisionDistanceChanged);
    g_FlareItemsEnabled.AddChangeHook(OnFlareItemsEnabledChanged);
    g_FlareRecharge.AddChangeHook(OnFlareRechargeChanged);
    g_PillsDecay = FindConVar("pain_pills_decay_rate");
    ConVar gameMode = FindConVar("mp_gamemode");
    char mode[32];
    gameMode.GetString(mode, sizeof(mode));
    g_AuraGameMode = IsAuraGameMode(mode);
    gameMode.AddChangeHook(OnAuraGameModeChanged);
    AutoExecConfig(true, "l4d2_flare");

    RegConsoleCmd("sm_flare", Command_FlareMenu, "Open or close the signal flare menu.");
    RegConsoleCmd("sm_flare_preview", Command_FlarePreview, "Toggle your own carried signal flare model.");

    HookEvent("player_death", Event_PlayerDeath);
    HookEvent("player_incapacitated", Event_AuraIneligible);
    HookEvent("player_ledge_grab", Event_AuraIneligible);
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

public void OnClientPutInServer(int client)
{
    SDKUnhook(client, SDKHook_OnTakeDamage, OnAuraDamage);
    SDKHookEx(client, SDKHook_OnTakeDamage, OnAuraDamage);
}

public void OnClientDisconnect(int client)
{
    ClearPlayerEffects(client);
    g_NightVisionLevel[client] = 0;
    g_ShiftDown[client] = false;
    g_NextMenuToggle[client] = 0.0;
}

// Menu and input

public Action Command_FlareMenu(int client, int args)
{
    ToggleFlareMenu(client);
    return Plugin_Handled;
}

public Action Command_FlarePreview(int client, int args)
{
    if (ToggleFlarePreview(client) && g_MenuOpen[client] && GetClientMenu(client) == MenuSource_RawPanel)
    {
        ShowFlareMenu(client);
    }
    return Plugin_Handled;
}

bool ToggleFlarePreview(int client)
{
    if (!IsHuman(client) || EntRefToEntIndex(g_CarriedRef[client]) <= MaxClients)
    {
        return false;
    }
    g_ShowCarriedFlare[client] = !g_ShowCarriedFlare[client];
    return true;
}

void ToggleFlareMenu(int client)
{
    float now = GetGameTime();
    if (!CanUseFlareMenu(client) || now < g_NextMenuToggle[client])
    {
        return;
    }

    if (g_MenuOpen[client])
    {
        CloseFlareMenu(client);
    }
    else if (GetClientMenu(client) == MenuSource_None)
    {
        ShowFlareMenu(client);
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

void CloseFlareMenu(int client)
{
    if (!g_MenuOpen[client])
    {
        return;
    }
    g_MenuOpen[client] = false;
    if (IsClientInGame(client) && GetClientMenu(client) == MenuSource_RawPanel)
    {
        CancelClientMenu(client);
        HideFlarePanel(client);
    }
}

void HideFlarePanel(int client)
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

void ShowFlareMenu(int client)
{
    float now = GetTickedTime();
    FlareSupply supply;
    char supplyKey[12];
    ReadFlareSupply(client, supplyKey, supply, now);
    float distance = GetNightVisionDistance(client);
    bool active = EntRefToEntIndex(g_NightVisionLightRef[client]) != INVALID_ENT_REFERENCE;
    bool canThrow = g_FlareItemsEnabled.BoolValue && supply.count > 0;
    int carriedIndex = EntRefToEntIndex(g_CarriedRef[client]) > MaxClients
        ? g_Flares.FindValue(g_CarriedRef[client]) : -1;
    bool carrying = carriedIndex != -1;
    FlareMode mode = g_AuraGameMode ? supply.mode : Flare_Light;
    Panel panel = new Panel();
    panel.SetTitle("信号棒");
    char line[80];
    Format(line, sizeof(line), "夜视范围：%.1f", distance);
    panel.DrawText(line);
    Format(line, sizeof(line), "信号棒储备：%d/%d", supply.count, FLARE_STOCK_MAX);
    panel.DrawText(line);
    if (!g_FlareItemsEnabled.BoolValue)
    {
        panel.DrawText("信号棒功能已关闭");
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
    panel.DrawItem("增大夜视范围", distance < MAX_DISTANCE ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
    panel.DrawItem("减小夜视范围", distance > DISTANCE_STEP ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
    panel.DrawItem("恢复默认范围", g_NightVisionLevel[client] != 0 ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
    strcopy(line, sizeof(line), "携带信号棒");
    if (carrying)
    {
        Flare flare;
        g_Flares.GetArray(carriedIndex, flare, sizeof(Flare));
        Format(line, sizeof(line), "携带信号棒（携带中：%s）", g_FlareModeNames[flare.mode]);
    }
    panel.DrawItem(line, canThrow && !carrying ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
    panel.DrawItem("投掷信号棒", canThrow ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
    Format(line, sizeof(line), "信号棒颜色：%s", g_PaletteNames[GetFlareColor(mode, supply.color)]);
    panel.DrawItem(line, mode == Flare_Light ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
    Format(line, sizeof(line), "信号棒模式：%s", g_FlareModeNames[mode]);
    panel.DrawItem(line, g_AuraGameMode ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
    panel.DrawText(" ");
    panel.CurrentKey = 9;
    Format(line, sizeof(line), "自身信号棒：%s",
        !carrying ? "未携带" : (g_ShowCarriedFlare[client] ? "可见" : "不可见"));
    panel.DrawItem(line, carrying ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
    g_MenuOpen[client] = panel.Send(client, HandleFlareMenu, 20);
    delete panel;
}

public int HandleFlareMenu(Menu menu, MenuAction action, int client, int key)
{
    if (action == MenuAction_Select || action == MenuAction_Cancel)
    {
        g_MenuOpen[client] = false;
    }
    if (action != MenuAction_Select)
    {
        return 0;
    }
    if (!CanUseFlareMenu(client))
    {
        HideFlarePanel(client);
        return 0;
    }

    switch (key)
    {
        case 1: ToggleNightVision(client);
        case 2, 3, 4: ChangeNightVisionRange(client, key);
        case 5, 6: UseFlare(client, key == 5);
        case 7: CycleFlareColor(client);
        case 8: CycleFlareMode(client);
        case 9: ToggleFlarePreview(client);
    }

    ShowFlareMenu(client);
    return 0;
}

public Action OnPlayerRunCmd(int client, int &buttons, int &impulse, float vel[3], float angles[3],
    int &weapon, int &subtype, int &cmdnum, int &tickcount, int &seed, int mouse[2])
{
    bool shiftDown = (buttons & IN_SPEED) != 0;
    bool pressed = shiftDown && !g_ShiftDown[client];
    g_ShiftDown[client] = shiftDown;
    if (!pressed || !CanUseFlareMenu(client))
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
        ToggleFlareMenu(client);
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

bool CanUseFlareMenu(int client)
{
    return g_MapActive && g_RoundActive && g_PluginEnabled.BoolValue && IsHuman(client)
        && GetClientTeam(client) == SURVIVOR_TEAM && IsPlayerAlive(client);
}

void ToggleNightVision(int client)
{
    if (EntRefToEntIndex(g_NightVisionLightRef[client]) != INVALID_ENT_REFERENCE)
    {
        ClearNightVisionLight(client);
    }
    else
    {
        CreateNightVisionLight(client);
    }
}

void ChangeNightVisionRange(int client, int key)
{
    float distance = GetNightVisionDistance(client);
    if (key == 4)
    {
        g_NightVisionLevel[client] = 0;
    }
    else if (key == 2 && distance < MAX_DISTANCE)
    {
        g_NightVisionLevel[client] = RoundToFloor(distance / DISTANCE_STEP) + 1;
    }
    else if (key == 3 && distance > DISTANCE_STEP)
    {
        g_NightVisionLevel[client] = RoundToCeil(distance / DISTANCE_STEP) - 1;
    }
    ApplyNightVisionDistance(client);
}

public void Event_PlayerDeath(Event event, const char[] name, bool dontBroadcast)
{
    ClearPlayerEffectsByUserId(event.GetInt("userid"));
}

public void Event_AuraIneligible(Event event, const char[] name, bool dontBroadcast)
{
    int client = GetClientOfUserId(event.GetInt("userid"));
    if (client != 0)
    {
        ResetAuraTarget(client);
    }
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

public void OnPluginEnabledChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
    if (!convar.BoolValue)
    {
        ClearRoundEffects();
    }
}

public void OnNightVisionDistanceChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
    for (int client = 1; client <= MaxClients; client++)
    {
        if (g_NightVisionLevel[client] == 0)
        {
            ApplyNightVisionDistance(client);
        }
    }
}

float GetNightVisionDistance(int client)
{
    return g_NightVisionLevel[client] == 0 ? g_NightVisionDistance.FloatValue : g_NightVisionLevel[client] * DISTANCE_STEP;
}

void ApplyNightVisionDistance(int client)
{
    int entity = EntRefToEntIndex(g_NightVisionLightRef[client]);
    if (entity != INVALID_ENT_REFERENCE)
    {
        SetVariantFloat(GetNightVisionDistance(client));
        AcceptEntityInput(entity, "distance");
    }
}

void CreateNightVisionLight(int client)
{
    if (!HasEdictCapacity(1))
    {
        return;
    }

    int clientRef = EntIndexToEntRef(client);
    float origin[3];
    GetClientEyePosition(client, origin);
    char distance[16];
    FloatToString(GetNightVisionDistance(client), distance, sizeof(distance));

    int entity = CreateEntityByName("light_dynamic");
    if (entity == -1)
    {
        return;
    }

    int ref = EntIndexToEntRef(entity);
    DispatchKeyValue(entity, "_light", "255 255 255 255");
    DispatchKeyValue(entity, "brightness", "1");
    DispatchKeyValue(entity, "style", "0");
    DispatchKeyValue(entity, "distance", distance);
    if (!SpawnAndActivate(ref))
    {
        RemoveFlarePart(ref);
        return;
    }

    TeleportEntity(ref, origin, NULL_VECTOR, NULL_VECTOR);
    if (!ParentFlarePart(ref, clientRef)
        || !SDKHookEx(EntRefToEntIndex(ref), SDKHook_SetTransmit, OnNightVisionTransmit)
        || !AcceptEntityInput(ref, "TurnOn") || !HasFlarePart(ref)
        || EntRefToEntIndex(clientRef) != client || !CanUseFlareMenu(client))
    {
        RemoveFlarePart(ref);
        return;
    }

    g_NightVisionLightRef[client] = ref;
}

public Action OnNightVisionTransmit(int entity, int client)
{
    return g_NightVisionLightRef[client] == EntIndexToEntRef(entity) ? Plugin_Continue : Plugin_Handled;
}

void ClearPlayerEffectsByUserId(int userid)
{
    int client = GetClientOfUserId(userid);
    if (client != 0)
    {
        ClearPlayerEffects(client);
    }
}

void ClearNightVisionLight(int client)
{
    int entity = EntRefToEntIndex(g_NightVisionLightRef[client]);
    g_NightVisionLightRef[client] = INVALID_ENT_REFERENCE;
    g_LastShiftPress[client] = NO_SHIFT_PRESS;
    if (entity != INVALID_ENT_REFERENCE)
    {
        RemoveEntity(entity);
    }
}

void ClearPlayerEffects(int client)
{
    CloseFlareMenu(client);
    ClearNightVisionLight(client);
    ClearFlare(g_CarriedRef[client]);
    ResetAuraTarget(client);
}

void ClearRoundEffects()
{
    for (int client = 1; client <= MaxClients; client++)
    {
        CloseFlareMenu(client);
        ClearNightVisionLight(client);
        g_NightVisionLevel[client] = 0;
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
        supply.mode = Flare_Light;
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

public void OnFlareItemsEnabledChanged(ConVar convar, const char[] oldValue, const char[] newValue)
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
    if (!g_FlareItemsEnabled.BoolValue || supply.count == 0
        || (carry && EntRefToEntIndex(g_CarriedRef[client]) > MaxClients))
    {
        return;
    }

    FlareMode mode = g_AuraGameMode ? supply.mode : Flare_Light;
    if (!CreateFlare(client, carry, mode, GetFlareColor(mode, supply.color)))
    {
        return;
    }

    if (supply.count == FLARE_STOCK_MAX)
    {
        supply.nextRefill = GetTickedTime() + g_FlareRecharge.FloatValue;
    }
    supply.count--;
    g_FlareSupply.SetArray(key, supply, sizeof(FlareSupply));
    if (mode != Flare_Light)
    {
        RefreshFlareAuras();
    }
}

void CycleFlareColor(int client)
{
    FlareSupply supply;
    char key[12];
    ReadFlareSupply(client, key, supply, GetTickedTime());
    if (g_AuraGameMode && supply.mode != Flare_Light)
    {
        return;
    }
    supply.color = (supply.color + 1) % FLARE_LIGHT_COLORS;
    g_FlareSupply.SetArray(key, supply, sizeof(FlareSupply));
}

void CycleFlareMode(int client)
{
    if (!g_AuraGameMode)
    {
        return;
    }
    FlareSupply supply;
    char key[12];
    ReadFlareSupply(client, key, supply, GetTickedTime());
    supply.mode = view_as<FlareMode>((view_as<int>(supply.mode) + 1) % view_as<int>(Flare_ModeCount));
    g_FlareSupply.SetArray(key, supply, sizeof(FlareSupply));
}

int GetFlareColor(FlareMode mode, int lightColor)
{
    return mode == Flare_Light ? lightColor : FLARE_LIGHT_COLORS + view_as<int>(mode) - 1;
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

bool CreateFlare(int client, bool carry, FlareMode mode, int color)
{
    if (!g_FlareModelsReady || !HasEdictCapacity(carry ? 4 : 5))
    {
        return false;
    }

    Flare flare;
    int clientRef = EntIndexToEntRef(client);
    flare.mode = mode;
    flare.color = color;
    float origin[3], velocity[3], angles[3];
    if (carry && !GetCarryOrigin(client, origin))
    {
        return false;
    }
    if (!carry && !GetThrowOrigin(client, origin, velocity, angles))
    {
        return false;
    }

    if (!carry)
    {
        flare.rootRef = CreateFlarePhysicsCarrier(origin, angles);
        if (flare.rootRef == 0)
        {
            return false;
        }
    }
    int modelRef = CreateFlareModel(carry ? CARRIED_FLARE_MODEL : THROWN_FLARE_MODEL, origin, flare.rootRef);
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
        RemoveFlareParts(flare);
        return false;
    }
    if (carry && !AttachCarriedFlare(modelRef, clientRef))
    {
        RemoveFlareParts(flare);
        return false;
    }
    GetEntPropVector(modelRef, Prop_Data, "m_vecAbsOrigin", origin);
    float tip[3];
    tip = carry ? g_CarriedFlareTip : g_ThrownFlareTip;
    float radius = mode == Flare_Light
        ? (carry ? g_CarryDistance.FloatValue : g_ThrowDistance.FloatValue) : AURA_LIGHT_RADIUS;
    flare.lightRef = CreateFlareLight(modelRef, origin, tip, flare.color, radius);
    flare.spriteRef = CreateFlareSprite(modelRef, origin, tip, flare.color);
    if (mode != Flare_Light)
    {
        flare.particleRef = CreateAuraSmoke(modelRef, origin, tip, flare.color);
    }
    else if (g_FlareParticleReady)
    {
        flare.particleRef = CreateFlareParticle(modelRef, origin, tip);
    }
    if (!HasRequiredFlareParts(flare) || (carry && !SetCarriedFlareVisibility(clientRef, flare))
        || EntRefToEntIndex(clientRef) != client || !CanUseFlareMenu(client) || !g_FlareItemsEnabled.BoolValue)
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
    if (g_FlareLifecycleTimer == null)
    {
        g_FlareLifecycleTimer = CreateTimer(FLARE_LIFECYCLE_INTERVAL, Timer_FlareLifecycle, _, TIMER_REPEAT);
        if (g_FlareLifecycleTimer == null)
        {
            delete flare.expiry;
            RemoveFlareParts(flare);
            return false;
        }
    }
    if (carry)
    {
        flare.carrier = client;
        g_ShowCarriedFlare[client] = false;
        g_CarriedRef[client] = flare.rootRef;
    }
    // Track the flare and its expiry before invoking the engine's launch inputs.
    g_Flares.PushArray(flare, sizeof(Flare));
    if (!carry && (!StartThrownFlare(flare.rootRef, velocity) || !HasRequiredFlareParts(flare)
        || EntRefToEntIndex(clientRef) != client))
    {
        ClearFlare(flare.rootRef);
        return false;
    }
    return true;
}

bool HasEdictCapacity(int requested)
{
    return GetMaxEntities() - GetEntityCount() >= EDICT_RESERVE + requested;
}

bool HasFlarePart(int ref)
{
    return EntRefToEntIndex(ref) > MaxClients;
}

bool HasRequiredFlareParts(const Flare flare)
{
    return HasFlarePart(flare.rootRef) && (flare.modelRef == 0 || HasFlarePart(flare.modelRef))
        && HasFlarePart(flare.lightRef) && HasFlarePart(flare.spriteRef)
        && ((flare.mode == Flare_Light && !g_FlareParticleReady) || HasFlarePart(flare.particleRef));
}

int CreateFlareModel(const char[] path, const float origin[3], int carrierRef)
{
    int entity = CreateEntityByName("prop_dynamic_override");
    if (entity == -1)
    {
        return 0;
    }
    int ref = EntIndexToEntRef(entity);
    DispatchKeyValue(entity, "model", path);
    DispatchKeyValue(entity, "solid", "0");
    if (!SpawnFlarePart(ref, origin, carrierRef))
    {
        return 0;
    }
    if (carrierRef != 0)
    {
        // The flashlight's +Y axis follows the can's +Z axis. Center the mesh on the can.
        TeleportEntity(ref, {0.0, 1.5, 0.0}, {0.0, 0.0, 90.0}, NULL_VECTOR);
        if (!HasFlarePart(ref) || !HasFlarePart(carrierRef))
        {
            RemoveFlarePart(ref);
            return 0;
        }
    }
    return ref;
}

bool ParentFlarePart(int ref, int parentRef)
{
    if (!HasFlarePart(ref) || EntRefToEntIndex(parentRef) <= 0)
    {
        return false;
    }
    SetVariantString("!activator");
    return AcceptEntityInput(ref, "SetParent", parentRef, ref)
        && HasFlarePart(ref) && EntRefToEntIndex(parentRef) > 0;
}

bool SpawnAndActivate(int ref)
{
    if (!HasFlarePart(ref) || !DispatchSpawn(ref) || !HasFlarePart(ref))
    {
        return false;
    }
    ActivateEntity(ref);
    return HasFlarePart(ref);
}

bool SpawnFlarePart(int ref, const float origin[3], int parentRef = 0, const float tip[3] = NULL_VECTOR)
{
    DispatchKeyValueVector(ref, "origin", origin);
    if (!SpawnAndActivate(ref))
    {
        RemoveFlarePart(ref);
        return false;
    }
    if (parentRef != 0)
    {
        if (!ParentFlarePart(ref, parentRef))
        {
            RemoveFlarePart(ref);
            return false;
        }
        TeleportEntity(ref, tip, NULL_VECTOR, NULL_VECTOR);
        if (!HasFlarePart(ref) || EntRefToEntIndex(parentRef) <= 0)
        {
            RemoveFlarePart(ref);
            return false;
        }
    }
    return true;
}

int CreateFlareLight(int parentRef, const float origin[3], const float tip[3], int color, float radius)
{
    int entity = CreateEntityByName("light_dynamic");
    if (entity == -1)
    {
        return 0;
    }
    int ref = EntIndexToEntRef(entity);
    char value[24];
    Format(value, sizeof(value), "%s 255", g_PaletteRGB[color]);
    DispatchKeyValue(entity, "_light", value);
    DispatchKeyValue(entity, "brightness", "0");
    DispatchKeyValue(entity, "style", "0");
    FloatToString(radius, value, sizeof(value));
    DispatchKeyValue(entity, "distance", value);
    if (!SpawnFlarePart(ref, origin, parentRef, tip))
    {
        return 0;
    }
    if (!AcceptEntityInput(ref, "TurnOn") || !HasFlarePart(ref))
    {
        RemoveFlarePart(ref);
        return 0;
    }
    return ref;
}

int CreateFlareSprite(int parentRef, const float origin[3], const float tip[3], int color)
{
    int entity = CreateEntityByName("env_sprite");
    if (entity == -1)
    {
        return 0;
    }
    int ref = EntIndexToEntRef(entity);
    DispatchKeyValue(entity, "model", FLARE_SPRITE);
    DispatchKeyValue(entity, "rendercolor", g_PaletteRGB[color]);
    DispatchKeyValue(entity, "spawnflags", "1"); // Start on.
    DispatchKeyValue(entity, "rendermode", "5"); // Additive.
    DispatchKeyValue(entity, "renderamt", "110");
    DispatchKeyValue(entity, "scale", "0.16");
    return SpawnFlarePart(ref, origin, parentRef, tip) ? ref : 0;
}

int CreateFlareParticle(int parentRef, const float origin[3], const float tip[3])
{
    int entity = CreateEntityByName("info_particle_system");
    if (entity == -1)
    {
        return 0;
    }
    int ref = EntIndexToEntRef(entity);
    DispatchKeyValue(entity, "effect_name", FLARE_PARTICLE);
    if (!SpawnFlarePart(ref, origin, parentRef, tip))
    {
        return 0;
    }
    if (!AcceptEntityInput(ref, "Start") || !HasFlarePart(ref))
    {
        RemoveFlarePart(ref);
        return 0;
    }
    return ref;
}

int CreateAuraSmoke(int parentRef, const float origin[3], const float tip[3], int color)
{
    int entity = CreateEntityByName("env_steam");
    if (entity == -1)
    {
        return 0;
    }
    int ref = EntIndexToEntRef(entity);
    DispatchKeyValue(entity, "angles", "-90 0 0");
    DispatchKeyValue(entity, "InitialState", "1");
    DispatchKeyValue(entity, "spawnflags", "1"); // Keep the tinted steam visible in darkness.
    DispatchKeyValue(entity, "rendercolor", g_PaletteRGB[color]);
    DispatchKeyValue(entity, "renderamt", "110");
    DispatchKeyValue(entity, "StartSize", "2");
    DispatchKeyValue(entity, "EndSize", "14");
    DispatchKeyValue(entity, "SpreadSpeed", "10");
    DispatchKeyValue(entity, "Speed", "26");
    DispatchKeyValue(entity, "JetLength", "34");
    DispatchKeyValue(entity, "Rate", "12");
    return SpawnFlarePart(ref, origin, parentRef, tip) ? ref : 0;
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

FlareMode DestroyFlare(int index, bool cancelTimer = true)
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
    return flare.mode;
}

void ClearFlare(int ref, bool cancelTimer = true)
{
    if (ref == 0)
    {
        return;
    }
    int index = g_Flares.FindValue(ref);
    if (index == -1)
    {
        return;
    }
    if (DestroyFlare(index, cancelTimer) != Flare_Light)
    {
        QueueFlareAuraRefresh();
    }
    if (g_Flares.Length == 0)
    {
        delete g_FlareLifecycleTimer;
    }
}

void ClearAllFlares()
{
    delete g_FlareLifecycleTimer;
    for (int index = g_Flares.Length - 1; index >= 0; index--)
    {
        DestroyFlare(index);
    }
    StopFlareAuras();
}

public Action Timer_FlareExpired(Handle timer, int ref)
{
    ClearFlare(ref, false);
    return Plugin_Stop;
}

int CollectLivingHumanOrigins(float origins[MAXPLAYERS][3])
{
    int count = 0;
    for (int client = 1; client <= MaxClients; client++)
    {
        if (IsLivingSurvivor(client) && !IsFakeClient(client))
        {
            GetClientAbsOrigin(client, origins[count++]);
        }
    }
    return count;
}

bool IsFlareNearHuman(int root, const float origins[MAXPLAYERS][3], int count)
{
    float origin[3];
    GetEntPropVector(root, Prop_Data, "m_vecAbsOrigin", origin);
    for (int index = 0; index < count; index++)
    {
        if (GetVectorDistance(origin, origins[index], true) <= FLARE_DESPAWN_DISTANCE_SQUARED)
        {
            return true;
        }
    }
    return false;
}

public Action Timer_FlareLifecycle(Handle timer)
{
    float origins[MAXPLAYERS][3];
    int humanCount = -1; // Collect positions once, if a thrown flare needs them.
    float now = GetGameTime();
    bool auraChanged;
    Flare flare;
    for (int index = g_Flares.Length - 1; index >= 0; index--)
    {
        g_Flares.GetArray(index, flare, sizeof(Flare));
        int root = EntRefToEntIndex(flare.rootRef);
        if (root == INVALID_ENT_REFERENCE)
        {
            auraChanged |= DestroyFlare(index) != Flare_Light;
            continue;
        }
        if (flare.carrier != 0)
        {
            continue;
        }
        if (humanCount == -1)
        {
            humanCount = CollectLivingHumanOrigins(origins);
        }
        if (IsFlareNearHuman(root, origins, humanCount))
        {
            if (flare.awaySince != 0.0)
            {
                flare.awaySince = 0.0;
                g_Flares.SetArray(index, flare, sizeof(Flare));
            }
        }
        else if (flare.awaySince == 0.0)
        {
            flare.awaySince = now;
            g_Flares.SetArray(index, flare, sizeof(Flare));
        }
        else if (now - flare.awaySince >= FLARE_DESPAWN_DELAY)
        {
            auraChanged |= DestroyFlare(index) != Flare_Light;
        }
    }
    if (auraChanged)
    {
        QueueFlareAuraRefresh();
    }
    if (g_Flares.Length != 0)
    {
        return Plugin_Continue;
    }
    g_FlareLifecycleTimer = null;
    return Plugin_Stop;
}

// Flare auras

bool IsAuraGameMode(const char[] mode)
{
    return StrEqual(mode, "coop", false) || StrEqual(mode, "realism", false);
}

public void OnAuraGameModeChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
    g_AuraGameMode = IsAuraGameMode(newValue);
    RefreshFlareAuras();
}

bool IsLivingSurvivor(int client)
{
    return IsClientInGame(client) && GetClientTeam(client) == SURVIVOR_TEAM && IsPlayerAlive(client);
}

bool IsAuraTarget(int client)
{
    return IsLivingSurvivor(client) && GetEntProp(client, Prop_Send, "m_isIncapacitated") == 0
        && GetEntProp(client, Prop_Send, "m_isHangingFromLedge") == 0;
}

void ResetAuraTarget(int client)
{
    g_HealRole[client] = Aura_None;
    g_NextAuraHeal[client] = 0.0;
    SetAuraMovement(client, Aura_None);
    g_GuardRole[client] = Aura_None;
}

void ClearAuraTargets()
{
    for (int client = 1; client <= MaxClients; client++)
    {
        ResetAuraTarget(client);
    }
}

void StopFlareAuras()
{
    // A pending frame callback can outlive a round or a map.
    g_AuraRefreshGeneration++;
    g_AuraRefreshQueued = false;
    delete g_AuraTimer;
    ClearAuraTargets();
}

void QueueFlareAuraRefresh()
{
    if (!g_AuraRefreshQueued)
    {
        g_AuraRefreshQueued = true;
        RequestFrame(Frame_RefreshFlareAuras, g_AuraRefreshGeneration);
    }
}

public void Frame_RefreshFlareAuras(int generation)
{
    if (generation == g_AuraRefreshGeneration)
    {
        g_AuraRefreshQueued = false;
        RefreshFlareAuras();
    }
}

void RefreshFlareAuras()
{
    if (!UpdateFlareAuras())
    {
        delete g_AuraTimer;
    }
    else if (g_AuraTimer == null)
    {
        g_AuraTimer = CreateTimer(AURA_UPDATE_INTERVAL, Timer_FlareAuras, _, TIMER_REPEAT);
    }
}

public Action Timer_FlareAuras(Handle timer)
{
    if (g_AuraRefreshQueued || UpdateFlareAuras())
    {
        return Plugin_Continue;
    }
    g_AuraTimer = null;
    return Plugin_Stop;
}

bool UpdateFlareAuras()
{
    if (!g_AuraGameMode || !g_MapActive || !g_RoundActive || g_Flares.Length == 0)
    {
        ClearAuraTargets();
        return false;
    }

    AuraTarget targets[MAXPLAYERS + 1];
    for (int client = 1; client <= MaxClients; client++)
    {
        if (IsAuraTarget(client))
        {
            targets[client].eligible = true;
            GetClientAbsOrigin(client, targets[client].origin);
        }
    }

    bool hasSource = false;
    Flare flare;
    float center[3];
    for (int index = g_Flares.Length - 1; index >= 0; index--)
    {
        g_Flares.GetArray(index, flare, sizeof(Flare));
        if (flare.mode == Flare_Light)
        {
            continue;
        }
        int root = EntRefToEntIndex(flare.rootRef);
        if (root == INVALID_ENT_REFERENCE)
        {
            continue;
        }
        if (flare.carrier != 0)
        {
            if (!IsLivingSurvivor(flare.carrier))
            {
                continue;
            }
            GetClientAbsOrigin(flare.carrier, center);
            targets[flare.carrier].carriedMode = flare.mode;
        }
        else
        {
            GetEntPropVector(root, Prop_Data, "m_vecAbsOrigin", center);
        }
        hasSource = true;

        int mask = 1 << view_as<int>(flare.mode);
        for (int client = 1; client <= MaxClients; client++)
        {
            if (!targets[client].eligible || FloatAbs(targets[client].origin[2] - center[2]) > AURA_HEIGHT)
            {
                continue;
            }
            float dx = targets[client].origin[0] - center[0];
            float dy = targets[client].origin[1] - center[1];
            if (dx * dx + dy * dy <= AURA_RADIUS * AURA_RADIUS)
            {
                targets[client].coverage |= mask;
            }
        }
    }

    float now = GetGameTime();
    float decay = g_PillsDecay.FloatValue;
    for (int client = 1; client <= MaxClients; client++)
    {
        if (!targets[client].eligible)
        {
            ResetAuraTarget(client);
            continue;
        }
        UpdateAuraHealing(client, GetAuraRole(targets[client], Flare_Heal), now, decay);
        bool inSpeedAura = (targets[client].coverage & (1 << view_as<int>(Flare_Speed))) != 0;
        SetAuraMovement(client, GetAuraRole(targets[client], Flare_Speed), inSpeedAura);
        g_GuardRole[client] = GetAuraRole(targets[client], Flare_Guard);
    }
    return hasSource;
}

AuraRole GetAuraRole(const AuraTarget target, FlareMode mode)
{
    if (target.carriedMode != Flare_Light)
    {
        return target.carriedMode == mode ? Aura_Carrier : Aura_None;
    }
    return (target.coverage & (1 << view_as<int>(mode))) != 0 ? Aura_Ally : Aura_None;
}

void UpdateAuraHealing(int client, AuraRole role, float now, float decay)
{
    float buffer;
    float room;
    if (role != Aura_None)
    {
        buffer = GetEntPropFloat(client, Prop_Send, "m_healthBuffer");
        float elapsed = now - GetEntPropFloat(client, Prop_Send, "m_healthBufferTime");
        if (elapsed > 0.0)
        {
            buffer -= elapsed * decay;
        }
        if (buffer < 0.0)
        {
            buffer = 0.0;
        }
        room = AURA_HEALTH_CAP - float(GetClientHealth(client)) - buffer;
        if (room <= 0.0)
        {
            role = Aura_None;
        }
    }

    float interval = role == Aura_Carrier ? AURA_CARRIER_HEAL_INTERVAL : AURA_HEAL_INTERVAL;
    if (role == Aura_None)
    {
        g_NextAuraHeal[client] = 0.0;
    }
    else if (g_HealRole[client] != role)
    {
        g_NextAuraHeal[client] = now + interval;
    }
    else if (now >= g_NextAuraHeal[client])
    {
        SetEntPropFloat(client, Prop_Send, "m_healthBuffer", buffer + (room < AURA_HEAL_AMOUNT ? room : AURA_HEAL_AMOUNT));
        SetEntPropFloat(client, Prop_Send, "m_healthBufferTime", now);
        if (room <= AURA_HEAL_AMOUNT)
        {
            role = Aura_None;
        }
        g_NextAuraHeal[client] = role == Aura_None ? 0.0 : now + interval;
    }
    g_HealRole[client] = role;
}

void SetAuraMovement(int client, AuraRole role, bool inSpeedAura = false)
{
    AuraMovement state;
    state = g_AuraMovement[client];
    if (state.role == Aura_None && role == Aura_None)
    {
        if (!inSpeedAura)
        {
            g_AuraMovement[client].relinquished = false;
        }
        return;
    }
    if (!IsClientInGame(client))
    {
        g_AuraMovement[client].role = Aura_None;
        g_AuraMovement[client].relinquished = false;
        return;
    }

    float current = GetEntPropFloat(client, Prop_Send, "m_flLaggedMovementValue");
    if (state.role != Aura_None && current != state.appliedValue)
    {
        state.relinquished = true;
    }

    if (role == Aura_None)
    {
        if (!state.relinquished)
        {
            SetEntPropFloat(client, Prop_Send, "m_flLaggedMovementValue", state.baseValue);
        }
        state.relinquished = state.relinquished && inSpeedAura;
    }
    else if (role != state.role && !state.relinquished)
    {
        if (state.role == Aura_None)
        {
            state.baseValue = current;
        }
        float multiplier = role == Aura_Carrier ? AURA_CARRIER_SPEED_MULTIPLIER : AURA_SPEED_MULTIPLIER;
        state.appliedValue = state.baseValue * multiplier;
        SetEntPropFloat(client, Prop_Send, "m_flLaggedMovementValue", state.appliedValue);
    }
    state.role = role;
    g_AuraMovement[client] = state;
}

public Action OnAuraDamage(int victim, int &attacker, int &inflictor, float &damage, int &damageType)
{
    AuraRole role = g_GuardRole[victim];
    if (role == Aura_None || damage <= 0.0 || (damageType & (DMG_FALL | DMG_DROWN | DMG_DISSOLVE)) != 0
        || !IsAuraTarget(victim) || !IsInfectedDamage(attacker == 0 ? inflictor : attacker))
    {
        return Plugin_Continue;
    }
    damage *= role == Aura_Carrier ? AURA_CARRIER_DAMAGE_MULTIPLIER : AURA_DAMAGE_MULTIPLIER;
    return Plugin_Changed;
}

bool IsInfectedDamage(int source)
{
    if (source <= 0)
    {
        return false;
    }
    if (source <= MaxClients)
    {
        return IsClientInGame(source) && GetClientTeam(source) == INFECTED_TEAM;
    }
    if (!IsValidEntity(source))
    {
        return false;
    }
    char className[32];
    GetEntityClassname(source, className, sizeof(className));
    if (StrEqual(className, "infected") || StrEqual(className, "witch"))
    {
        return true;
    }
    if (StrEqual(className, "tank_rock") || StrEqual(className, "insect_swarm") || StrEqual(className, "spitter_projectile"))
    {
        int owner = GetEntPropEnt(source, Prop_Data, "m_hOwnerEntity");
        return owner > 0 && owner <= MaxClients && IsClientInGame(owner) && GetClientTeam(owner) == INFECTED_TEAM;
    }
    return false;
}

// Carried flare

bool GetCarryOrigin(int client, float origin[3])
{
    int attachment = LookupEntityAttachment(client, FLARE_ATTACHMENT);
    float angles[3];
    return attachment > 0 && GetEntityAttachment(client, attachment, origin, angles);
}

bool AttachFlarePartToPills(int ref, int clientRef, const char[] input)
{
    if (!ParentFlarePart(ref, clientRef))
    {
        return false;
    }
    SetVariantString(FLARE_ATTACHMENT);
    return AcceptEntityInput(ref, input) && HasFlarePart(ref) && EntRefToEntIndex(clientRef) > 0;
}

bool AttachCarriedFlare(int ref, int clientRef)
{
    if (!AttachFlarePartToPills(ref, clientRef, "SetParentAttachment"))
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
    GetClientModel(EntRefToEntIndex(clientRef), model, sizeof(model));
    int pose = 0;
    for (int candidate = 1; candidate < sizeof(models); candidate++)
    {
        if (StrEqual(model, models[candidate], false))
        {
            pose = candidate;
            break;
        }
    }
    TeleportEntity(ref, poses[pose][0], poses[pose][1], NULL_VECTOR);
    return HasFlarePart(ref) && EntRefToEntIndex(clientRef) > 0;
}

bool SetCarriedFlareVisibility(int clientRef, const Flare flare)
{
    if (!AttachFlarePartToPills(flare.lightRef, clientRef, "SetParentAttachmentMaintainOffset"))
    {
        return false;
    }

    // The owner still receives the shared light, independently of the hidden visuals.
    return FilterCarriedFlareVisual(flare.rootRef, clientRef)
        && FilterCarriedFlareVisual(flare.spriteRef, clientRef)
        && (flare.particleRef == 0 || FilterCarriedFlareVisual(flare.particleRef, clientRef));
}

bool FilterCarriedFlareVisual(int ref, int clientRef)
{
    int entity = EntRefToEntIndex(ref);
    int client = EntRefToEntIndex(clientRef);
    if (entity <= MaxClients || client <= 0)
    {
        return false;
    }
    SetEntPropEnt(entity, Prop_Data, "m_hOwnerEntity", client);
    return SDKHookEx(entity, SDKHook_SetTransmit, TransmitCarriedFlareVisual);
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
        return 0;
    }
    int carrier = CreateEntityByName("prop_physics");
    if (carrier == -1)
    {
        return 0;
    }
    int ref = EntIndexToEntRef(carrier);
    DispatchKeyValue(carrier, "model", FLARE_PHYSICS_MODEL);
    DispatchKeyValueVector(carrier, "angles", angles);
    DispatchKeyValue(carrier, "spawnflags", "8710"); // Server-side debris; no physics damage taken or pickup.
    DispatchKeyValue(carrier, "nodamageforces", "1");
    DispatchKeyValue(carrier, "massScale", "0.25");
    DispatchKeyValue(carrier, "rendermode", "4"); // Transparent alpha keeps the parent networked.
    DispatchKeyValue(carrier, "renderamt", "0");
    DispatchKeyValue(carrier, "disableshadows", "1");
    if (!SpawnFlarePart(ref, origin))
    {
        return 0;
    }
    if (GetEntityMoveType(ref) != MOVETYPE_VPHYSICS)
    {
        RemoveFlarePart(ref);
        return 0;
    }
    SetEntProp(ref, Prop_Data, "m_takedamage", 0, 1);
    return ref;
}

bool StartThrownFlare(int rootRef, const float velocity[3])
{
    // TeleportEntity with only velocity sets the rigid body's linear velocity at launch.
    TeleportEntity(rootRef, NULL_VECTOR, NULL_VECTOR, velocity);
    if (!HasFlarePart(rootRef))
    {
        return false;
    }
    SetVariantString("self.ApplyLocalAngularVelocityImpulse(Vector(300, 45, 70))");
    AcceptEntityInput(rootRef, "RunScriptCode");
    return HasFlarePart(rootRef);
}
