# 筛片 · 项目规格文档

> 版本：v0.1.0 · 最后更新：2026-11-25
> 工程目录：项目根目录
> 本文档同时覆盖**产品与交互**和**技术实现**两部分。代码与文档冲突时以代码为准，并请回头修文档。

---

## 1. 产品定位

### 1.1 一句话

一个「只看图、只按键」的本地照片快筛工具：把一批照片快速过一遍，把要删的挑出来，最后一次性确认清理。

### 1.2 要解决的问题

用访达或「照片」整理图片时，删一张要走三步：选中 → 挪到废纸篓 / 按 ⌘⌫ → 确认，而且每一步都要看界面、找按钮，视线在图片和控件之间来回跳。整理 500 张照片，这种「注意力税」比删除动作本身还累。

筛片的做法是把「决策」和「执行」拆开：浏览阶段只做决策（这张要不要），用键盘把决策记录下来，不碰文件；执行阶段一次性确认。**标记永远不改动磁盘。**

### 1.3 目标用户

摄影师、设计师这类需要大批量看图的用户，或者说白了：手放在方向键上、眼睛盯着图、不想碰鼠标的人。

### 1.4 设计原则

**决策与执行分离。** 浏览时零风险，删除集中在待删除面板里，且默认进废纸篓。

**键盘优先。** 主力操作全在方向键和空格上，鼠标只用来选文件夹和点最后的确认。

**失败可见。** 扫描进度、当前项、已标记数量常驻界面；每一批删除都写审计日志。

**不做推测性智能。** 没有相似照片识别、没有人脸识别、没有自动推荐。工具只执行用户明确做出的判断。

### 1.5 不做的事（明确的范围边界）

不做照片库管理（不导入、不建目录、不改 EXIF）；不做编辑；不做云端同步；不做跨设备；不做评分与标签体系（只有「待删除」一个二元状态）；不做 RAW 的专门解码与色彩管理（缩略图统一走系统 ImageIO，能显示出图就算可用）。

---

## 2. 用户流程

### 2.1 主流程

打开 App → 选文件夹（⌘O 或工具栏按钮）→ 自动扫描 → 大图逐张浏览（←/→）→ 对不满意的按 ↑ 标记 → 偶尔按 ⌘Z 回退一步 → 全部看过之后点工具栏「待删除」或 ⇧⌘D 打开面板 → 检查列表 → 点「全部移入废纸篓」→ 完成。

### 2.2 分支与异常

**文件夹很大。** 扫描在后台线程跑，界面不阻塞，胶片条头部显示「扫描中 N」实时增长，扫完自动显示结果（大图停在第一张）。

**切了筛选后想继续。** 胶片条头部有「全部 / 已标记」分段控件，切到「已标记」时索引会尽量停在原来的文件上。

**删错了。** 默认进废纸篓，从废纸篓拖回来即可；界面上每次标记会弹出「⌘Z 撤销」提示，撤销栈按操作顺序回退。

**外置硬盘没有废纸篓。** `trashItem` 失败时退化为在同目录下建 `.Trash` 目录再移动。

**部分文件删除失败。** 成功的从内存列表移除，失败的留在待删除列表里可重试，并弹出摘要（最多列 5 条原因）。

**重新打开 App。** 自动恢复上次打开的文件夹，并载入该目录之前保存的标记。

---

## 3. 界面规格

### 3.1 整体布局

单窗口，最小尺寸 860 × 600。从上到下三层：

```
┌──────────────────────────────────────────────┐
│ 工具栏：选择文件夹 │ 排序 │ 只看媒体 │ 子文件夹 │ 待删除 Ⓝ│
├──────────────────────────────────────────────┤
│                                              │
│              大图预览（占满剩余高度）              │
│                                              │
├──────────────────────────────────────────────┤
│ IMG_2481.JPG                      8.4 MB      │  ← 文件信息条
│ /Volumes/Photos/2026-10 京都    2026/10/18 14:32│
├──────────────────────────────────────────────┤
│ 128 个文件        [全部|已标记]      36 / 128  │  ← 胶片条头部
│ ┌──┐┌──┐┌──┐┌════┐┌──┐┌──┐ ...              │  ← 胶片条（整体 156pt）
│ └──┘└──┘└──┘└════┘└──┘└──┘                  │
├──────────────────────────────────────────────┤
│ 🗑 3 个待删除 · 42.6 MB   [已标记：xxx ⌘Z]  ←→ ↑ ↓ 空格 ⌘Z│
└──────────────────────────────────────────────┘
```

窗口使用 `.titleBar` + `.unified` 工具栏样式。没有侧边栏——文件列表在底部，这是刻意的：纵向列表会和大图抢高度，而横向缩略图和 ←/→ 的移动方向一致。

### 3.2 大图预览区

图片按 `aspectRatio(.fit)` 缩放，四周留 20pt，带柔和投影。未缓存时显示 spinner，加载失败显示占位图标（视频用 `video.slash`）。

当前项被标记时，左上角浮出红底胶囊「已标记删除」，图片正中叠一个弹簧动画的垃圾桶图标。

大图下方是文件信息条：文件名（中段截断）、父目录路径（头部截断）、右侧文件大小和修改时间。

预览区会预取当前项左右各两张全尺寸图（2560px 档），翻页时命中缓存立即出图。

### 3.3 底部胶片条

固定高度 156pt，背景 `.bar`。

**头部（约 30pt，由内容决定）**：左侧是一个带图标的计数——筛选为「全部」时显示「N 个文件」，筛选为「已标记」时显示「N 个已标记」；扫描中追加 spinner 和「扫描中 N」；右侧是「全部 / 已标记」分段控件（宽 140pt）和页码「36 / 128」。

**胶片（占剩余高度）**：横向滚动，每格 88×88 缩略图 + 9pt 文件名（中间截断）。当前格有强调色描边和淡色底，已标记格盖 30% 红色罩 + 白色垃圾桶图标 + 整体降到 75% 不透明度，视频格右下角有播放角标。悬停显示完整文件名（`.help`）。**文件名不加删除线**——88pt 宽的格子里，删除线会和小字号挤在一起变得难读，红色罩加图标已经足够表达「已标记」。

点击任意一格跳转过去。←/→ 翻页时胶片自动把当前项滚到可视区正中（0.18s easeInOut），连续按键时视野不会跳动。

空状态分两种文案：「还没有标记任何文件，按 ↑ 标记要删除的文件」和「没有可显示的文件，试试关闭「只看媒体」」。

### 3.4 状态栏

高度由内容决定（文字上下各 7pt 内边距，实际约 30pt），背景 `.bar`，与胶片条之间有一条 `Divider` 分隔（两者背景色相同，不画线会糊成一片）。

左侧：有标记时显示红色可点的「N 个待删除 · 大小」，点击打开待删除面板；无标记时显示灰色的「标记只会记录，不会动文件」。

中间：操作反馈胶囊（见 3.6）。

右侧：键位图例，`← →` 切换 / `↑` 标记 / `↓` 撤销 / `空格` 预览 / `⌘Z` 回退。

### 3.5 待删除面板

以 sheet 形式弹出，680 × 500。

顶部是红色垃圾桶图标、标题「待删除」、「N 个文件 · 总大小」，右侧「全选 / 取消全选」。

列表每行：32×32 缩略图、文件名、父目录、文件大小、标记时间。支持多选（⌘/⇧ 点击）。右键菜单提供「撤销标记（保留文件）」和「在访达中显示」。

底部左侧显示提示文案（未选中时「默认操作全部 N 个文件；选中后可只处理选中项」，已选中时「已选中 N 个 · 大小」），右侧四个按钮：关闭（Esc）、撤销标记、移入废纸篓、永久删除…（红色）。

**安全设计（重要，改动时不要破坏）：**

- 「移入废纸篓」**不挂** `.defaultAction`。面板一打开就是「未选中 = 全部」，如果支持回车，误触等于一键删光整批。
- `⌫`（挂在整个 sheet 根视图的 `onDeleteCommand` 上，不是 List 自身）只处理**明确选中**的项，未选中时不做任何事。这与默认按钮的「未选中 = 全部」语义刻意不一致，因为 ⌫ 比点按钮更容易误触。
- 「永久删除」二次确认，确认框里明确写出数量和总大小，并声明「这些文件不会进入废纸篓，无法恢复」。
- 删除只处理传入的 targets，不会波及未选中的其他标记项。

### 3.6 操作反馈

标记相关的反馈用一个带 `id` 的 `ActionHint` 结构承载，三种语气：`marked`（红底白字，附「⌘Z 撤销」）、`unmarked`（灰底）、`info`（灰底，用于删除完成）。

为什么带 `id`：连续快速标记时文字可能重复，SwiftUI 会判定无变化而不触发动画。

3 秒后自动淡出，但定时器只清理「同一条」提示（比对 id），不会把新弹出的提示抹掉。

反馈出现在状态栏正中，`opacity + move(bottom)` 过渡。

---

## 4. 键盘规格

| 键 | 行为 | 允许连发 | 备注 |
|---|---|---|---|
| ← / → | 上一张 / 下一张 | 是 | 循环，到头回到另一端 |
| ↑ | 标记当前项为待删除 | 否 | 幂等，重复标记不产生新记录 |
| ↓ | 撤销当前项的标记 | 否 | 未标记时无操作 |
| Delete / Fn+Delete | 同 ↑ | 否 | 别名 |
| 空格 | Quick Look 预览 | 否 | 开着时 ←/→ 会让预览跟着换图 |
| ⏎ | 用默认程序打开当前文件 | 否 | |
| ⌘Z | 回退一步标记操作 | 否 | 走自定义撤销栈，不用系统 UndoManager |
| ⌘O | 选择文件夹 | — | 菜单命令 |
| ⌘R | 重新扫描 | — | 菜单命令 |
| ⇧⌘D | 打开待删除面板 | — | 菜单命令 |
| Esc | 关闭面板 | — | |

**键位约束：** ↑ = 标记、↓ = 撤销是已确定的产品决策，不要改成其他方案。用户评估过「↑↓ 与上下移动直觉冲突」的问题，结论是保持现状、只强化反馈（即 3.6 的提示胶囊与红色标记视觉）。

**实现方式：** 不使用 SwiftUI 的 `.onKeyPress`，因为 List / ScrollView / 文本框会先截获方向键。改用 `NSEvent.addLocalMonitorForEvents(matching: .keyDown)` 在主线程统一路由，返回 `nil` 表示消费掉事件（不冒泡、不出 beep、不触发底层滚动）。

**放行规则：** 焦点在可编辑文本框里时全部放行；待删除面板打开时方向键交给面板；带 ⌘/⌥/⌃ 的组合除 ⌘Z 外全部交还系统。

**方向键与 ⌘O 等组合的边界：** ⌘Z 在「带修饰键」的检查之前单独处理，所以 ⌘Z 永远不会被当作普通键放行；其余 ⌘/⌥/⌃ 组合在第一道判断处直接 `return false`，不会落到下面的 keyCode 分支。

---

## 5. 数据与状态规则

### 5.1 标记（Mark）

标记存在 `AppModel.marks: [URL: Mark]`，`Mark` 只有 `markedAt` 一个字段。**不挂在 `FileItem` 上**——排序或筛选变化时 item 数组会重建，挂在上面的状态会错位。

标记是「待删除」的唯一表达，没有「保留」「喜爱」等对立状态。未标记 = 保留。

### 5.2 持久化位置

| 数据 | 位置 | 格式 |
|---|---|---|
| 各目录的标记 | `~/Library/Application Support/CullDemo/marks.json` | `{ 目录绝对路径: { 文件绝对路径: {markedAt} } }` |
| 上次打开的文件夹 | `UserDefaults` 键 `lastFolder` | 路径字符串 |
| 删除审计 | 被整理目录内的 `CullDemo-删除记录-<ISO8601>.json` | 记录数组 |

`marks.json` 按「目录路径」分桶：每个目录的标记互不干扰，打开新目录不会继承旧目录的标记。

### 5.3 切换目录时的标记处理（易错点）

`open(folder:)` 的顺序有讲究：

1. 先 `saveMarks()`——把上一个目录的标记写回它自己的桶；
2. 记录 `previousFolder`，再赋新值；
3. 只有目录真的变了（`previousFolder != url`）才清空 `marks`、撤销栈和提示。

**如果无条件清空**，切换「只看媒体 / 包含子文件夹」这种同目录重扫会把用户刚做的标记全丢掉。

**如果无条件保留**，跨目录切换时上个目录的标记会留在内存里：徽标数量显示错误，且下一次 `saveMarks()` 会把它写进新目录的桶，造成数据污染。

`loadMarks()` 在没有存档时采用「清空」而不是 `guard return`，否则会残留上一次的标记。

### 5.4 撤销栈

自定义 `undoStack: [UndoEntry]`，两种条目：`.mark(URL)` 和 `.unmark(URL)`。⌘Z 弹出最后一个并反向执行。

不用 `UndoManager` 的原因：标记操作是应用语义，不应该和文本框编辑混进同一个撤销栈。

批量删除完成后撤销栈整体清空（被删的文件已经不存在，无法再「撤销标记」）。

`markedCount` 直接返回 `marks.count` 的前提：`loadMarks()` 按 `allItems` 过滤过，`trash()` 也会移除成功项，所以 marks 里的 URL 一定还在 allItems 中。

### 5.5 筛选与排序

排序五种：名称、修改日期（新→旧 / 旧→新）、大小（大→小 / 小→大）。名称用 `localizedStandardCompare`，即 Finder 的自然排序（IMG_2 < IMG_10）。

筛选两种：全部、已标记。

两者改变时都调用 `rebuildDisplayItems(preserving:)`，尽量把 `currentItem` 停在原来的文件上。

### 5.6 文件夹扫描规则

使用 `FileManager.enumerator`，参数：跳过隐藏文件、跳过包（`.app`、`.photoslibrary` 等）内部；`recursive` 关闭时跳过子目录。

逐个文件读资源值，只保留**普通文件**（排除目录、包、隐藏文件）。

媒体类型通过 UTType 判定：`conforms(to: .image)` → image；`.movie` 或 `.video` → video；其余 → other。「只看媒体」开启时丢弃 other。

每积累 200 个文件回调一次进度，结束时再回调一次总数。

### 5.7 默认值

| 设置 | 默认 | 说明 |
|---|---|---|
| `sortMode` | `.name` | 用 Finder 自然排序，符合相机文件名的直觉 |
| `mediaOnly` | `true` | 默认只看图片和视频，避免混入文档 |
| `recursive` | `false` | 默认不递归，扫描范围可控 |
| `filter` | `.all` | |
| `autoAdvance` | `false` | 标记后不自动前进；开启后排错更快，但容易连跳 |
| `currentIndex` | `0` | |

`autoAdvance` 只在「标记」成功后前进一次，重复标记（已在标记列表中）时也会前进——因为此时用户的动作意图仍是「这张不要，继续下一张」。

---

## 6. 技术架构

### 6.1 平台与工程

| 项 | 值 |
|---|---|
| 语言 | Swift 5.9 |
| UI | SwiftUI（宿主在 AppKit 上，部分能力直接用 AppKit） |
| 最低系统 | macOS 14.0 |
| 工程形态 | SwiftPM executable target，`Package.swift` 定义 |
| Bundle ID | `com.local.culldemo` |
| 显示名 | 筛片（`CFBundleDisplayName`） |
| 版本 | 0.1.0 (build 1) |
| 沙盒 | **未启用**（无 entitlements 文件，`make-app.sh` 只做自签名） |
| 代码签名 | `codesign --sign -`（ad-hoc 自签名） |

### 6.2 目录结构

```
CullDemo/
├── Package.swift
├── make-app.sh                 # 编译 + 组装 .app + ad-hoc 签名
├── layout-preview.html         # 界面效果图（纯 HTML mockup，非运行时资源）
├── Resources/Info.plist
├── Sources/CullDemo/
│   ├── CullDemoApp.swift       # @main，Scene、菜单命令
│   ├── DebugSnapshot.swift     # 开发期截图自检（环境变量驱动）
│   ├── Model/
│   │   ├── AppModel.swift      # 唯一状态源
│   │   └── FileItem.swift      # 文件模型 + 排序
│   ├── Service/
│   │   ├── FileScanner.swift   # 目录枚举
│   │   ├── ThumbnailStore.swift# 缩略图缓存与解码
│   │   ├── TrashService.swift  # 删除与审计日志
│   │   └── QuickLookService.swift
│   └── View/
│       ├── ContentView.swift   # 主布局、工具栏、状态栏
│       ├── PreviewPane.swift   # 大图
│       ├── Filmstrip.swift     # 底部胶片条
│       ├── TrashSheet.swift    # 待删除面板
│       └── KeyRouter.swift     # 键盘路由
└── Tests/CullDemoTests/
    └── SortingTests.swift
```

### 6.3 状态管理

`AppModel` 是 `@MainActor` 的 `ObservableObject`，以 `@StateObject` 在 `CullDemoApp` 中创建，用 `@EnvironmentObject` 下发到所有视图。**没有任何视图持有自己的业务状态**，视图层只持有纯 UI 临时状态（加载中的图片、选中集合）。

主要 `@Published` 分组：文件夹与扫描（`folder`、`allItems`、`displayItems`、`isScanning`、`scannedCount`）；浏览状态（`sortMode`、`mediaOnly`、`recursive`、`filter`、`autoAdvance`、`currentIndex`）；标记（`marks`）；弹层与提示（`isTrashSheetPresented`、`alertMessage`、`isProcessing`、`hint`）。

多个属性用 `didSet` 做反应式更新：`sortMode` / `filter` 变化触发 `rebuildDisplayItems`；`mediaOnly` / `recursive` 变化触发重扫。

**重扫通过 `Task { @MainActor }` 延后一个 runloop 执行**，因为 `didSet` 可能正发生在 SwiftUI 的视图更新过程中，同步修改一堆 `@Published` 会触发「Publishing changes from within view updates」运行时警告。

### 6.4 并发模型

扫描在 `Task.detached(priority: .userInitiated)` 里跑，结果回主 actor 赋值。每次打开/重扫都会 `cancel` 上一个任务，避免两次扫描互相覆盖结果。

进度回调做成 `@Sendable` 闭包，内部 `Task { @MainActor }` 跳回主线程，并用 `folder == url && isScanning` 过滤掉过期回调。

删除同样在 detached 任务中执行，完成后回主线程更新列表。

`ThumbnailStore` 是 `final class ... : @unchecked Sendable` 单例，内部是并发 `DispatchQueue` + `DispatchSemaphore(value: 4)` 限流，最多 4 个并发解码。

### 6.5 缩略图缓存

`NSCache<NSString, NSImage>`，`countLimit = 600`，`totalCostLimit = 300 MB`，cost 按像素字节数算。

**缓存键带尺寸档位**（128 / 320 / 1024 / 2560 四档，向上取档），否则胶片条的小缩略图会和 2K 大图互相顶掉。

图片来源：图片走 `CGImageSourceCreateThumbnailAtIndex`（`kCGImageSourceThumbnailMaxPixelSize` 限制尺寸，`WithTransform` 处理 EXIF 方向）；视频走 `AVAssetImageGenerator` 抓第 0.5 秒、`appliesPreferredTrackTransform`。

各视图用的档位：胶片条 320、待删除面板 128、大图 2560。

### 6.6 删除与审计

`TrashService` 两个入口：`moveToTrash`（默认）和 `deletePermanently`（仅确认框后调用）。

返回 `Outcome { trashed: [原URL: 新URL], failed: [原URL: 错误描述] }`。

外置卷无废纸篓时：在文件所在目录建 `.Trash` 子目录，移动进去；重名时追加序号 `名称 1.ext`。

每批删除后在**被整理的目录**写入 `CullDemo-删除记录-<时间戳>.json`，字段：`originalPath`、`resultPath`、`name`、`size`、`deletedAt`（ISO8601）、`permanent`。

### 6.7 键盘路由

`KeyMonitor.install(model:)` 装一个全局本地键盘监听，`NSEvent` 先压成可跨隔离传递的纯值类型 `KeyPress`（keyCode / isRepeat / flags / characters），再交给 `KeyHandling.handle`。

「改状态的键必须过滤 `isARepeat`」是核心规则：按住 ↑ 不放不应该连续标记一大片。「切换键（←/→）允许连发」是例外，因为快速翻页是主要操作。

**键位重复声明的情况：** 「浏览」菜单里的「上一个/下一个/标记删除/撤销标记」也挂了 `.keyboardShortcut(.leftArrow/.rightArrow/.upArrow/.downArrow, modifiers: [])`，⌘Z 同时存在于 `.undoRedo` 菜单项和键盘监听里。因为本地监听在 `NSApplication.sendEvent` 之前截获事件并返回 `nil`，实际生效的始终是监听器那条，菜单项基本不会被触发。保留菜单项是为了让快捷键在菜单栏上可见；改这里时注意不要让两条路径各执行一次动作。

---

## 7. 构建与运行

```bash
cd CullDemo
./make-app.sh            # 默认 release
./make-app.sh debug      # 或指定配置
open CullDemo.app
```

脚本的动作：`swift build -c <config>` → 取 `--show-bin-path` → 重建 `CullDemo.app/Contents/{MacOS,Resources}` → 拷二进制和 Info.plist → `codesign --force --deep --sign -`（失败只警告不中断）。

**注意：`CullDemo.app` 是脚本产物，改了 Swift 代码必须重新跑脚本才能生效。**

测试：`swift test`（当前只有排序相关的 3 个用例）。

### 7.1 开发期自检开关

`DebugSnapshot` 通过环境变量驱动，正常使用不触发：

| 变量 | 作用 |
|---|---|
| `CULL_FOLDER` | 启动时直接打开该目录，跳过选择面板 |
| `CULL_SNAPSHOT` | 延时后把窗口截图存成该路径的 PNG，然后退出 |
| `CULL_SNAPSHOT_DELAY` | 截图前等待秒数，默认 2.5 |
| `CULL_SNAPSHOT_MARK` | 截图前先标记前 N 个文件 |
| `CULL_SNAPSHOT_SHEET` | 设为 1 时额外截一张待删除面板 |

---

## 8. 已知限制与技术债

### 8.1 功能缺口

**没有 App 图标。** `Info.plist` 里没有 `CFBundleIconFile`，`Resources` 目录只有 plist。Dock 和访达里显示的是默认空白图标。

**`lastFolder` 在沙盒下会失效。** 目前存的是裸路径字符串，未启用沙盒时可用；一旦要上架或开启沙盒，必须改用 security-scoped bookmark，否则重启后无法访问之前授权过的目录。

**审计日志写在照片目录里。** 好处是跟着照片走、清理时能追溯；坏处是往用户的照片文件夹里增加了文件，且被扫描目录包含时会被「全部」筛选看到。可以考虑改存到 Application Support，或在文件名前加点隐藏。

**永久删除的审计记录无法验证。** `deletePermanently` 返回的 `resultPath` 就是 `originalPath` 本身，日志里两者相同，事后无法区分「移入废纸篓」和「真删了」。

### 8.2 未使用的代码

`QuickLookService.close()` 和 `KeyMonitor.remove()` 目前无人调用（监听器随进程存活，没有卸载路径）。

`AppModel.markedSizeText` 只被状态栏用来显示「N 个待删除 · 大小」，而 `TrashSheet` 内部又各自算了一份 `totalSizeText` 和 `selectedSizeText`——三处都是同一个 `ByteCountFormatter` 汇总公式，重复了。

### 8.3 过时 API

`DebugSnapshot` 用了 `CGWindowListCreateImage`，在 macOS 14 起已废弃（新 API 是 `ScreenCaptureKit`）。因为只服务于开发期截图，暂时可以不动。

### 8.4 测试覆盖

只有 `SortingTests` 覆盖五种排序，其中两个用例专门锁住「自然排序而非字典序」。

完全未覆盖且风险较高的部分：跨目录标记隔离（5.3 那个易错点）、`marks.json` 的读写与损坏恢复、待删除面板的 targets 计算（「未选中 = 全部」这个语义）、撤销栈的多步回退、外置卷的 `.Trash` 降级路径。

### 8.5 其他需要注意的实现细节

**不要给 TrashSheet 的主按钮加 `.defaultAction`。** 这是数据安全问题，见 3.5。

**不要在 `ForEach` 里用 `enumerated()` 给胶片条编号。** 索引一旦被筛选改变，行的 identity 就跳，整条缩略图会重新加载。用 URL 当作 `id`。

**`.secondary` / `.quaternary` 是 ShapeStyle 不是 Color**，写成 `-> Color` 的返回类型会编译失败。需要具体颜色时用 `Color(nsColor: .secondaryLabelColor)` 或 `Color.secondary.opacity(...)`。

**不要在视图更新期间同步修改 `@Published`。** 见 6.3 的 runloop 延后。

---

## 9. 后续路线（建议，未承诺）

按「用户价值 / 成本」排序的候选：

1. 补 App 图标（成本极低，观感提升明显）。
2. 为 `lastFolder` 加 security-scoped bookmark，为将来开沙盒铺路。
3. 补 5.3 和 TrashSheet targets 的单元测试——这两处是已经出过 bug 的地方。
4. 审计日志移出照片目录，或提供开关。
5. 批量标记（⇧←/⇧→ 选区后统一标记）——但这会和「↑↓ 不改」的约定一起重新审视，不要单方面加。