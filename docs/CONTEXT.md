# JustSnap

JustSnap 是通过屏幕截图、粘贴的剪贴板图片或剪贴板文字向视觉模型发起文字提取或翻译请求的 macOS 桌面工具。

## Contents（目录）

- 产品名：产品名（Product Name）
- 截图与结果展示：截图（Capture）、标注（Annotation）、粘贴图片（Pasted Image）、粘贴文字（Pasted Text）、吸附区域（Snap Region）、结果框（Result Box）
- 操作与重跑：文字提取（Text Extraction）、截图翻译（Screenshot Translation）、当前结果重跑（Current Result Rerun）、历史操作重跑（Historical Operation Rerun）
- 模型与 Provider：视觉模型（Vision Model）、Provider、当前模型（Selected Model）、视觉兼容状态（Vision Compatibility）、Provider 事件流（Provider Event Stream）、双语对应片段（Translation Segment）、提示词版本（Prompt Version）
- 界面语言：界面语言偏好（UI Language Preference）、生效界面语言（Effective UI Language）
- 终态与存储：意外中断（Interrupted）、归一化错误（Normalized Error）、受管理截图（Managed Capture File）
- 应用入口：菜单栏面板（Menu Bar Panel）、状态项右键菜单（Status Item Context Menu）、管理中心（Management Center）

## Language（术语）

**产品名（Product Name）**：
本产品在简体中文界面里叫“随译”，在英文界面和系统显示名里叫 JustSnap；两个名字指同一个产品，不是两个产品。
_Avoid_：VLMSnapper（旧名）

**截图（Capture）**：
用户从屏幕上选取的矩形像素图像，是文字提取和截图翻译的输入。从系统剪贴板取得的图片是粘贴图片，不是截图。
_Avoid_：扫描、拍照

**标注（Annotation）**：
截图界面中画在选区上、只存在于本次截图会话的图形、线条、笔迹、马赛克、模糊、文字或序号。它不属于截图（Capture）：文字提取、截图翻译与受管理截图用的都是不含标注的截图（ADR-0022）。
_Avoid_：标记、涂鸦、编辑

**粘贴图片（Pasted Image）**：
用户通过粘贴入口从系统剪贴板取得、由应用转成原始 PNG 的位图，是文字提取和截图翻译的另一种输入；它不经过屏幕冻结与选区。
_Avoid_：导入图片（指从文件选择导入，仍不支持）、剪贴板截图

**粘贴文字（Pasted Text）**：
用户通过粘贴入口从系统剪贴板取得的纯文本，是截图翻译的第三种输入；不做文字提取。在 Finder 中复制文件时剪贴板附带的文件名不是粘贴文字。
_Avoid_：导入文本、剪贴板文件

**吸附区域（Snap Region）**：
选区遮罩上尚未拖动时，按鼠标所在位置自动识别出的候选矩形：最上层可见窗口的整个窗口、菜单栏中的单个状态图标或菜单栏其余部分、Dock 所在的整条区域；鼠标下没有窗口时为整块显示器。单击后它才成为选区。
_Avoid_：自动选区、智能选区、窗口检测框、高亮框

**文字提取（Text Extraction）**：
视觉模型读取截图或粘贴图片并返回其中原始文字的操作；粘贴文字不做文字提取。
_Avoid_：Vision OCR、OCR 识别

**截图翻译（Screenshot Translation）**：
视觉模型在一次请求中读取截图、粘贴图片或粘贴文字，同时返回原始文字和目标语言译文的操作；输入是粘贴图片或粘贴文字时仍叫截图翻译。
_Avoid_：OCR 后翻译、两阶段翻译

**视觉模型（Vision Model）**：
能够接收截图或粘贴图片并返回文字结果的在线多模态模型，是第一版两种操作共同使用的模型类型。
_Avoid_：OCR 模型、语言模型

**Provider**：
承载同一服务方鉴权、模型发现和视觉模型请求能力的配置边界。
_Avoid_：翻译引擎、OCR 服务

**当前模型（Selected Model）**：
每个 Provider 从其模型列表中选定的、能够接收截图或粘贴图片的模型；文字提取和截图翻译共同使用它。
_Avoid_：OCR 模型、独立语言模型

**视觉兼容状态（Vision Compatibility）**：
某个 Provider 模型对图片输入的运行时能力判断，取值为未知、已验证或不兼容；模型列表成员身份本身不等于视觉能力证明。
_Avoid_：模型可见性、Provider 可用状态

**Provider 事件流（Provider Event Stream）**：
Provider 向应用提供的统一增量结果；翻译按双语对应片段逐步呈现原文与译文，完整结果之后才确认完成。
_Avoid_：原始 SSE、原始 JSON、Provider 响应直通

**双语对应片段（Translation Segment）**：
同一次翻译结果中具有稳定身份的一组原文与译文，归属于同一逻辑段落、标题或列表项；片段不是固定的屏幕行，也不依赖文字相同来判断对应关系。
_Avoid_：逐行翻译、按标点猜配

**界面语言偏好（UI Language Preference）**：
用户持久化选择的界面语言策略，取值为跟随系统、简体中文或英语；“跟随系统”是一项持续策略，不是某次解析结果。
_Avoid_：当前语言、系统区域

**生效界面语言（Effective UI Language）**：
应用当前实际使用的具体界面语言，只能是简体中文或英语，由界面语言偏好与 macOS 语言偏好列表推导，不单独持久化。
_Avoid_：语言偏好、区域格式

**提示词版本（Prompt Version）**：
标识内置英文提示词契约的内部实现标记；不要求写入历史数据库，也不是用户配置项。
_Avoid_：用户提示词、自定义模板

**意外中断（Interrupted）**：
已经开始持久化或请求、但因应用崩溃、强制退出、断电等原因未走完正常关闭流程的操作最终状态；它保留原图（粘贴文字记录则保留粘贴文字）和请求元数据，但不保留残缺流式结果，也不会在启动时自动重调模型。
_Avoid_：已取消、自动恢复、失败重试

**归一化错误（Normalized Error）**：
应用把不同 Provider 和本地故障映射成的稳定错误类别，面向用户提供本地化原因与处理建议，并可附带经过脱敏的 HTTP 状态、Provider 错误码和 Request ID。
_Avoid_：原始响应直通、通用请求失败

**受管理截图（Managed Capture File）**：
由当前 JustSnap 安装从截图或粘贴图片写出，并在内部历史中同时保存真实路径与 SHA-256 的原始 PNG；只有受管理截图才允许由历史删除或自动清理移除。
_Avoid_：截图目录中的所有 PNG、导入图片、遗留图片

**结果框（Result Box）**：
流式显示一次操作结果的只读文本面板；提取框显示文字提取的原文，翻译框只显示截图翻译的译文。截图得到的结果框属于截图界面、随退出截图关闭，粘贴得到的结果框是不依附任何截图界面的浮动面板。
_Avoid_：结果窗口、结果工作区、浮窗

**当前结果重跑（Current Result Rerun）**：
在结果框中对同一截图、粘贴图片或粘贴文字与同一操作点击重试；新结果成功保存后替换当前历史记录，失败或取消则保留此前结果。
_Avoid_：新建历史记录、自动重试

**历史操作重跑（Historical Operation Rerun）**：
从历史详情对既有操作发起新的执行尝试；它保持原历史身份，完整新结果成功保存后替换原记录，失败或取消则保留原记录。
_Avoid_：新建历史副本、按截图去重

**菜单栏面板（Menu Bar Panel）**：
左键点击 macOS 菜单栏图标展开的日常第一入口，承载快速截图、粘贴、目标语言、最近记录、新版本提示以及进入 Provider 配置和通用设置的入口。
_Avoid_：主窗口、菜单栏菜单列表

**状态项右键菜单（Status Item Context Menu）**：
右键点击 macOS 菜单栏图标弹出的原生临时菜单；v1 只承载“退出随译”，不与菜单栏面板混用入口。
_Avoid_：菜单栏面板、设置菜单、主菜单

**管理中心（Management Center）**：
历史记录与设置中心共用的窗口外壳；从菜单栏面板进入不同功能时，只改变该窗口定位的页面。
_Avoid_：历史窗口、设置窗口
