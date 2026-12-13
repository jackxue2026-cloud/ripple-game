# 涟漪 Ripple

单指休闲小游戏：点一下水面激起水波，把漂浮的彩色水滴推到一起；同色相碰会合成更大一级（共 9 级）。按住越久水波越大。池塘挤满就结束，一局约一两分钟。

iPhone 原生 App（Swift + SwiftUI，iOS 18 起），声音实时合成，带震动。

**完整玩法、数值和做过的决定见 [docs/GAME_DESIGN.md](docs/GAME_DESIGN.md)。**

## 装到 iPhone 上

用 Xcode 打开 `Ripple.xcodeproj`，Signing 里选你的 Apple ID，连上 iPhone 按 ⌘R。详细步骤（给 Codex）见 [docs/CODEX_BUILD.md](docs/CODEX_BUILD.md)。

声音跟随 iPhone 的静音键：静音键打开时只有震动没有声音。

## 代码地图

| 文件 | 内容 |
|---|---|
| `Ripple/Game/Pond.swift` | 全部游戏规则和物理（纯逻辑，不依赖界面）。**调难度、手感改最上面的 `Tuning`** |
| `Ripple/Game/Levels.swift` | 18 个关卡的设定（目标、水波次数、时间、石头位置）。**改关卡难度改这里** |
| `Ripple/Game/Missions.swift` | 每局小任务：60 个任务的难度阶梯（`ladder`）和换任务规则 |
| `Ripple/Game/Palette.swift` | 9 级水滴的颜色和名字 |
| `Ripple/UI/GameModel.swift` | 把游戏逻辑接到界面、声音、震动 |
| `Ripple/UI/GameView.swift` | 画面（SwiftUI Canvas 每帧绘制）、标题页、结束页 |
| `Ripple/Feedback/Synth.swift` | 音效：AVAudioEngine 实时合成，没有音频文件 |
| `Ripple/Feedback/Haptics.swift` | 震动 |
| `tools/pond_sim/main.swift` | 自动乱点试玩 20 局，看一局能撑多久（调难度用） |
| `tools/level_sim/main.swift` | 自动闯关机器人，每关试 30 次，打印过关率、星数、用了几次水波 |

跑自动试玩（Mac 或 Linux 装了 Swift 就行）：

```bash
swiftc -O Ripple/Game/*.swift tools/pond_sim/main.swift -o /tmp/pond_sim && /tmp/pond_sim
```

当前参数下，随机乱点平均约 110 秒结束。

## 更新记录

- **第一批可玩性**：合成冲击波（合成时推开周围水滴，可能撞出连锁合成）；彩虹滴（碰到谁谁升一级，20 秒后偶尔出现，连击 6 次也奖励一颗）；颜色收集（标题页显示历史上合到过的颜色，第一次合出新颜色时庆祝）。参数在 `Tuning` 里：`comboWindow`、`wildChance`、`wildComboReward`、`shockStrength`、`shockRadius`。
- **第二批：闯关模式**：首页分「闯关」和「无尽模式」。18 关分 3 章（学会推 / 石头 / 彩虹），目标有「合出几颗某色」「限时得分」「撑过多久」；有的关限水波次数，有的限时间；过关按剩余次数、得分或池塘空不空给 1–3 星，过一关解锁下一关。新障碍石头：推不动、不能合成、水滴撞上会弹开。
- **第三批：回到无尽模式**：试玩后觉得闯关不如原来好玩（前几关水滴太少，失去了满池塘连环碰撞的乐趣），首页去掉闯关入口（代码保留在 `Levels.swift`，以后用「满池塘 + 限制条件」的方式再做）。新增每局 3 个小任务（60 个，逐步变难，完成后下一局换新的，有奖励分）；合出「莓」及以上时画面放慢一瞬、全屏闪光、粒子更多；连击数字越大字越大。彩虹滴变少（1.2%，连击 8 次奖励）。
- **漩涡道具（试验）**：一局约 3 个，点它一下原地转 2.5 秒，把周围水滴卷到一起碰撞合成；12 秒不点就消失。设计理由见 docs/GAME_DESIGN.md。
