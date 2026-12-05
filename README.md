**English** · [简体中文](README.zh-CN.md)

A tactical signal flare plugin for Left 4 Dead 2 with shared lighting, healing, speed boosts, damage reduction, and personal night vision.

## Controls

- Double-tap **Shift** or type `!flare` in chat to open or close the menu.
- Type `!flare_preview` in chat to show or hide your carried flare model in your own view, just like pressing **9**.

| Key | Action |
| --- | --- |
| 1 | Toggle night vision |
| 2–4 | Increase, decrease, or reset night vision range |
| 5 | Carry a signal flare |
| 6 | Throw a signal flare |
| 7 | Switch lighting color |
| 8 | Switch flare mode |
| 9 | Toggle visibility of your own carried flare |

## Signal Flares

- Start with 2 flares. By default, regain 1 every 10 minutes, up to 2.
- Carrying or throwing uses 1 flare. You can carry one at a time.
- Flares burn for 120 seconds by default.
- A thrown flare is removed early after 10 consecutive seconds with no living human Survivor within 1,000 units.

## Modes

| Mode | Color | Nearby Survivor | Carrier |
| --- | --- | --- | --- |
| Lighting | Warm orange / red-orange / white-orange | Shared lighting | Shared lighting |
| Healing | Green | +1 temporary health every 2 seconds | +1 temporary health every 2.5 seconds |
| Speed | Purple | +5% movement speed | +8% movement speed |
| Damage reduction | Blue | −10% damage from infected | −15% damage from infected |

Buffs apply only in Co-op and Realism, within a horizontal radius of 450 units and a vertical difference of up to 128 units. Healing is capped at 80 total health.

Different buff types can coexist, with one effect per type. Players carrying a buff flare receive only its carrier effect.

## Configuration

`cfg/sourcemod/l4d2_flare.cfg`

| CVar | Default | Description |
| --- | ---: | --- |
| `sm_flare_enabled` | 1 | Plugin switch |
| `sm_flare_nightvision_distance` | 500 | Default night vision range |
| `sm_flare_doubletap` | 0.30 | Double-tap window (seconds) |
| `sm_flare_items_enabled` | 1 | Signal flare switch |
| `sm_flare_recharge` | 600 | Refill interval (seconds) |
| `sm_flare_duration` | 120 | Burn time (seconds) |
| `sm_flare_carry_distance` | 300 | Carried flare light radius |
| `sm_flare_throw_distance` | 500 | Thrown flare light radius |
