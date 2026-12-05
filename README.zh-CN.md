# L4D2 Night Vision

[English](README.md) · **简体中文**

为《求生之路 2》中存活的真人生还者提供个人白光夜视和全员可见的照明弹。双击 **Shift**（静步键）、在聊天中输入 `!nv`，或在客户端控制台输入 `sm_nv`，均可开关同一个中文菜单。原版静步照常生效，两种操作共用 0.45 秒冷却。

| 按键 | 功能 |
| --- | --- |
| 1 | 开关个人夜视仪 |
| 2–4 | 增大、减小或恢复默认照明范围，个人范围从 125 到 1000 共八档 |
| 5 | 在后腰侧面携带一根燃烧的照明棒 |
| 6 | 朝准心发射一根照明棒 |
| 7 | 照明模式下循环选择暖橙、红橙、白橙。增幅模式使用固定配色。 |
| 8 | 为下一枚照明弹循环选择照明、治疗、加速和减伤 |
| 9 | 显示或隐藏自己身上携带的照明棒 |

游戏通过原版槽位绑定接收数字键。若某个键未绑定，可在菜单打开时输入对应的控制台命令，例如 `menuselect 8`。双击 Shift 或输入 `!nv` 也可关闭菜单。

初始有两枚照明弹。每次成功携带或发射扣一枚，默认每 600 秒补给一枚，最多两枚。携带和发射可独立使用，同时最多携带一根。当前连接的库存、补给进度、模式和配色在换图后保留。每枚照明弹使用点燃时选择的模式和配色。

照明棒默认燃烧 120 秒。照明模式带原版烟雾、火星、可着色高光和共享照明。携带版在死亡或闲置时清理。投掷版落地或发射者断线后仍继续燃烧。回合结束、换图或禁用照明弹会清理两种照明棒。个人夜视在倒地时保持，死亡、闲置或回合结束后需手动再开。个人范围在回合结束、断线或关闭总开关时重置。

增幅仅在战役和写实模式下生效。范围为水平半径 450、垂直高度差最多 128，可穿墙，适用于存活且未倒地、未挂边的真人和 Bot 生还者。发射后的照明弹提供范围内的普通增幅。增幅弹携带者只获得自身的携带者增幅。普通目标可同时获得不同类型的增幅，同类效果最多生效一次。

| 模式 | 范围内生还者 | 携带者 |
| --- | --- | --- |
| 治疗（绿） | 每 2 秒 +1 虚血，总生命上限 80 | 每 2.5 秒 +1，沿用相同上限 |
| 加速（紫） | +5% 移动速度 | +8% |
| 减伤（蓝） | 感染者伤害降低 10% | 降低 15% |

增幅弹使用半径 100 的弱光、同色高光和原版可着色蒸汽。插件静默运行。

其他玩家可以看到你携带的照明棒。菜单 5 会显示身上这枚照明棒的实际模式。要查看自己的模型，可在客户端控制台输入 `thirdpersonshoulder`，再按菜单 9 或在聊天输入 `!nvpreview`（控制台为 `sm_nvpreview`）。再次操作可隐藏模型，输入 `firstperson` 可恢复第一人称。携带照明棒消失时，预览自动关闭。

## 安装

需要《求生之路 2》、MetaMod:Source、SourceMod 及其自带的 SDKTools、SDKHooks。v1.0.0 的目标版本为 SourceMod **1.11.0.6970** 和 **1.12.0.7264**。

将对应版本的 ZIP 解压到 `left4dead2/`，或将 `l4d2_nightvision.smx` 复制到 `left4dead2/addons/sourcemod/plugins/`。换图、重启服务器，或在服务器控制台执行 `sm plugins load l4d2_nightvision` 即可加载。

如果同时使用 L4D2 Players，请在其配置中设置 `sm_l4dp_nightvision_enabled 0`，避免重复光源。

## 配置

SourceMod 会生成 `left4dead2/cfg/sourcemod/l4d2_nightvision.cfg`。已有文件会继续使用保存的值。如果现有配置仍为 60 秒，可改为 `sm_nv_flare_duration 120.0`，对新生成的照明弹生效。

```text
sm_nv_flare_duration 120.0
sm_nv_flare_carry_distance 300.0
sm_nv_flare_throw_distance 500.0
```

| CVar | 默认值 | 说明 |
| --- | ---: | --- |
| `sm_nv_enabled` | `1` | 功能总开关。设为 `0` 时立即关闭菜单并清除个人光源和照明棒。 |
| `sm_nv_distance` | `500.0` | 默认照明距离，范围 `125.0`–`1000.0`。直接更新采用服务器默认值的光源。 |
| `sm_nv_doubletap` | `0.30` | 双击窗口，单位为秒，最小值 `0.01`。 |
| `sm_nv_flare_enabled` | `1` | 照明弹开关。设为 `0` 时立即清除照明棒。 |
| `sm_nv_flare_recharge` | `600.0` | 新补给周期的秒数，已经安排好的下次补给保持原定时间。 |
| `sm_nv_flare_duration` | `120.0` | 新照明棒的持续时间，单位为秒。 |
| `sm_nv_flare_carry_distance` | `300.0` | 照明模式下新携带照明棒的照明半径。 |
| `sm_nv_flare_throw_distance` | `500.0` | 照明模式下新投掷照明棒的照明半径。 |

## Windows 本地编译

解压两个官方 Windows 构建。[SourceMod 1.11.0.6970](https://www.sourcemod.net/downloads.php?branch=1.11-dev) · [SourceMod 1.12 稳定版](https://www.sourcemod.net/downloads.php?branch=stable)

在仓库根目录中用 PowerShell 执行下列命令，分别传入两个版本的 `addons/sourcemod/scripting/spcomp.exe`。脚本使用各编译器同目录的 `include/`。

```powershell
.\scripts\build.ps1 -SourceMod11 'C:\path\to\sm11\addons\sourcemod\scripting\spcomp.exe' `
    -SourceMod12 'C:\path\to\sm12\addons\sourcemod\scripting\spcomp.exe'
```

`.smx` 分别输出至 `dist/sourcemod-1.11/` 和 `dist/sourcemod-1.12/`。编译出现警告时构建失败。

## 兼容性

后腰携带依赖 `pills` 附着点，位置按原版生还者模型校准。带有该附着点的自定义模型可能出现位置偏差。投掷版使用原生 VPhysics。加速期间如果其他插件改变了速度，本插件会放弃本次控制，直到生还者离开加速光环。增幅视觉与服务器插件共存效果待实机验收。

## 许可证

采用 MIT 许可证。动态光源实现来自 L4D2 Players。虚血计算和光环计时参考 L4D2 Gnome Healer。[许可证](LICENSE) · [L4D2 Players](https://github.com/gofurry/l4d2-plugin-players/blob/63b94913637123432c98ddd5a94b8cad767f67f4/plugin/include/l4d2_players/nightvision.inc) · [L4D2 Gnome Healer](https://github.com/gofurry/l4d2-plugin-gnome_healer)
