# L4D2 信号棒

[English](README.md) · **简体中文**

在《求生之路 2》中携带或投掷全员可见的战术信号棒。每枚信号棒可选照明、治疗、加速或减伤模式。插件也提供个人白光夜视仪。

存活的真人生还者可双击 **Shift**（静步键）、在聊天中输入 `!flare`，或在客户端控制台输入 `sm_flare`，开关同一个中文菜单。原版静步照常生效，菜单入口共用 0.45 秒冷却。

| 按键 | 功能 |
| --- | --- |
| 1 | 开关个人夜视仪 |
| 2–4 | 增大、减小或恢复默认夜视范围，从 125 到 1000 共八档 |
| 5 | 在后腰侧面携带一根燃烧的信号棒 |
| 6 | 朝准心投掷一根信号棒 |
| 7 | 照明模式下循环选择暖橙、红橙、白橙。增幅模式使用固定配色。 |
| 8 | 为下一枚信号棒循环选择照明、治疗、加速和减伤 |
| 9 | 查看或切换自身信号棒模型的可见状态 |

游戏通过原版槽位绑定接收数字键。若某个键未绑定，可在菜单打开时输入对应的控制台命令，例如 `menuselect 8`。

初始有两枚信号棒。每次成功携带或投掷扣一枚，默认每 600 秒补给一枚，最多两枚。携带和投掷可独立使用，同时最多携带一根。当前连接的库存、补给进度、模式和配色在换图后保留。每枚信号棒使用点燃时选择的模式和配色。

信号棒默认燃烧 120 秒。照明模式带原版烟雾、火星、可着色高光和共享照明。携带版在死亡或闲置时清理。投掷版使用原生 VPhysics，落地或投掷者断线后仍继续燃烧。回合结束、换图或禁用信号棒会清理两种信号棒。个人夜视仪在倒地时保持，死亡、闲置或回合结束后需手动再开。夜视范围在回合结束、断线或关闭总开关时重置。

四种模式的投掷信号棒均每秒检查一次。若连续观测满 10 秒，三维距离 1000 单位内一直没有存活的真人生还者，信号棒会提前回收。仍存活的倒地真人也计入，Bot 不阻止回收。提前回收不改变库存和补给进度。如果创建夜视光源或信号棒会使空闲 Edict 不足 32 个，插件会静默拒绝此次创建。

增幅仅在战役和写实模式下生效，适用于存活且未倒地、未挂边的真人和 Bot 生还者。范围为水平半径 450、垂直高度差最多 128，可穿墙。投掷后的信号棒在飞行和落地时均提供普通增幅。增幅信号棒的携带者只获得自身的携带者增幅。普通目标可同时获得不同类型的增幅，同类效果最多生效一次。

| 模式 | 范围内生还者 | 携带者 |
| --- | --- | --- |
| 治疗（绿） | 每 2 秒 +1 虚血，总生命上限 80 | 每 2.5 秒 +1，沿用相同上限 |
| 加速（紫） | +5% 移动速度 | +8% |
| 减伤（蓝） | 感染者伤害降低 10% | 降低 15% |

增幅信号棒使用半径 100 的弱光、同色高光和原版可着色蒸汽。插件静默运行。

其他玩家可以看到你携带的信号棒。菜单 5 会显示身上这枚信号棒的实际模式。要查看自己的模型，可在客户端控制台输入 `thirdpersonshoulder`，再按菜单 9 或在聊天输入 `!flare_preview`（控制台为 `sm_flare_preview`）。再次操作可隐藏模型，输入 `firstperson` 可恢复第一人称。携带的信号棒消失时，预览自动关闭。

## 安装

需要《求生之路 2》、MetaMod:Source、SourceMod 及其自带的 SDKTools、SDKHooks。v1.0.0 的目标版本为 SourceMod **1.11.0.6970** 和 **1.12.0.7264**。

从旧版升级时先移除旧插件的二进制文件。将对应版本的 ZIP 解压到 `left4dead2/`，或将 `l4d2_flare.smx` 复制到 `left4dead2/addons/sourcemod/plugins/`。换图、重启服务器，或在服务器控制台执行 `sm plugins load l4d2_flare` 即可加载。

如果同时使用 L4D2 Players，请在其配置中设置 `sm_l4dp_nightvision_enabled 0`，避免重复光源。

## 配置

SourceMod 会生成 `left4dead2/cfg/sourcemod/l4d2_flare.cfg`。如需沿用旧配置的设定，请按下表中的变量名将对应值填入新文件。

| CVar | 默认值 | 说明 |
| --- | ---: | --- |
| `sm_flare_enabled` | `1` | 功能总开关。设为 `0` 时立即关闭菜单并清除个人夜视光源和信号棒。 |
| `sm_flare_nightvision_distance` | `500.0` | 默认夜视范围，`125.0`–`1000.0`。直接更新采用服务器默认值的光源。 |
| `sm_flare_doubletap` | `0.30` | 双击窗口，单位为秒，最小值 `0.01`。 |
| `sm_flare_items_enabled` | `1` | 信号棒开关。设为 `0` 时立即清除信号棒。 |
| `sm_flare_recharge` | `600.0` | 新补给周期的秒数，已经安排好的下次补给保持原定时间。 |
| `sm_flare_duration` | `120.0` | 新信号棒的持续时间，单位为秒。 |
| `sm_flare_carry_distance` | `300.0` | 照明模式下新携带信号棒的照明半径。 |
| `sm_flare_throw_distance` | `500.0` | 照明模式下新投掷信号棒的照明半径。 |

## Windows 本地编译

解压两个官方 Windows 构建。[SourceMod 1.11.0.6970](https://www.sourcemod.net/downloads.php?branch=1.11-dev) · [SourceMod 1.12 稳定版](https://www.sourcemod.net/downloads.php?branch=stable)

在仓库根目录中用 PowerShell 执行下列命令，分别传入两个版本的 `addons/sourcemod/scripting/spcomp.exe`。脚本使用各编译器同目录的 `include/`。

```powershell
.\scripts\build.ps1 -SourceMod11 'C:\path\to\sm11\addons\sourcemod\scripting\spcomp.exe' `
    -SourceMod12 'C:\path\to\sm12\addons\sourcemod\scripting\spcomp.exe'
```

脚本将 `l4d2_flare.smx` 分别输出至 `dist/sourcemod-1.11/` 和 `dist/sourcemod-1.12/`。编译出现警告时构建失败。

## 兼容性

携带信号棒使用原版生还者的 `pills` 附着点，位置按原版模型校准。自定义模型的携带位置可能不同。

加速光环在玩家已有的速度值上乘以倍率。如果其他插件改变了速度，光环会让出控制并保留新值，直到玩家离开光环。减伤通过 SDKHooks 对感染者造成的当次伤害应用一次倍率。最终伤害可能受其他伤害插件的处理顺序影响。

## 许可证

采用 MIT 许可证。动态光源实现来自 L4D2 Players。虚血计算和光环计时参考 L4D2 Gnome Healer。[许可证](LICENSE) · [L4D2 Players](https://github.com/gofurry/l4d2-plugin-players/blob/63b94913637123432c98ddd5a94b8cad767f67f4/plugin/include/l4d2_players/nightvision.inc) · [L4D2 Gnome Healer](https://github.com/gofurry/l4d2-plugin-gnome_healer)
