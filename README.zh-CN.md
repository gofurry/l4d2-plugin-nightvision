# L4D2 Night Vision

[English](README.md) · **简体中文**

为《求生之路 2》中存活的真人生还者提供个人白光夜视。双击 **Shift**（静步键）、在聊天中输入 `!nv`，或在客户端控制台输入 `sm_nv`，即可开关夜视。原版静步照常生效，两种操作共用 0.45 秒冷却。

聊天输入 `!nvmenu` 或在客户端控制台输入 `sm_nvmenu` 可打开菜单。菜单可以开关夜视、调整个人照明距离（`125`–`1000`，共 8 档），或恢复服务器默认值。个人档位即时生效，在回合结束、断线或禁用功能时重置。

倒地时保留光源。死亡、闲置、离开生还者队伍、回合结束、换图、断线、卸载插件或禁用功能时，光源会清除。再次使用时手动开启即可。

## 安装

需要《求生之路 2》、MetaMod:Source、SourceMod 及其自带的 SDKTools、SDKHooks。v1.0.0 的目标版本为 SourceMod **1.11.0.6970** 和 **1.12.0.7264**。

将对应版本的 ZIP 解压到 `left4dead2/`，或将 `l4d2_nightvision.smx` 复制到 `left4dead2/addons/sourcemod/plugins/`。换图、重启服务器，或在服务器控制台执行 `sm plugins load l4d2_nightvision` 即可加载。

如果同时使用 L4D2 Players，请在其配置中设置 `sm_l4dp_nightvision_enabled 0`，避免重复光源。

## 配置

SourceMod 会生成 `left4dead2/cfg/sourcemod/l4d2_nightvision.cfg`。运行时修改 CVar 即时生效。

| CVar | 默认值 | 说明 |
| --- | ---: | --- |
| `sm_nv_enabled` | `1` | 功能总开关。设为 `0` 时立即清除光源。 |
| `sm_nv_distance` | `500.0` | 默认照明距离，范围 `125.0`–`1000.0`。直接更新采用服务器默认值的光源。 |
| `sm_nv_doubletap` | `0.30` | 双击窗口，单位为秒，最小值 `0.01`。 |

## Windows 本地编译

解压两个官方 Windows 构建。[SourceMod 1.11.0.6970](https://www.sourcemod.net/downloads.php?branch=1.11-dev) · [SourceMod 1.12 稳定版](https://www.sourcemod.net/downloads.php?branch=stable)

在仓库根目录中用 PowerShell 执行下列命令，分别传入两个版本的 `addons/sourcemod/scripting/spcomp.exe`。脚本使用各编译器同目录的 `include/`。

```powershell
.\scripts\build.ps1 -SourceMod11 'C:\path\to\sm11\addons\sourcemod\scripting\spcomp.exe' `
    -SourceMod12 'C:\path\to\sm12\addons\sourcemod\scripting\spcomp.exe'
```

`.smx` 分别输出至 `dist/sourcemod-1.11/` 和 `dist/sourcemod-1.12/`。编译出现警告时构建失败。

## 实机检查

上一版已在本地 Windows 主机模式验证加载、切换、距离更新和卸载。本次菜单改动已编译。双真人的光源隔离、`500.0` 距离的实际视觉效果，以及与目标服务器现有插件的兼容性仍待实机验证。

1. 分别在两个目标 SourceMod 版本加载对应 `.smx`，检查 `sm plugins list` 和 SourceMod 错误日志。
2. 双击 Shift 开启和关闭。测试单击、长按、快速三击和慢速两次按下，确认静步照常。
3. 使用 `!nv` 和 `sm_nv` 切换。在 0.45 秒内混用两种操作，确认只切换一次，且只有操作者收到提示。
4. 两名真人生还者在同一暗处测试，先让其中一人开启，再让两人同时开启，分别观察各自画面。检查 `500.0` 的实际照明效果，并在开启时调整距离。
5. 检查倒地、死亡和复活、闲置、旁观与重新接管。检查回合结束、换图、断线重连、禁用和重新启用、卸载和热加载。光源清除后应由玩家手动开启。
6. 在目标服务器现有插件组合下复测切换和静步，包括正在使用的手电筒插件。

## 许可证

采用 MIT 许可证。动态光源实现来自 L4D2 Players。[许可证](LICENSE) · [上游源码](https://github.com/gofurry/l4d2-plugin-players/blob/63b94913637123432c98ddd5a94b8cad767f67f4/plugin/include/l4d2_players/nightvision.inc)
