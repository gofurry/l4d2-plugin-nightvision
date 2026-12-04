# L4D2 Night Vision

[English](README.md) · **简体中文**

为《求生之路 2》中存活的真人生还者提供个人白光夜视和全员可见的照明弹。双击 **Shift**（静步键）、在聊天中输入 `!nv`，或在客户端控制台输入 `sm_nv`，均可开关同一个中文菜单。原版静步照常生效，两种操作共用 0.45 秒冷却。

| 按键 | 功能 |
| --- | --- |
| 1 | 开关个人夜视仪 |
| 2–4 | 增大、减小或恢复默认照明范围，个人范围从 125 到 1000 共八档 |
| 5 | 在后腰侧面携带一根燃烧的照明棒 |
| 6 | 朝准心发射一根照明棒 |
| 7 | 为下一枚照明弹循环选择暖橙、红橙、白橙 |
| 9 | 关闭菜单 |

游戏通过原版槽位绑定接收数字键。若客户端的 6、7 或 9 未绑定，菜单打开时可在客户端控制台输入 `menuselect 6`、`menuselect 7` 或 `menuselect 9`。如要使用实体数字键，可绑定相应槽位，例如 `bind 9 slot9`。双击 Shift 与 `!nv` 也可关闭菜单。

初始有两枚照明弹。每次成功携带或发射扣一枚，默认每 600 秒补给一枚，最多两枚。携带和发射可独立使用，同时最多携带一根。当前连接的库存、补给进度和配色在换图后保留。

照明棒默认燃烧两分钟，带原版烟雾和火星、可着色的棒尖高光及共享照明。携带版使用原版照明棒模型，挂在后腰侧面，死亡或闲置时清理。投掷版用隐藏的物理道具带动原版手电筒模型，落地或发射者断线后仍继续燃烧。回合结束、换图或禁用照明弹会清理两种照明棒。个人夜视在倒地时保持，死亡、闲置或回合结束后需手动再开。个人范围在回合结束、断线或关闭总开关时重置。

其他玩家可以看到你携带的照明棒。要查看自己的模型，先按菜单 5，再在客户端控制台输入 `thirdpersonshoulder`，然后在控制台输入 `sm_nvpreview`，或在聊天输入 `!nvpreview`。再次输入预览命令可关闭预览，控制台输入 `firstperson` 可恢复第一人称。携带照明棒消失时，预览自动关闭。

## 安装

需要《求生之路 2》、MetaMod:Source、SourceMod 及其自带的 SDKTools、SDKHooks。v1.0.0 的目标版本为 SourceMod **1.11.0.6970** 和 **1.12.0.7264**。

将对应版本的 ZIP 解压到 `left4dead2/`，或将 `l4d2_nightvision.smx` 复制到 `left4dead2/addons/sourcemod/plugins/`。换图、重启服务器，或在服务器控制台执行 `sm plugins load l4d2_nightvision` 即可加载。

如果同时使用 L4D2 Players，请在其配置中设置 `sm_l4dp_nightvision_enabled 0`，避免重复光源。

## 配置

SourceMod 会生成 `left4dead2/cfg/sourcemod/l4d2_nightvision.cfg`。已有文件会继续使用保存的值。升级后如需采用新默认值，请修改配置中的这三行。也可在服务器控制台执行同样的命令即时生效。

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
| `sm_nv_flare_carry_distance` | `300.0` | 新携带照明棒的照明半径。 |
| `sm_nv_flare_throw_distance` | `500.0` | 新投掷照明棒的照明半径。 |

## Windows 本地编译

解压两个官方 Windows 构建。[SourceMod 1.11.0.6970](https://www.sourcemod.net/downloads.php?branch=1.11-dev) · [SourceMod 1.12 稳定版](https://www.sourcemod.net/downloads.php?branch=stable)

在仓库根目录中用 PowerShell 执行下列命令，分别传入两个版本的 `addons/sourcemod/scripting/spcomp.exe`。脚本使用各编译器同目录的 `include/`。

```powershell
.\scripts\build.ps1 -SourceMod11 'C:\path\to\sm11\addons\sourcemod\scripting\spcomp.exe' `
    -SourceMod12 'C:\path\to\sm12\addons\sourcemod\scripting\spcomp.exe'
```

`.smx` 分别输出至 `dist/sourcemod-1.11/` 和 `dist/sourcemod-1.12/`。编译出现警告时构建失败。

## 兼容性

后腰携带依赖 `pills` 附着点，位置按原版生还者模型校准。带有该附着点的自定义模型可能出现位置偏差。投掷版由原生 VPhysics 处理飞行、旋转与碰撞。原版烟雾保留原色。携带位置、投掷和碰撞表现需实机验收，双真人共享照明、个人夜视隔离和服务器插件兼容性也需单独确认。

## 许可证

采用 MIT 许可证。动态光源实现来自 L4D2 Players。[许可证](LICENSE) · [上游源码](https://github.com/gofurry/l4d2-plugin-players/blob/63b94913637123432c98ddd5a94b8cad767f67f4/plugin/include/l4d2_players/nightvision.inc)
