## Agent skills

### Issue tracker

Tickets are local files in this repository. See `docs/agents/issue-tracker.md`.

### Documentation layout

This repository uses a single-context documentation layout. See `docs/agents/docs-layout.md`.

### Project capabilities

@capabilities.toml

## PR 与合并

- 改动 `AGENTS.md` 或 `CLAUDE.md` 的 PR，合并前先给用户看。

## 本地化

本节的决策与理由见 ADR-0003。

- UI 语言集为简体中文（源语言）和英语；产品 UI 不承诺 RTL 镜像。运行时值、日志字段和持久化枚举使用语言无关的英文标识。
- 语言偏好使用稳定值 `system`、`zh-Hans` 和 `en`；首帧前解析实际语言，不持久化“跟随系统”的解析结果。
- 日期、数字、度量和货币格式独立跟随用户区域设置。结果内容仍须正确渲染双向文本。

## 工作语言

- 源代码、代码注释、测试名称、内置模型提示词和 commit message 统一使用英文。
- 产品 UI 文案必须来自本地化字典，不以仓库工作语言代替产品语言。
- 项目设计、需求和 ADR 文档可使用中文。

## 测试与回归验证

- 发布前必须运行 `bash Scripts/test-local-regression.sh --desktop`。
- 本地只跑本次改动涉及的测试用例；全量在发布前的 `--desktop` 回归里跑；不依赖 GitHub CI 的结果。
- 发布门禁必须在这台 Mac 上跑，不依赖 GitHub 的 runner；`capabilities.toml` 写的仍是 GitHub workflow 时，先改成本地命令再发版。
- `@MainActor` 测试里，按钮按下后的否定读取必须排在按钮动作的任务执行之后（docs/postmortems/result-box-test-reads.md）。
- `@MainActor` 测试挂起后读键盘窗口时，会取得键盘窗口的测试必须与它在同一个串行 suite 下，或两边的 suite 都带 `.keyboardExclusive`（定义在 `Capture/Tests/JustSnapCaptureTestSupport`）；两者不在同一个测试 target 时只能用 `.keyboardExclusive`（docs/postmortems/result-box-test-reads.md，ADR-0021）。
- 原生窗口测试的几何前提不得依赖本机屏幕尺寸，CI 的显示器是 1024×768（docs/postmortems/result-box-test-reads.md）。
- 运行原生窗口测试时不要操作这台电脑或锁屏（docs/postmortems/result-box-test-reads.md）。
- `swift test` 运行的测试不得打开真实菜单，弹出按钮的菜单也算；要打开真实菜单的，只能放进限时退出的独立进程（docs/postmortems/native-test-menu-keyboard-focus.md）。
- 本机运行会打开窗口、或判定不出会不会打开窗口的测试命令，必须带硬超时，到时结束测试进程（docs/postmortems/native-test-menu-keyboard-focus.md）。

## 本地安装偏好

- 用户已授权：本项目每次代码改动完成、相关验证及安装包构建/签名校验通过后，自动更新并启动 `/Applications/JustSnap.app`，无需再次等待安装指令。
- 直接覆盖安装，不创建旧 App 备份；保留用户历史、设置、截图、Keychain 凭据及系统权限，不清理已有备份。
- 构建或安装校验失败时停止安装并说明；正常退出遇到未保存内容确认时，不强杀进程或自动丢弃内容。
- 本地安装不代表提交、推送、合并或发布授权，也不替代实机交互验收。
