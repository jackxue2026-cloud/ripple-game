# 涟漪 Ripple

单指休闲小游戏：点一下水面激起水波，把漂浮的彩色水滴推到一起；同色相碰会合成更大一级（共 9 级）。按住越久水波越大。池塘挤满就结束，一局约一两分钟。

仓库里有两个版本：

| 目录 | 是什么 |
|---|---|
| `Ripple/`、`Ripple.xcodeproj` | **iPhone 原生 App**（Swift + SwiftUI，iOS 18 起），声音实时合成，带震动 |
| `web/index.html` | 最早的网页试玩版，双击就能在浏览器里玩 |

## 装到 iPhone 上

用 Xcode 打开 `Ripple.xcodeproj`，Signing 里选你的 Apple ID，连上 iPhone 按 ⌘R。详细步骤（给 Codex）见 [docs/CODEX_BUILD.md](docs/CODEX_BUILD.md)。

声音跟随 iPhone 的静音键：静音键打开时只有震动没有声音。

## 代码地图

| 文件 | 内容 |
|---|---|
| `Ripple/Game/Pond.swift` | 全部游戏规则和物理（纯逻辑，不依赖界面）。**调难度、手感改最上面的 `Tuning`** |
| `Ripple/Game/Palette.swift` | 9 级水滴的颜色和名字 |
| `Ripple/UI/GameModel.swift` | 把游戏逻辑接到界面、声音、震动 |
| `Ripple/UI/GameView.swift` | 画面（SwiftUI Canvas 每帧绘制）、标题页、结束页 |
| `Ripple/Feedback/Synth.swift` | 音效：AVAudioEngine 实时合成，没有音频文件 |
| `Ripple/Feedback/Haptics.swift` | 震动 |
| `tools/pond_sim/main.swift` | 自动乱点试玩 20 局，看一局能撑多久（调难度用） |

跑自动试玩（Mac 或 Linux 装了 Swift 就行）：

```bash
swiftc -O Ripple/Game/*.swift tools/pond_sim/main.swift -o /tmp/pond_sim && /tmp/pond_sim
```

当前参数下，随机乱点平均约 110 秒结束。

## 网页版本地打开

双击 `web/index.html` 即可。想用手机玩：在 `web/` 里运行 `python3 -m http.server 8080`，同一 Wi‑Fi 下手机打开 `http://电脑IP:8080`。
