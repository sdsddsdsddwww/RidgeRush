# 峰境狂飙 Ridge Rush

参考《极限国度》（Riders Republic）玩法的 Godot 4.8 第三人称极限运动游戏：**高山滑雪 / 速降单车 / 翼装飞行** 三项运动，通过**转体、后空翻、抓板/抓把、横滚、穿环、贴地飞行**等特技动作累积分数，按分数获得 **1–3 颗星**，三项星数累计计入存档。

## 直接运行

- Windows：双击 `build/RidgeRush.exe`（单文件，已内嵌资源包，无需安装）。
- 从源码运行：用 Godot 4.8 打开本目录，按 F5；或
  `Godot_v4.8-stable_win64_console.exe --path E:\GODOT\RidgeRush`

## 操作

| 场景 | 按键 | 作用 |
| --- | --- | --- |
| 菜单 | `1` / `2` / `3`、`←` `→` + `Enter` | 选择滑雪 / 单车 / 翼装 |
| 菜单 / 结算 | `Enter` / `Space` / `R` | 再来一次（结算页）；`Esc` 返回菜单 |
| 地面（滑雪 / 单车） | `A` `D` 或 `←` `→` | 转向 |
| | `W` 或 `↑` | 加速 |
| | `S` 或 `↓` | 刹车 / 减速 |
| | `Space` | 豚跳（Ollie）；在跳台上起跳可飞得更高 |
| | `Shift` | 极限冲刺（消耗冲刺槽） |
| 空中（滑雪 / 单车） | `A` `D` 或 `←` `→` | 转体（每 360° 计分并累加连击倍率） |
| | `S` 或 `↓` | 后空翻（每 360° 计分） |
| | `W` 或 `↑`（按住） | 抓板 / 抓把飞跃 |
| 翼装飞行 | `A` `D` 或 `←` `→` | 左右转向并压坡度 |
| | `W` 俯冲 / `S` 拉升 | 控制俯仰与速度（俯冲越快，拉升可跃起） |
| | `Shift` | 横滚 360° 特技 |
| 游戏中 | `R` 重来 · `Esc` 返回菜单 | |

## 玩法与计分

- **转体 360°** +420（每 360° 计一次，可连续多圈）
- **后空翻 360°** +560
- **抓板动作 / 抓把飞跃** +260（按住抓板键 0.42 秒生效）
- **横滚 360°**（翼装） +320
- **穿环** +260，连续穿环有环连击倍率；漏环不计分
- **贴地飞行**（翼装离地 < 7.5 m）每 0.5 秒 +55
- **落地**：在空中连续完成多个特技会提升连击倍率（最高 ×6），干净落地时统一结算；落地姿态歪斜超过 70° 会摔倒并在检查点重生
- **完赛**：计时奖励按标准用时（滑雪 46 s / 单车 48 s / 翼装 42 s）折算每秒 +55，完赛奖励 +800
- **星星门槛**：
  - 滑雪 / 单车：1★ 2200 · 2★ 6500 · 3★ 13000
  - 翼装：1★ 1800 · 2★ 5200 · 3★ 10500
- 存档：`user://ridge_save.cfg`（Windows 位于 `%APPDATA%\Godot\app_userdata\峰境狂飙 Ridge Rush\`），记录每项的**历史最高分**和**已获星数**；`user://` 的 APPDATA 重定向到 E 盘时也落在 E 盘。

## 关卡

- **高山滑雪**：积雪雪道、沙丘起伏、木制跳台、旗门、松树雪松、热气球与终点拱门，蓝色雪峰山峦。
- **速降单车**：黄昏暖色天空下的林间土路、连续起伏的土坡跳台、旗门和终点拱门。
- **翼装飞行**：高空 27 m 峡谷起步，俯冲穿越 17 个发光圆环，峡谷底部有河流、河岸松林与雪顶山峰。

## 工程结构

```
E:\GODOT\RidgeRush
├─ build/RidgeRush.exe          导出的 Windows 可执行文件（内嵌 pck）
├─ scenes/main.tscn             主场景（Node3D + main.gd）
├─ scripts/
│   ├─ main.gd                  主流程：输入映射、环境/灯光、菜单展示场景、相机、音频、存档、HUD 驱动
│   ├─ course.gd                Course 类：地形高度场、跳台/圆环/旗门、地形网格、道具与模型生成
│   ├─ rider.gd                 Rider 类：三项运动的运动学、空中特技、落地/摔倒、穿环、进度
│   └─ ui.gd                    GameUI 类：菜单卡片（SubViewport 实时 3D 模型）、HUD、结算面板、StarRow/ProgressTrack
├─ assets/
│   ├─ models/*.glb             Blender 导出的 9 个模型（三项运动员、松树、雪松、热气球、跳台、拱门、旗帜）
│   ├─ audio/                   12 个合成音效 wav + 3 首 CC0 BGM（ogg）+ BGM_CREDITS.txt
│   └─ fonts/                   LilitaOne（OFL）+ ZCOOLKuaiLe（OFL）
├─ tools/
│   ├─ blender_build_assets.py  Blender 4.5 建模脚本（导出上述 GLB）
│   └─ gen_audio.py             纯 Python 标准库合成音效
├─ tests/smoke_runner.gd        实机冒烟回归（37 项断言 + 14 张截图）
└─ docs/shots/                  最新回归截图
```

## UI 设计参考（GamRef MCP）

UI 遵循 [GamRef](https://gamref.com/mcp) 的成熟游戏界面模式（先用 `get_pattern_summary` 再取 Spec，最后按像素需要取截图）：

- **HUD**：关键数值稳定落角（左上计时 / 右上得分与星级 / 左下速度 / 右下冲刺），星级里程碑进度条与得分同区呈现，按键提示在开局 9 秒后淡出，避免常驻壳信息过载。
- **结算**：结果标题 → 星级奖励堆 → 星级进度与目标差额 → 分数明细 → 主操作「再来一次」；主按钮显著大于次按钮「换个项目」，且不重复展示同一句下一星提示。
- **设计令牌**：统一 `TOKENS`（底色、文本、金色、圆角、边距）与三项运动主题色，保证菜单 / HUD / 结算一致。
- **菜单卡片**：未挑战项目显示「目标 X 分起 ★」，把星级目标前置。

GamRef 远程 MCP 已写入 `~/.workbuddy/mcp.json`（`https://gamref.com/api/mcp`）；该服务为 Pro + OAuth 登录，未授权时端点返回 401。完成 OAuth 授权后，可在 WorkBuddy 中调用 `get_pattern_summary` / `find_patterns` / `get_screen_spec` 等工具继续按真实上线案例做第二轮 UI 对齐。

## 资源署名

- BGM：CC0（详见 `assets/audio/BGM_CREDITS.txt`）
- 字体：Lilita One（SIL OFL 1.1，`assets/fonts/OFL.txt`）、站酷快乐体（SIL OFL 1.1）
- 模型与音效：本项目脚本原创生成

## 重新生成资源

```powershell
# Blender 建模（约 10 秒）
& 'E:\GODOT\tools\blender\blender-4.5.2-windows-x64\blender.exe' --background --python 'E:\GODOT\RidgeRush\tools\blender_build_assets.py'
# 重新导入 Godot
& 'E:\GODOT\Godot_v4.8-stable_win64_console.exe' --headless --path 'E:\GODOT\RidgeRush' --import
# 音效
python 'E:\GODOT\RidgeRush\tools\gen_audio.py'
```

## 冒烟回归测试

```powershell
$env:APPDATA='E:\GODOT\appdata'; $env:LOCALAPPDATA='E:\GODOT\cache'
Remove-Item 'E:\GODOT\appdata\Godot\app_userdata\峰境狂飙 Ridge Rush\ridge_save.cfg' -ErrorAction SilentlyContinue
& 'E:\GODOT\Godot_v4.8-stable_win64_console.exe' --path 'E:\GODOT\RidgeRush' --script res://tests/smoke_runner.gd
```

最新结果：**37 PASS / 0 FAIL**（状态驱动判定，避免帧率波动导致跳台/摔倒用例偶发误判），覆盖菜单三卡片与循环选择、三项运动的倒计时/跳台起飞/空中特技/干净落地/分数/结算/星级、摔倒与检查点重生、翼装横滚/穿环、存档持久化与返回菜单累计星数。

## 导出 Windows 版

```powershell
$env:APPDATA='E:\GODOT\editor_data'; $env:LOCALAPPDATA='E:\GODOT\editor_data\cache'
& 'E:\GODOT\Godot_v4.8-stable_win64_console.exe' --headless --path 'E:\GODOT\RidgeRush' --export-release "Windows Desktop" 'E:\GODOT\RidgeRush\build\RidgeRush.exe'
```