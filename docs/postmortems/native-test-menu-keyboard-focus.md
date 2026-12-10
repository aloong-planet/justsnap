# 测试进程打开真实菜单后一直占着系统键盘

背景：macOS 27 上，SwiftUI 不再用 `NSPopUpButton` 承载历史页的 Provider 筛选，`HistoryInteractionTests` 的四个用例因此找不到它（v1-core::US-001/AC-05、v1-core::US-001/AC-11）。修复期间，一个探测用例在本机出了下面的事故。这个用例没有提交，也没有进入任何发布版本。

## 故障

2026-12-09 00:05，探测用例在本机运行之后，终端不再接收键盘输入，鼠标仍然可用。重启之后才恢复。

## 因果链

探测用例用 `window.sendEvent` 向 Provider 筛选发出合成的鼠标按下与抬起，监听 `NSMenu.didBeginTrackingNotification`，并在回调里调用 `cancelTracking()` 结束菜单。

这段时间的系统日志（`log show --start "2026-12-09 00:04:30" --end "2026-12-09 00:14:00"`）显示：

- 00:05:34.495 菜单开始。WindowServer 把 xctest 记为系统键盘焦点的 key thief（`StealKeyFocusReturningID`，`advicePolicy: .keyThief`）。
- 约 95 ms 后菜单结束。这是 ViewBridge 远程呈现的菜单，结束记录是 `+[NSRemoteView _menuDidEndTracking:]`。此后 xctest 再没有 `ReleaseKeyFocusWithID`。
- 00:10:52–00:12:15 的键盘事件都投给了 xctest。其间其他应用（包括终端）打开又关闭过菜单，每次关闭后 key thief 都回到 xctest。
- 00:13:20 关机时 xctest 退出，key thief 随之清零。

已证实：测试进程在菜单开始时取得了系统键盘焦点，直到进程退出才交还。

推断而未复现，因为复现会再次占住键盘：触发条件是在 `didBeginTracking` 回调里，对合成事件打开的远程菜单调用 `cancelTracking()`。测试主线程为什么一直没有结束，输出没有留下，不知道。

## 为什么此前没发现

- 项目里没有约定或门禁限制测试打开真实菜单。按调用名在全仓检索（`popUp(`、`popUpContextMenu`、`cancelTracking`、`performActionForItem`、`rightMouseDown` 等）：`swift test` 运行的用例选菜单项都经 `menu.performActionForItem`，不打开菜单；右键菜单经 `menu(for:)` 取得后只读取。合成鼠标点击的落点没有逐个核对，不能排除其中有点开菜单的。
- 已提交的代码里，只有 `Sources/JustSnapUIHarness/ProviderEditingSmoke.swift` 打开真实菜单再从代码结束它：它打开右键菜单，0.1 秒后调用 `cancelTracking()`。它在独立进程里运行，由 `Scripts/verify-native-provider-editor.py` 限时（默认 20 秒，最长 60 秒，超时结束进程），发布门禁不运行它。它在 macOS 27 上会不会同样占住键盘，没有验证；最坏情况下会占到超时为止。
- 探测用例没有提交，也没有经过审查。运行时没有加硬超时，测试进程不会被自动结束；发布门禁的 `swift test` 各阶段同样没有超时。

## 恢复办法

用鼠标打开“活动监视器”，强制退出 `xctest`。依据是上面的日志：xctest 一退出，key thief 就清零。事故当时没有这样做过。

## 新增防线与证据边界

- 历史页的 Provider 筛选改用 AppKit `NSPopUpButton`，与模型选择器的做法相同。测试照旧经 `performActionForItem` 选项，不打开菜单。
- 项目 `AGENTS.md` 的「Tests and regression checks」写明了打开菜单与硬超时两条约束。依据是上面的日志：xctest 一退出 key thief 就清零（00:13:20.720，`process death - 0x0-0xa82a82 (xctest)`），所以测试进程能被按时结束，占住键盘的时间就不会超过这个时限。这两条靠写测试和运行测试的人遵守，没有门禁。
