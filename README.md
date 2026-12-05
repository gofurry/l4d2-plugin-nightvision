# L4D2 Night Vision

**English** · [简体中文](README.zh-CN.md)

Personal white-light night vision and shared flares for living human Survivors in Left 4 Dead 2. Double-tap **Shift** (the walk key), type `!nv` in chat, or enter `sm_nv` in the client console to open or close the same Simplified Chinese menu. Normal walking still works. Both inputs share a 0.45-second cooldown.

| Key | Menu action |
| --- | --- |
| 1 | Toggle personal night vision |
| 2–4 | Increase, decrease or reset personal range across eight levels from 125 to 1000 |
| 5 | Carry one lit flare at your rear hip |
| 6 | Throw a flare toward your crosshair |
| 7 | Cycle warm orange, red-orange and white-orange in lighting mode. Aura colors are fixed. |
| 8 | Cycle lighting, healing, speed and damage reduction for your next flare |
| 9 | Show or hide your own carried flare model |

The game uses its slot bindings for the number keys. If a key is unbound, enter the corresponding `menuselect` command while the menu is open, for example `menuselect 8`. Double-tapping Shift or typing `!nv` also closes the menu.

You start with two flares. Carrying or throwing uses one after successful creation, and you regain one every 600 seconds by default, up to two. You can carry one at a time and throw independently. Stock, refill progress, mode and color persist through map changes for your current connection. Each flare keeps the mode and color selected when lit.

Flares last 120 seconds by default. Lighting mode uses stock smoke and sparks, a colored glow at the tip, and shared light. A carried flare clears on death or Idle. A thrown flare keeps burning after landing or if the thrower leaves. Round end, map change and disabling flares remove both kinds. Personal night vision stays active while incapacitated and must be switched back on after death, Idle or round end. Your personal range resets at round end, on disconnect or when the main switch is turned off.

In Coop and Realism, auras affect standing human and bot Survivors within 450 units horizontally and 128 units vertically, including through walls. Thrown flares grant the nearby effect. Aura carriers receive only their own carrier effect. Nearby effects of different types can coexist, with one effect per type.

| Mode | Nearby Survivor | Carrier |
| --- | --- | --- |
| Healing (green) | +1 temporary health every 2 seconds, up to 80 combined health | +1 every 2.5 seconds, same cap |
| Speed (purple) | +5% movement speed | +8% |
| Damage reduction (blue) | 10% less damage from infected | 15% less |

Aura flares use 100-unit dim light, a tinted glow and stock tinted steam. The plugin runs silently.

Other players can see your carried flare. Option 5 shows the mode of the flare you are carrying. To see the model yourself, switch to `thirdpersonshoulder` in the client console, then press menu key 9 or type `!nvpreview` in chat (`sm_nvpreview` in the console). Repeat to hide the model. Use `firstperson` to restore the camera. The preview ends when the carried flare is removed.

## Install

Requires Left 4 Dead 2, MetaMod:Source, and SourceMod with its bundled SDKTools and SDKHooks. v1.0.0 targets SourceMod **1.11.0.6970** and **1.12.0.7264**.

Extract the ZIP for your SourceMod version into `left4dead2/`, or copy `l4d2_nightvision.smx` to `left4dead2/addons/sourcemod/plugins/`. Change the map, restart the server, or run `sm plugins load l4d2_nightvision` in the server console.

If you also run L4D2 Players, set `sm_l4dp_nightvision_enabled 0` in its configuration to avoid duplicate lights.

## Configuration

SourceMod generates `left4dead2/cfg/sourcemod/l4d2_nightvision.cfg`. Existing files keep their saved values. If your file still sets a 60-second lifetime, set `sm_nv_flare_duration 120.0` for newly lit flares.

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
| `sm_nv_flare_carry_distance` | `300.0` | Light radius of new carried flares in lighting mode. |
| `sm_nv_flare_throw_distance` | `500.0` | Light radius of new thrown flares in lighting mode. |

## Build on Windows

Extract both official Windows builds. [SourceMod 1.11.0.6970](https://www.sourcemod.net/downloads.php?branch=1.11-dev) · [SourceMod 1.12 stable](https://www.sourcemod.net/downloads.php?branch=stable)

In PowerShell, run from the repository root and point both arguments at each build's `addons/sourcemod/scripting/spcomp.exe`. The script uses the `include/` folder beside each compiler.

```powershell
.\scripts\build.ps1 -SourceMod11 'C:\path\to\sm11\addons\sourcemod\scripting\spcomp.exe' `
    -SourceMod12 'C:\path\to\sm12\addons\sourcemod\scripting\spcomp.exe'
```

The `.smx` files go to `dist/sourcemod-1.11/` and `dist/sourcemod-1.12/`. Warnings fail the build.

## Compatibility

The carried flare uses the stock `pills` attachment. Its position is fitted to the stock Survivors, so custom models with that attachment may place it differently. The thrown flare uses native VPhysics. When another plugin changes a Survivor's speed during a speed aura, this plugin yields until that Survivor leaves the aura. Aura visuals and coexistence with other server plugins still need in-game verification.

## License

Licensed under MIT. The dynamic light implementation comes from L4D2 Players. The temporary-health calculation and aura timing follow L4D2 Gnome Healer. [License](LICENSE) · [L4D2 Players](https://github.com/gofurry/l4d2-plugin-players/blob/63b94913637123432c98ddd5a94b8cad767f67f4/plugin/include/l4d2_players/nightvision.inc) · [L4D2 Gnome Healer](https://github.com/gofurry/l4d2-plugin-gnome_healer)
