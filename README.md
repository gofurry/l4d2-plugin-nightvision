# L4D2 Night Vision

**English** · [简体中文](README.zh-CN.md)

Personal white-light night vision for living human Survivors in Left 4 Dead 2. Double-tap **Shift** (the walk key), type `!nv` in chat, or enter `sm_nv` in the client console to toggle it. Normal walking still works. Both inputs share a 0.45-second cooldown.

Type `!nvmenu` or enter `sm_nvmenu` in the client console to open the menu. You can toggle night vision, adjust your light range across eight levels (`125`–`1000`), or return to the server default. Your selection applies immediately and resets at round end, on disconnect, or when the feature is disabled.

Night vision stays on while incapacitated. Death, Idle, leaving the Survivor team, round end, map change, disconnect, plugin unload, or disabling the feature clears the light. Turn it on manually when you want it again.

## Install

Requires Left 4 Dead 2, MetaMod:Source, and SourceMod with its bundled SDKTools and SDKHooks. v1.0.0 targets SourceMod **1.11.0.6970** and **1.12.0.7264**.

Extract the ZIP for your SourceMod version into `left4dead2/`, or copy `l4d2_nightvision.smx` to `left4dead2/addons/sourcemod/plugins/`. Change the map, restart the server, or run `sm plugins load l4d2_nightvision` in the server console.

If you also run L4D2 Players, set `sm_l4dp_nightvision_enabled 0` in its configuration to avoid duplicate lights.

## Configuration

SourceMod generates `left4dead2/cfg/sourcemod/l4d2_nightvision.cfg`. Live CVar changes take effect immediately.

| CVar | Default | Controls |
| --- | ---: | --- |
| `sm_nv_enabled` | `1` | Global switch. Setting it to `0` removes active lights. |
| `sm_nv_distance` | `500.0` | Default light range, `125.0`–`1000.0`. Updates active lights using the server default in place. |
| `sm_nv_doubletap` | `0.30` | Double-tap window in seconds, minimum `0.01`. |

## Build on Windows

Extract both official Windows builds. [SourceMod 1.11.0.6970](https://www.sourcemod.net/downloads.php?branch=1.11-dev) · [SourceMod 1.12 stable](https://www.sourcemod.net/downloads.php?branch=stable)

In PowerShell, run from the repository root and point both arguments at each build's `addons/sourcemod/scripting/spcomp.exe`. The script uses the `include/` folder beside each compiler.

```powershell
.\scripts\build.ps1 -SourceMod11 'C:\path\to\sm11\addons\sourcemod\scripting\spcomp.exe' `
    -SourceMod12 'C:\path\to\sm12\addons\sourcemod\scripting\spcomp.exe'
```

The `.smx` files go to `dist/sourcemod-1.11/` and `dist/sourcemod-1.12/`. Warnings fail the build.

## In-game checks

The original quick-toggle build passed local Windows listen-server checks for loading, toggling, distance updates, and unloading. The menu update has been compiled. Two-client light isolation, the visual effect at distance `500.0`, and compatibility with the target server's plugin set still need in-game verification.

1. Load the matching `.smx` and check `sm plugins list` and the SourceMod error log on both target versions.
2. Double-tap Shift to toggle both ways. Try a single tap, a long hold, a quick triple tap, and two slow taps. Check normal walking throughout.
3. Toggle with `!nv` and `sm_nv`. Mix both inputs within 0.45 seconds and check for one toggle and one private chat message.
4. Join with two human Survivors in the same dark area. Compare each player's view with only one light on, then with both on. Check the default distance of `500.0` and adjust it with a light active.
5. Check incapacitation, death and revival, Idle, free spectator, and taking over a Survivor. Check round end, map change, disconnect/reconnect, disable/re-enable, unload, and hot load. Enabling the light again should require manual input after cleanup.
6. Repeat the toggle and walking checks with the target server's existing plugins, including any flashlight plugin.

## License

Licensed under MIT. The dynamic light implementation comes from L4D2 Players. [License](LICENSE) · [Original source](https://github.com/gofurry/l4d2-plugin-players/blob/63b94913637123432c98ddd5a94b8cad767f67f4/plugin/include/l4d2_players/nightvision.inc)
