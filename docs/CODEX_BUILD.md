# 编译、截图、装机（给 Codex）

环境：Jack 的 2019 款 Intel Mac，Xcode 26；测试机 iPhone 15 Pro Max。App 最低 iOS 18。

## 1. 拉代码

```bash
git clone https://github.com/jackxue2026-cloud/ripple-game.git   # 第一次
cd ripple-game && git fetch origin && git checkout <PR 分支名>
```

## 2. 编译 + 模拟器

```bash
xcrun simctl list devices available | grep -i iphone     # 挑一台，下面用 iPhone 16 Pro 举例
xcodebuild -project Ripple.xcodeproj -scheme Ripple \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro' -derivedDataPath build build 2>&1 | tee build.log | tail -30
xcrun simctl boot "iPhone 16 Pro" 2>/dev/null; open -a Simulator
xcrun simctl install booted build/Build/Products/Debug-iphonesimulator/Ripple.app
xcrun simctl launch booted com.jackxue2026.ripple
```

看到 `** BUILD SUCCEEDED **` 就是编译通过。失败时把 `build.log` 里第一个 `error:` 往后 20 行原样贴进 Issue。

截图 `xcrun simctl io booted screenshot 1.png`：①标题页 ②开始后点几下水面（有水波）③合成出新颜色 ④结束页。

## 3. 逻辑自测

```bash
swiftc -O Ripple/Game/*.swift tools/pond_sim/main.swift -o /tmp/pond_sim && /tmp/pond_sim
```

会打印 20 局自动乱点的时长、分数、最高级。时长大致在 90–130 秒算正常。

## 4. 装到 Jack 的 iPhone

1. Xcode 打开 `Ripple.xcodeproj` → TARGETS 选 Ripple → Signing & Capabilities → Team 选 Jack 的 Apple ID。
   - 提示 Bundle Identifier 被占用就把 `com.jackxue2026.ripple` 末尾加数字，**不要提交这个改动**。
2. iPhone 连 Mac，开发者模式已开（修表 App 装过就已经开了）。
3. 顶部选这台 iPhone，⌘R。第一次装完：设置 → 通用 → VPN 与设备管理 → 信任。
4. 免费账号 7 天后失效，重新 ⌘R 即可。

提醒 Jack：iPhone 静音键打开时没有声音，只有震动。
