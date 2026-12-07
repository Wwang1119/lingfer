# V2.6 · 原版 PDF 阅读与选区修复计划

> 本文档是**交接文档**。执行者请只读本文件 + 源码，不要参考 `docs/v2_5_detailed_plan.md` 中与本文冲突的部分（本文优先）。
> 所有行号基于当前工作区（`v2` 分支，未提交的 G0–G3 改动）。
> **只改不带 ` 2` 后缀的文件**。工作区里 `xxx 2.dart` / `xxx 2.md` 是 iCloud 同步产生的重复副本，一律不要动。

---

## 0. 背景

真机验收（Galaxy Z Fold5）暴露了一批原版 PDF 阅读的基础缺陷：选区不完整、手柄点不中、框选乱抢手势、分词错误污染生词本、模式与导读样式概念混乱。

这些问题不是"打磨"，是**基础功能不成立**。在修完 P0 之前，不要再往上叠新功能。

已与产品负责人对齐的四条产品决策：

1. **长按只出胶囊，不自动弹抽屉**。点「译文 / AI 导读」才打开 `PassageComprehensionSheet`。（用户已确认）
2. 原版 PDF 视图下模式只保留「阅读 / 对照」，「学习」只在重排模式出现。（推荐，可选）
3. 删掉「学术 / 文学」分段器，收敛为抽屉角落一个文字链。（推荐，可选）
4. 框选不做自由浮动玻璃框，改为**按行吸附的选区**，并按情境出现在胶囊第一排。（推荐，可选）

如果你（执行者）对 2/3/4 有异议，先做 1 和 P0，其余照本文实现。

---

## 1. 已定位的根因（全部经代码核实）

| # | 现象 | 根因 | 位置 |
| :-- | :-- | :-- | :-- |
| R1 | 双指放大常常被识别成上下滑动 | 外层列表的单指垂直拖动识别器在手势竞技场里先赢，`InteractiveViewer` 需要第二根手指才入局 | `lib/features/reader/ui/pdf_native_reader_view.dart:79-80, 211-213` |
| R2 | 一个页放大后整条列表再也滚不动 | `_zoomedPages.isNotEmpty` 永久锁死外层滚动，无任何提示 | 同上 `:79-80` |
| R3 | 起始手柄点不中 | 画笔把起始圆点画在**词顶上方 5.5px**，命中判定查的是**词底下方 8px**，两者相差 ≈ 字高 + 13.5px，超过 24px 半径 | 画：`pdf_pure_marks_painter.dart:212-215`；判：`pdf_page_overlay_painter.dart:149-157` |
| R4 | 拖手柄时页面跟着滚 | 手柄拖动走裸 `Listener`，父组件 `_lockOuterScroll` 只在「≥2 指」或「已放大」时才锁，单指永远不锁 | `pdf_native_reader_view.dart:79-80` |
| R5 | 手柄往下拖到某处卡死 | `nearestWordInColumn` 只在 `lockedColumn` 内找最近的词且**没有距离上限**，到栏底最近词恒为最后一个 | `lib/features/reader/domain/pdf_crop_ocr_helper.dart:50-72` |
| R6 | 空白处 / 表格处长按直接冒出框选 | 长按未命中任何词时**自动造一个 44%×16% 的框并立刻跑 OCR** | `pdf_page_overlay_painter.dart:231-233, 248-257` |
| R7 | 框选后任何手指一碰框就跟着动，页面无法滚动 | `_onPointerDown` 第一件事就是"若已有框则重设锚点当作拖框"，且排在长按计时器和手柄判定之前 | 同上 `:161-168` |
| R8 | 段落从中间截断，跨栏/跨页接不上 | `extractParagraphForWord` 只在同一 `columnIndex` 内按行上下扩 | `lib/features/importer/domain/pdf_page_layout.dart:211-310` |
| R9 | 「接下一页」按钮几乎从不出现 | 触发条件是"选区到达**全页最后一个词**"。**实测**：页面底部只要有页码，最后一个词就是页码 `12`，正文选区永远到不了；跨栏时选区又停在栏底 | `pdf_page_overlay_painter.dart:280-284` |
| R10 | 行末句号判断依赖字符下标（健壮性问题，**降级**） | **实测更正**：Android 端 `pageText` 由 Dart 按同一词序重建，`charStart` 失配 0/35，句号判断在 Android 上是可用的。真正受影响的是 iOS（见 R12）。仍建议把 `endsSentence` 写进 `PdfWordBox`，摆脱对下标的依赖 | `pdf_page_layout.dart:276-284` |
| R11 | 几个单词粘成一个大词 | 合并条件是间距 ≤ **0.42 × 字高**，比正常词间空格大一倍，等于全都合并 | `android/.../PdfPageLayoutExtractor.kt:166-169` |
| R12 | **iOS 送去翻译的文本混进了另一栏**（升级为高） | iOS 传回 PDFKit 原始 `pageText`。当 PDFKit 按"跨栏逐行"出字时，**实测**：右栏 10/15 个词 `charStart=-1`；左栏选段高亮看着正确，但 `extractTextForRange` 按下标截取的文本是 `alpha…eps phi…one zeta…kappa. two…six. lambda…`——左右两栏交错。用户看到的高亮和送去翻译的文字不是同一段 | `ios/Runner/VisionOcrPlugin.swift:389-458`；`pdf_xy_cut.dart:171-200`；`pdf_page_layout.dart:312-330` |
| R17 | **居中的短页眉/短标题让整页分栏失效**（新，高） | `isSpanning` 只认"宽度 ≥ 0.54"或"同时跨过 0.42 和 0.58"。一行居中的短页眉（如 0.36–0.56）两条都不满足，被当成正文并入栏带，正好压在栏间空隙上，竖直扫描找不到空白谷，**整页退化为单栏**，左右栏同一高度的行交错成一行。**实测**：加一行居中页眉后 `columns={0}`，选左栏段落会混进右栏句子 | `pdf_xy_cut.dart:46-49, 275-320` |
| R18 | **"接下一页"接上的是下一页的页眉**（新，高） | `fetchFirstParagraphTextOfPage` 取的是 `extractParagraphForWord(0)`，而第 0 个词按阅读顺序就是页眉。**实测**：返回 `"Journal of Things Vol"` | `pdf_page_gloss_controller.dart:85-95` |
| R13 | 放大后胶囊跟着放大 / 被裁 | 胶囊是 `InteractiveViewer` 子树里的 `Stack` 子节点 | `pdf_page_overlay_painter.dart:316-398` |
| R14 | 原版 PDF 下「学习」与「阅读」看不出区别 | `showWordMarks` 对二者都为真；Law 1 禁止位图页画行内中文，二者差异只剩长按行为和查词卡首行 | `lib/features/reader/domain/reading_mode.dart` |
| R15 | 「学术 / 文学」分段器含义不明 | 它只切导读 prompt 模板，界面上没有任何说明；而 `defaultForBook` 已能按 `sourceType` 自动判断 | `lib/features/reader/ui/passage_comprehension_sheet.dart:220-226`；`book_context_envelope.dart:18-29` |
| R16 | 粘错的词进了生词本无法修正 | 入库路径 `saveWordToVocab` **没有任何词典校验**（只判空、判重），粘连词直接入库；入库后只有 `deleteVocabEntry`，没有改名 / 拆分路径 | `lib/features/vocab/data/vocab_service.dart:29-102, 215`；`lib/core/db/vocab_dao.dart:249` |

> 上表中标注"实测"的条目，是用临时单元测试把模拟的双栏页面（含/不含页眉、页码，Android/iOS 两种文本形态）直接喂给 `PdfXyCutAnalyzer.analyze` 得出的结论，不是推断。P0-5 要求把这些场景固化为正式测试（见 5e）。

---

## 2. P0 — 必修（不修完不要往下走）

### P0-1 · 重建手势架构（R1 / R2 / R4）

**目标**：双指捏合 5/5 成功；单指可靠滚动；拖手柄时页面绝不滚动；放大后仍能翻页。

**为什么不能只加 `physics` 判断**：外层 `ScrollablePositionedList` 的拖动识别器在第一个 `PointerMoveEvent` 就可能赢下竞技场，此时第二根手指还没落下。之后改 `physics` 不会撤销已经在进行的拖动，只能重建 `Scrollable`，手势已经丢了。所以在旧架构上打补丁修不好，必须**让外层列表彻底退出手势竞技场**。

**改法**：

1. `pdf_native_reader_view.dart` 把 `ScrollablePositionedList` 换成：

```dart
ListView.builder(
  controller: _scrollCtrl,                      // ScrollController
  physics: const NeverScrollableScrollPhysics(), // 永不参与竞技场
  cacheExtent: 1200,
  itemCount: totalPages,
  itemBuilder: ...,
)
```

2. 页面自身的手势全部交给 `InteractiveViewer` 的识别器，未放大时把单指位移转发给外层：

```dart
InteractiveViewer(
  transformationController: _zoomCtrl,
  minScale: 1.0, maxScale: 3.5,
  panEnabled: _isZoomed,          // 未放大时单指不平移
  scaleEnabled: true,             // 恒开，两指立刻缩放
  onInteractionUpdate: (d) {
    if (_isZoomed || _activeDrag != _DragTarget.none) return;
    widget.onSingleFingerPan(d.focalPointDelta.dy);   // 转发给父组件
  },
  onInteractionEnd: (d) => widget.onSingleFingerFling(d.velocity.pixelsPerSecond.dy),
  ...
)
```

3. 父组件维护 `_scrollCtrl`，`onSingleFingerPan(dy)` 执行 `_scrollCtrl.jumpTo(clamp(_scrollCtrl.offset - dy))`；`onSingleFingerFling` 用 `FrictionSimulation` 算出目标位移后 `animateTo`，时长上限 400ms。

4. **删除 `_lockOuterScroll` / `_downPointers` / `_zoomedPages` / `NeverScrollableScrollPhysics` 条件切换**这一整套机制。它已经不需要了：外层根本不参与竞技场。

5. 进度与当前页改为按累积高度计算。因为每页高度可以精确预知（`maxWidth ≤ 760` 下的 `width / aspectRatio` + `LingferTokens.space16`），在 `pageSizes` 就绪时预计算 `List<double> _pageOffsets`，滚动回调里二分查找当前页。`_positionsListener` 一并删除。

6. 放大后翻页：`_isZoomed` 时 `panEnabled` 为真，单指平移页面，滚到页面边缘时把残余位移转发给外层（判断 `_zoomCtrl.value` 的平移量是否已到边界）。

**不做**：不要试图用 `RawGestureDetector` + 自定义 `ScaleGestureRecognizer` 去"抢赢"竞技场。这条路在 `InteractiveViewer` 内部已经是同一套识别器，重复注册会互相取消。

**验收**：连续 10 次双指捏合，10 次都放大（此前约 3 次成功 1 次）；单指上下滑连续翻 5 页无卡顿；放大到 3x 后单指能平移到页底，继续上滑能翻到下一页。

---

### P0-2 · 手柄几何单一来源（R3 / R5）

**改法**：

1. 新建 `lib/features/reader/domain/pdf_handle_geometry.dart`：

```dart
abstract final class PdfHandleGeometry {
  static const double knobRadius = 7.0;      // 视觉半径
  static const double hitRadius = 36.0;      // 命中半径（≥ 44dp 触摸靶）
  static const double stemGap = 5.5;

  static Offset startKnob(Rect wordRectPx) =>
      Offset(wordRectPx.left, wordRectPx.top - stemGap);
  static Offset endKnob(Rect wordRectPx) =>
      Offset(wordRectPx.right, wordRectPx.bottom + stemGap);
}
```

2. `pdf_pure_marks_painter.dart:202-216` 的 `_paintTeardropHandle` 改为调用上述函数取圆心，`knobRadius` 取 `PdfHandleGeometry.knobRadius`。
3. `pdf_page_overlay_painter.dart:147-158` 的命中判定改为同一个函数取点，半径用 `PdfHandleGeometry.hitRadius`。
4. 命中判定顺序调整：**先判手柄，再判是不是两指，最后才起长按计时器**。
5. 手柄拖动期间把 `_activeDrag` 上报给父组件（通过 `onSelectionDragChanged(bool)`），父组件据此暂停单指位移转发（见 P0-1 第 2 步里已经加了 `_activeDrag != none` 的短路，两处都要有）。

**`nearestWordInColumn` 改造**（`pdf_crop_ocr_helper.dart:50-72`）：

- 加距离上限：`if (score > 0.12) return null;`（归一化坐标，约等于半栏宽以内）。
- 不再硬性过滤 `columnIndex`。改为：优先在同栏内找；同栏内没有合格候选时，退化为全页最近的词。
- 手柄拖动时**允许越过栏底**：若指针 Y 已低于本栏最后一个词的 `y + h`，直接返回本栏最后一个词的索引，而不是返回 null（当前返回 null 导致"卡住不动"）。

**验收**：起始手柄与结束手柄都能一次点中；手柄可一路拖到页面底端并停住，不会卡在中途；拖手柄全程页面纹丝不动。

---

### P0-3 · 选区状态机重写（R6 / R7 / R9）

现在 `_DragTarget` 把"拖手柄"和"拖框"混在一个枚举里，而 `_marqueeNorm != null` 又成了任何按下都变成拖框的开关。重写为显式状态机：

```dart
enum _SelectMode { idle, wordRange, marqueeArmed, marqueeDragging }
```

规则：

1. **`idle`**：长按 350ms → 命中词则进入 `wordRange`（选整段 + 高亮 + 手柄 + 胶囊）；**未命中词则什么都不做**（不造框、不 OCR、可以给一次轻微触感反馈）。← R6 修复
2. **`wordRange`**：按下先判手柄；不在手柄上则不改变选区（点空白处或 `onTapUp` 才清除）。**绝不因为存在框就把按下变成拖框**。← R7 修复
3. **`marqueeArmed`**：只能从胶囊的「⬚ 框选」进入。进入后页面冻结（不转发单指位移、不缩放），下一步单指拖动才真正画框，画完进入 `marqueeDragging` 松手即 `_evaluateMarqueeBox`。
4. **`marqueeDragging`**：松手后**退回 `marqueeArmed` 而不是 `idle`**，这样用户可以接着调整四角；只有点"完成"或点空白才回 `idle`。
5. 框的四个角各有一个命中半径 28px 的可拖动把手，拖动时只改对应边。

**`canStitchNext` 修正**（R9）：

```dart
final endBox = layout?.words[_rangeEnd!];
// "最后一个词"必须排除页眉/页脚/页码（见 P0-5e 的 isPageFurniture），否则有页码的页永远判不到页底
final lastBodyIdx = layout.words.lastIndexWhere((w) => !w.isPageFurniture);
final isLastOfColumn = endBox != null &&
    _rangeEnd == layout.words.lastIndexWhere(
        (w) => w.columnIndex == endBox.columnIndex && !w.isPageFurniture);
final canStitchNext = layout != null && (isLastOfColumn || _rangeEnd! >= lastBodyIdx)
    && widget.pageIndex + 1 < widget.totalPages && _stitchedTail == null;
```

即：**栏底或正文末尾都算接到头**，两种都要给按钮；页码、页脚不算正文。

**另外**：把 `longPressOpensDirectDrawer` 参数从 `PdfInteractivePageSurface`、`PdfNativeReaderView`、`reader_screen.dart:281` 全部删掉。长按一律不再直开抽屉。

**验收**：在实验表格区域长按 10 次，10 次都不出现框选；已有框时点空白区能退出而不是把框拖走；选区停在栏底时能看到「接下一页」按钮。

---

### P0-4 · 分词修复（R11 + R16）

**Kotlin 侧（主修）**：`PdfPageLayoutExtractor.kt`

1. 在收集字形时记下 PDFBox 给出的空格宽度：

```kotlin
// writeString 内
final spaceW = if (tp.getWidthOfSpace() > 0f) tp.getWidthOfSpace() / pw else 0f
```

`GlyphBox` 增加 `val spaceW: Float` 字段（归一化后）。

2. `groupGlyphsIntoWords` 的 `sameLine` 判断改成：

```kotlin
val hRef = max(g.h, lastH)
val maxGap = if (g.spaceW > 0f) {
    (g.spaceW * 0.55f).coerceAtMost(hRef * 0.40f)
} else {
    hRef * 0.16f            // 没有空格宽度信息时用保守值，绝不能用 0.42f
}
val sameLine = buf.isNotEmpty() &&
    abs(g.baseline - lastBase) <= hRef * 0.55f &&
    (g.x - lastRight) <= maxGap &&
    (g.x >= lastRight - hRef * 0.35f)
```

3. 收尾时对可疑结果打标记而不是直接丢：若 `trimmed.length >= 18` 或 `trimmed` 中间出现大写字母（`Regex("[a-z][A-Z]")` 命中），在返回的 map 里加 `"suspectMerged": true`，让 Dart 端有机会提示。

4. **保留** `flush()` 里"必须含字母或数字"的检查；**移除**"长度须 > 2"这条（它会丢掉 `a`、`I` 这类单字母词，而这些词在论文里经常出现）。改为只看是否含字母数字。

**Dart 侧（校验，不做 AI 分词）**：

5. 生词入库前（`vocab_service.dart:29 saveWordToVocab`，当前只判空、判重，**零校验**）加一道校验：若 `lexicon.lookup(lemma) == null && lexicon.lookup(surface.toLowerCase()) == null`，且 `surface.length > 12`，则返回一个新的结果类型 `SaveOutcome.suspectMerged`，由 UI 弹一个确认："「abcrecognition」在词典里查不到，可能是 PDF 识别把几个词粘在一起了。仍要保存吗？"
6. 生词详情页（`vocab_detail_sheet.dart`）增加「这个词识别错了」入口，提供两个动作：**改词**（输入正确拼写，删旧建新）与**拆开**（按用户输入的两个词分别入库）。底层用 `deleteVocabEntry` + `addVocabEntryWithInitialReview` 组合实现即可。

**明确否决**：不要调用 LLM 做分词。一页几百个词、纯几何问题，LLM 慢、要钱、会拆错 `state-of-the-art`，且错误会直接进生词本。几何 + 词典校验足够。

**验收**：用一篇双栏论文任选一页，导出分词结果人工抽查，错误合并率 < 1%；`a` / `I` / `of` 这类短词不再丢失；生词本里不再出现无空格长串。

---

### P0-5 · 段落完整性（R8 / R10 / R12 / R17 / R18）

建议子项顺序：**5d → 5f → 5e → 5a → 5b → 5c → 5g**。5d（iOS 文本串栏）和 5f（分栏失效）会直接让送去翻译的文字是错的，优先级最高；5a 在 Android 上已基本可用，排后面。

#### 5a. 行末标点改为结构信息（R10，健壮性）

实测 Android 端字符下标是对齐的，这一项不是 Android 的 bug 源头，但仍然要做：它让段落判断不再依赖"文本和词序必须完全一致"这个脆弱前提。在重建文本时（`pdf_xy_cut.dart:112-152`）顺手算出每行是否以句末标点结尾，直接写进 `PdfWordBox`：

- `PdfWordBox` 增加 `final bool endsSentence;`、`final String trailingPunct;`、`final bool isPageFurniture;`（5e 用）
- 三处一起改：构造函数、字段声明、`copyWithCharSpan`（当前它会丢掉所有新增字段）
- 重建时 `rw.trailingPunct` 含 `.` `!` `?` `。` 即置真
- `isBreakBetween` 第 3 条规则改为读 `words[upIdxs.last].endsSentence`

#### 5b. 段内跨栏（R8）

`extractParagraphForWord` 在向上扩到 `lineKeys[0]` 时，若：

- 该行是**本栏第一行**，且
- 该行**没有首行缩进**（`loLeft - colMinX <= 阈值`），

则说明这是从上一栏延续下来的段落，应继续到**上一栏**（同页 `columnIndex - 1` 的最后一行的末尾）继续向上扩。向下同理。

实现上把这套逻辑抽成 `List<int> _paragraphLineBounds(int seedLine, int col)`，让它返回 `(startLinePos, endLinePos, reachedColumnTop, reachedColumnBottom)`，不再固定在同一栏里。

#### 5c. 跨页拼接改为自动（R8 / R9）

不要依赖用户点「接下一页」。改为：

1. `PdfPageGlossController` 新增（**替换** `fetchFirstParagraphTextOfPage`，它当前取的是 `extractParagraphForWord(0)`，第 0 个词就是页眉，实测返回 `"Journal of Things Vol"`——R18）：

```dart
// 该页正文最后一个自然段：跳过 isPageFurniture，取最后一个正文栏的末段
Future<PdfParagraphSelection?> paragraphTailOfPage(int pageIndex);
// 该页正文第一个自然段：跳过 isPageFurniture 和顶部的通栏标题带，取第一个正文栏的首段
Future<PdfParagraphSelection?> paragraphHeadOfPage(int pageIndex);
```

拼接前做一次合理性检查：下一页首段若以小写字母或连字符续词开头，才视为"延续段"自动拼接；若以大写字母开头且上一段以句号结尾，视为新段落，不自动拼，只保留手动按钮。

2. `PdfInteractivePageSurface` 在 `extractParagraphForWord` 返回 `reachedColumnBottom == true || touchesPageEnd == true` 时，**自动**异步取下一页首段，拼到 `_stitchedTail`，并在胶囊旁显示一行灰字"已自动接上第 N 页开头";用户不想要可以点 × 撤销。
3. 向上同理：`reachedColumnTop` 时自动取上一页末段**前置**拼接（这部分只进文本，不做高亮，因为高亮只在本页）。
4. 「接下一页」按钮保留，仅作为**自动拼接失败时的手动兜底**。

#### 5d. iOS 文本来源统一（R12，高）

**现象（实测）**：PDFKit 按"跨栏逐行"出字时，左栏选段高亮看起来对，但送去翻译的文本是左右两栏交错的。原因是 `extractTextForRange` 用 `pageText.substring(first.charStart, last.charEnd)` 截取，而下标是在**另一种顺序**的文本里找到的。

`ios/Runner/VisionOcrPlugin.swift` 不要再把 PDFKit 的 `fullText` 作为 `pageText` 返回（当前 `:452`）。改为与 Android 一致：`"pageText": ""`，全文由 Dart 端按 XY-Cut 顺序重建（Android 实测此路径字符下标 0 失配）。

同时给 iOS 补 `leadingPunct` / `trailingPunct`：用匹配区间在 `nsText` 上向前/向后各取 1 个字符，若属于 `"([{\"'"` / `",.;:!?)]\""` 就带上。当前 iOS 完全没有这两个字段，改成 Dart 重建后如果不补，句号会全部丢失，断句和段落判断都会坏。**这两步必须一起提交。**

另外 iOS 传了 `lineIndex` 但 `pdf_importer.dart:160-176` 解析时直接忽略了，无害，不用处理。

**兜底**：`extractTextForRange` 里，若 `first.charStart < 0 || last.charEnd < 0`，或区间内任一词的 `charStart` 不单调递增，改为直接把 `words[s..e]` 的 `leadingPunct + surface + trailingPunct` 用空格拼起来，而不是用下标截取。宁可丢一点格式，也不能截出别的栏的文字。

#### 5e. 页眉 / 页脚 / 页码识别（R9 / R18）

在 `PdfXyCutAnalyzer.analyze` 里给每个词标 `isPageFurniture`。判定（满足任一即是）：

- 所在行段位于页面顶部 7% 或底部 7% 以内，且该行段 ≤ 8 个词，且与正文最近一行的垂直距离 > 2 倍行高
- 所在行段全是数字或罗马数字（页码），且位于顶部或底部 12% 以内

标为 furniture 的行段：

- 不参与 5f 的分栏空白谷扫描
- 排在阅读顺序的最前（页眉）或最后（页脚），各自单独一个 `columnIndex`
- 不参与"正文末尾""栏底"判断，不参与跨页拼接
- **仍然**可以点词查词（页眉里也可能有生词）

#### 5f. 分栏检测不被居中短行破坏（R17，高）

**现象（实测）**：页面只要有一行居中的短页眉或短标题（例如 x 范围 0.36–0.56），整页就退化成单栏，左右栏同一高度的行被拼成一行。

原因：`_LineSegment.isSpanning`（`pdf_xy_cut.dart:46-49`）只认"宽度 ≥ 0.54"或"同时越过 0.42 与 0.58"两个写死的坐标。居中短行两条都不满足，被当作正文并入栏带，恰好压在栏间空隙上，`_splitColumnsRecursive` 的 200 根竖直探针找不到空白谷。

改法：

1. 分两遍。第一遍：只用"宽度 < 0.48 且词数 ≥ 4"的行段做竖直空白谷扫描，求出候选分栏线 `gutterX`（以及空白谷宽度）。
2. 第二遍：任何行段只要 `minX < gutterX - valley/2 && maxX > gutterX + valley/2`（真正跨过了实测的栏缝），就视为通栏（`isSpanning = true`），不论宽窄。
3. 写死的 0.42 / 0.58 只作为"一页找不到任何空白谷"时的兜底。
4. 5e 的 furniture 行段在两遍中都排除。

#### 5g. 固化为单元测试

新建 `test/features/importer/pdf_xy_cut_layout_test.dart`。用合成词框（每词 `w=0.06, h=0.012`，词距 0.01）构造以下页面，断言分栏数、阅读顺序和选段文本：

| 用例 | 构造 | 断言 |
| :-- | :-- | :-- |
| A | 纯双栏正文 | `columns == {0,1}`；左栏选段不含右栏词 |
| B | A + 底部居中页码 `12` | 页码 `isPageFurniture`；`canStitchNext` 在左栏末行选段时为真 |
| C | A + 顶部居中短页眉（x 0.36–0.56） | 仍然 `columns` 含两栏正文；左栏选段不含右栏词（**当前代码此用例失败**） |
| D | A，`orderedPageText` 传"跨栏逐行"的文本（模拟 iOS） | 左栏选段文本不含右栏词（**当前代码此用例失败**） |
| E | 下一页 = 页眉 + 双栏 | `paragraphHeadOfPage` 返回正文首段，不是页眉（**当前代码此用例失败**） |
| F | 左栏段落延续到右栏顶部（右栏首行无缩进） | 选段跨栏取全 |

C、D、E 三条在当前代码上应该是红的，修完转绿，这就是本节的完成标准。

**验收**：任选 3 篇论文 × 每篇 5 段，长按选段后目测"上边界是第一行首字、下边界是段末句号"；跨栏段落能完整取到；跨页段落自动接上且不重复、不漏句。

---

## 3. P1 — 体验修正

### P1-1 · 胶囊移出缩放层（R13）

`pdf_page_overlay_painter.dart:311-399` 现在是 `InteractiveViewer > Listener > GestureDetector > Stack[画布, 胶囊]`。改为：

```dart
Stack(
  children: [
    Positioned.fill(child: _buildZoomableSurface(...)),   // 只剩画布
    if (_hasSelection) Positioned(...胶囊...),             // 不参与缩放
  ],
)
```

胶囊的 `top` 改为由 `_zoomCtrl.value` 把选区锚点变换到屏幕坐标后计算：

```dart
Offset _anchorScreenY(Offset normalizedAnchor) {
  final p = _zoomCtrl.value.transform3(Vector3(normalizedAnchor.dx * pageSize.width,
                                               normalizedAnchor.dy * pageSize.height, 0));
  return Offset(p.x, p.y);
}
```

这样放大后胶囊仍然贴在选区上方、大小恒定、不会被裁切。

### P1-2 · 原版 PDF 的模式胶囊（R14）

`reader_toolbar.dart:275-310` 的 `CupertinoSlidingSegmentedControl` 目前在两种视图下都是三选一。

- 当 `showNativePdf == true` 时，只渲染 `ReadingMode.reading` 与 `ReadingMode.parallel` 两项；用户此前若存的是 `study`，在原生视图里显示为 `reading` 但不改写数据库（重排视图里仍是 `study`）。
- 选中 `parallel` 时，如果当前是原生视图，弹一次提示：「对照模式需要重排版式，将自动切换」，确认后把 `_pdfOriginalMode` 置假，交给重排视图。这个跳转现在已经在 `reader_screen.dart:196-199` 造成困惑，需要显式告知。
- 「学习」保留在重排视图里，因为整套学习闭环（行内小字、词典优先、长按行为差异）只在重排下成立。

### P1-3 · 导读样式收敛（R15）

- 删除 `ComprehensionSheetHeader` 里的 `onToggleStyle` 分段器（`passage_comprehension_sheet.dart:264` 传入处一并清理）。
- 在抽屉标题右侧放一个不显眼的文字链：`换成小说视角` / `换成论文视角`（取决于当前 `_style`），点一下切换，切换后该书的偏好记到 `Book` 上并优先于 `defaultForBook`。
- `defaultForBook` 保持不变（`sourceType == 'pdf'` → 学术；`'catalog'` → 文学；其余按模式）。已经 99% 正确，不需要用户参与。

### P1-4 · 框选按行吸附（替代"玻璃悬浮框"）

用户提过"透明玻璃悬浮框自由框选"。判断：**不做成浮动玻璃面板**。抢手势的原因在事件层不在视觉层，改外观解决不了；而且矩形对连续文字是错误的形状（会带进隔壁栏、漏掉段尾、框住表格线）。

改为：`_evaluateMarqueeBox` 在纯坐标提取路径里（`pdf_crop_ocr_helper.dart:80-93`）不再逐个 `Rect.contains` 中心点，而是：

1. 收集中心点在框内的词
2. 把这些词按 `(columnIndex, lineIndex)` 分组
3. **只保留"覆盖了该行 ≥ 60% 宽度"的整行**，整行整行地取，丢弃半行
4. 若保留行数 < 2 或字母词总数 < 3，则降级 OCR（现有 `needsAutoOcrFallback` 逻辑保留）

这样用户大致一框就能得到干净的整段，不会选进表头、页码、栏间空隙。视觉上只需要把填充色降到 8% 透明度 + 1.2px 描边，就已经是"玻璃感"，不需要 `BackdropFilter`。

---

## 4. P2 — 可延后

### P2-1 · 复习节奏可视化

保留标准 SM-2（首次答对 → 次日；第二次 → 6 天；之后 ×ease；累计 ≥ 21 天毕业，见 `sm2.dart` / `vocab_service.dart:27`）。不做算法改动。

只加一件事：复习卡片回答后显示「下次复习：明天 / 6 天后」，让用户看见调度结果，否则会不信任这个系统。

如果后续想更贴近「不背单词」「百词斩」的当日节奏，正确做法是引入 **learning steps**（新词 `10min → 次日 → 6d`），这需要 `ReviewStates.dueAt` 支持分钟级精度并做一次 schema 迁移。**本轮不做**，先把上面 P0 修完。

### P2-2 · 调试覆盖层

加一个仅 debug 生效的开关，在原版 PDF 上叠画：

- 每个词按 `columnIndex` 上色（栏 0 红 / 1 蓝 / 2 绿）
- 每行的包围盒描边
- 段落边界画横线

用途：验收时肉眼确认 XY-Cut 有没有把栏切错，比看日志快得多。上线版本必须 `kDebugMode` 关掉。

### P2-3 · `paragraphIdForPage` 真实映射

当前按页数比例估段落（`pdf_page_gloss_controller.dart:103`），收藏词「跳回原文」会落到附近但不相干的位置。改为导入时把 XY-Cut 出来的自然段真正写入 `paragraphs` 表并记录 `pageIndex → paragraphId[]` 映射。工作量大，非阻塞。

---

## 5. 明确不做

| 想法 | 为什么不做 |
| :-- | :-- |
| LLM 分词 | 几何问题用几何解；LLM 慢、贵、会拆错专有名词，错误还会进生词本 |
| 自由浮动的透明玻璃框选面板 | 抢手势的根因在事件层；且矩形对连续文字是错误形状 |
| 位图页上画行内中文 | Law 1。行距不足时必然出现"时有时无"，那个不确定性比没有更糟 |
| 「本页生词条」 | 与点词查词完全重复 |
| 把「学习 / 阅读 / 对照」在原生 PDF 里做出三个可见差异 | 位图页放不下学习闭环，强行造差异就是造假 |

---

## 6. 执行顺序与工时

严格串行，每一步做完必须真机跑一次再进下一步。

| 步骤 | 内容 | 预估 |
| :-- | :-- | :-- |
| 1 | P0-4 分词（Kotlin + 词典校验） | 1d |
| 2 | P0-2 手柄几何 + `nearestWordInColumn` | 0.5d |
| 3 | P0-1 手势架构重写 | 1.5d |
| 4 | P0-3 选区状态机 + `canStitchNext` | 1d |
| 5 | P0-5 段落（5d→5f→5e→5a→5b→5c→5g） | 3d |
| 6 | P1-1 胶囊移出缩放层 | 0.25d |
| 7 | P1-2 / P1-3 模式与样式收敛 | 0.5d |
| 8 | P1-4 框选按行吸附 | 0.5d |
| 9 | P2-1 下次复习时间显示 | 0.25d |
| 10 | P2-2 调试覆盖层 | 0.25d |

合计约 **8.5 人日**。

**为什么 1 排在 3 前面**：分词坏了会让所有下游验证失真（段落边界、断句、生词本），先修它，后面每一步的验收才有意义。

---

## 7. Fold5 真机验收清单

外屏（窄）与内屏（展开）各跑一遍。

**手势**
- [ ] 连续 10 次双指捏合，10 次都放大
- [ ] 单指上下滑连续翻 5 页，无卡顿、无跳页
- [ ] 放大到 3x，单指平移到页底，继续上滑能翻页
- [ ] 拖手柄全程页面不滚动
- [ ] 起始手柄、结束手柄，各点 5 次，5 次都命中

**选区**
- [ ] 长按表格区域 10 次，10 次都不冒出框选
- [ ] 已有框时点空白区，能退出而不是把框拖走
- [ ] 选区停在栏底时出现「接下一页」
- [ ] 选段上边界是第一行首字，下边界是段末句号（抽查 5 段）
- [ ] 跨栏段落能完整取到（双栏论文抽查 3 处）
- [ ] 跨页段落自动接上，不重复不漏句
- [ ] 放大状态下胶囊大小不变、不被裁
- [ ] 有居中页眉的双栏论文页，选左栏段落，送去翻译的文字不含右栏内容
- [ ] 有页码的页，选到正文最后一段时出现「接下一页」，接上的不是下一页页眉
- [ ] iPhone 上同一篇论文重复上面两条（iOS 文本路径与 Android 不同）

**分词**
- [ ] 导出一页分词结果，人工抽查错误合并率 < 1%
- [ ] `a` / `I` / `of` 这类短词不再丢失
- [ ] 生词本里没有无空格长串
- [ ] 生词详情能改词 / 拆分

**模式与样式**
- [ ] 原生 PDF 下模式只有「阅读 / 对照」
- [ ] 点「对照」有明确提示并切到重排
- [ ] 抽屉里没有「学术 / 文学」分段器，只有一行文字链
- [ ] 文字链切换后导读内容风格确实变化

**回归（不能坏）**
- [ ] 重排模式的 `SelectionArea` 选区与系统手柄正常
- [ ] 重排模式下「学习」模式的行内小字仍然出现
- [ ] 单词点按查词卡片正常
- [ ] 复习流程可完整走完一轮

---

## 8. 交付要求

1. 每完成一个 P0 项**单独提交一次**，commit message 用 `fix(pdf-reader): P0-x <一句话>`。
2. 提交信息附**改动点清单**，逐条对应本文的 R 编号。
3. 必须贴出原始 `flutter analyze` 与 `flutter test` 输出，不允许只说"已通过"。
4. 附 Fold5 验收清单的勾选结果截图或视频；没跑到的项要写明"未验证"。
5. 涉及 Kotlin / Swift 的改动必须重新 `flutter clean` 后完整构建一次，不能只热重载。
6. 若某项实测不成立（例如 P0-1 的 `onInteractionUpdate` 在某机型上不触发），**停下来报告**，不要用更 hack 的方式硬顶。

---

## 9. 与旧文档的关系

- `docs/v2_5_detailed_plan.md` 第一部分（用户分层、物理约束、五条定律）**继续有效**，作为设计依据保留。
- 该文档第四、五部分关于选区交互与 PDF 呈现的描述**已被本文取代**。
- `docs/v2_5_handoff_prompt.md` 的执行顺序已被本文第 6 节取代。
