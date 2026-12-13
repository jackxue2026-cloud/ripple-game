# AGENTS.md：给 Codex 的交接规则

这个仓库是「涟漪」iPhone 小游戏（Swift + SwiftUI）。分工：

| 谁 | 负责 | 不做 |
|---|---|---|
| Claude（云端） | 玩法、全部主要代码、按 Issue 修问题 | 在真机上运行 |
| Codex（Jack 的 Mac 上） | 拉代码、编译、模拟器截图、装到 Jack 的 iPhone、把问题写成 GitHub Issue；可以修**小的编译错误** | 改玩法、改 `Tuning` 里的数字、改声音震动设计、大改结构 |
| Jack | 真机试玩，说好不好玩 | 看代码 |

## 每一轮

1. `git fetch origin && git checkout <PR 分支名>`
2. 按 [docs/CODEX_BUILD.md](docs/CODEX_BUILD.md) 编译、模拟器跑一遍、截图。
3. 结果评论到 PR：编译是否通过、截图。
4. 有问题开 Issue：怎么重现、报错原文（完整复制）、截图。一个问题一个 Issue。
5. 通过后装到 Jack 的 iPhone 15 Pro Max。
6. 不要合并 PR，Jack 说可以才合并。

## 小编译错误可以直接修，但要

- 只改让它能编译的最少代码，不改任何数值。
- 单独一个 commit，信息写「Codex: 修编译错误 …」，并在 PR 评论里列出改了什么。
- 超过 20 行或不确定，开 Issue 给 Claude。

工程是 Xcode 16 起的「文件夹同步」格式：`Ripple/` 里新加的文件会自动进工程，不用改 project.pbxproj。

## 验收（Codex 能判断的）

- 编译零错误；`swiftc -O Ripple/Game/*.swift tools/pond_sim/main.swift` 能跑出结果。
- 模拟器：标题页（有 3 个本局任务）→ 开始 → 点水面有水波、水滴被推开、同色相碰会合成 → 一直不点，过一会儿出现「池塘满了」→ 结束页显示这局任务完成情况 →「再来一局」能重开。不崩溃。
- 右上角喇叭能静音；杀掉重开后「最高」分还在。
