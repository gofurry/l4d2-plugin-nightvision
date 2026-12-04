# L4D2 Night Vision

**English** · [简体中文](README.zh-CN.md)

Personal white-light night vision and shared flares for living human Survivors in Left 4 Dead 2. Double-tap **Shift** (the walk key), type `!nv` in chat, or enter `sm_nv` in the client console to open or close the same Simplified Chinese menu. Normal walking still works. Both inputs share a 0.45-second cooldown.

| Key | Menu action |
| --- | --- |
| 1 | Toggle personal night vision |
| 2–4 | Increase, decrease or reset personal range across eight levels from 125 to 1000 |
| 5 | Carry one lit flare at your rear hip |
| 6 | Throw a flare toward your crosshair |
| 7 | Cycle warm orange, red-orange and white-orange for your next flare |
| 9 | Close the menu |

The game uses its slot bindings for the number keys. If 6, 7 or 9 are unbound, use `menuselect 6`, `menuselect 7` or `menuselect 9` in the client console while the menu is open. For physical keys, bind the matching slots, for example `bind 9 slot9`. Shift and `!nv` also close the menu.

You start with two flares. Carrying or throwing uses one after successful creation, and you regain one every 600 seconds by default, up to two. Carrying and throwing are independent, and you can carry one at a time. Flare stock, refill progress and color persist through map changes for your current connection.

Flares last two minutes by default, with stock smoke and sparks, a colored glow at the tip, and shared light. The carried flare uses the stock flare model at the rear hip and clears on death or Idle. The thrown flare uses the stock dropped flashlight model on a hidden physics prop. It keeps burning after landing or if the thrower leaves. Round end, map change and disabling flares remove both kinds. Personal night vision stays active while incapacitated and must be switched back on after death, Idle or round end. Your personal range resets at round end, on disconnect or when the main switch is turned off.

Other players can see your carried flare. To preview it yourself, pick option 5, switch to `thirdpersonshoulder` in the client console, then enter `sm_nvpreview` in the console or `!nvpreview` in chat. Repeat the preview command to hide it and use `firstperson` to restore the camera. The preview ends when the carried flare is removed.

## Install

Requires Left 4 Dead 2, MetaMod:Source, and SourceMod with its bundled SDKTools and SDKHooks. v1.0.0 targets SourceMod **1.11.0.6970** and **1.12.0.7264**.

Extract the ZIP for your SourceMod version into `left4dead2/`, or copy `l4d2_nightvision.smx` to `left4dead2/addons/sourcemod/plugins/`. Change the map, restart the server, or run `sm plugins load l4d2_nightvision` in the server console.

If you also run L4D2 Players, set `sm_l4dp_nightvision_enabled 0` in its configuration to avoid duplicate lights.

## Configuration

SourceMod generates `left4dead2/cfg/sourcemod/l4d2_nightvision.cfg`. Existing files keep their saved values. To use the updated defaults after upgrading, change these three lines in the file and run the same commands in the server console to apply them immediately.

```text
sm_nv_flare_duration 120.0
sm_nv_flare_carry_distance 300.0
sm_nv_flare_throw_distance 500.0
```

| CVar | Default | Controls |
| --- | ---: | --- |
| `sm_nv_enabled` | `1` | Global switch. Setting it to `0` closes the menu and removes personal lights and flares. |
| `sm_nv_distance` | `500.0` | Default light range, `125.0`–`1000.0`. Updates active lights using the server default in place. |
| `sm_nv_doubletap` | `0.30` | Double-tap window in seconds, minimum `0.01`. |
| `sm_nv_flare_enabled` | `1` | Flare switch. Setting it to `0` removes active flares immediately. |
| `sm_nv_flare_recharge` | `600.0` | Seconds per new refill cycle. A refill already scheduled keeps its deadline. |
| `sm_nv_flare_duration` | `120.0` | Lifetime in seconds for new flares. |
| `sm_nv_flare_carry_distance` | `300.0` | Light radius of new carried flares. |
| `sm_nv_flare_throw_distance` | `500.0` | Light radius of new thrown flares. |

## Build on Windows

Extract both official Windows builds. [SourceMod 1.11.0.6970](https://www.sourcemod.net/downloads.php?branch=1.11-dev) · [SourceMod 1.12 stable](https://www.sourcemod.net/downloads.php?branch=stable)

In PowerShell, run from the repository root and point both arguments at each build's `addons/sourcemod/scripting/spcomp.exe`. The script uses the `include/` folder beside each compiler.

```powershell
.\scripts\build.ps1 -SourceMod11 'C:\path\to\sm11\addons\sourcemod\scripting\spcomp.exe' `
    -SourceMod12 'C:\path\to\sm12\addons\sourcemod\scripting\spcomp.exe'
```

The `.smx` files go to `dist/sourcemod-1.11/` and `dist/sourcemod-1.12/`. Warnings fail the build.

## Compatibility

The carried flare uses the stock `pills` attachment. Its position is fitted to the stock Survivors, so custom models with that attachment may place it differently. The thrown flare uses native VPhysics for flight, rotation and collisions. The stock smoke retains its original color. Carry placement, flight and collision behavior require in-game checks, along with shared visibility, personal light isolation and server plugin compatibility.

## License

Licensed under MIT. The dynamic light implementation comes from L4D2 Players. [License](LICENSE) · [Original source](https://github.com/gofurry/l4d2-plugin-players/blob/63b94913637123432c98ddd5a94b8cad767f67f4/plugin/include/l4d2_players/nightvision.inc)
