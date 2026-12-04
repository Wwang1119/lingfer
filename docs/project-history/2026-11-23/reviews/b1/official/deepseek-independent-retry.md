总判断：P0=0（按 B1 声明的离线隔离范围）；P1=3 项，均为静态可构造路径或门禁缺口，不是真机 SDK 结论。B1 是合格的逻辑脚手架，不是实际 `SfPdfViewer` 控件探针，也不构成设备/发布通过。下一最小修补：清选时废止未提交 pending 但保留已提交锚点；补 `pageSize`/viewport 有限正值与同页尺寸一致性校验；封闭 `externalFixture` 与 `ReadbackObservation` 的来源，UI 不对合成观察显示“原句已恢复”。修完即停。

**P1-1 清选后旧 pending 可复活（确定缺陷）**
`lib/pdf_probe/pdf_probe_session.dart:33-37` 收到无标签清选只置 `nativeCleared=true`，不清 `frozenSnapshot`；`:45-50` 的 `applyPending` 仍会提交清选前的 pending。保留已提交锚点是对的，但“保已提交锚点”与“保未提交 pending”不同义。现有测试 `an untagged clear does not drop a pending or committed anchor` 把两者当同义，并断言 `applyPending` 后提交，违反 B1.2“不把未定位状态改成成功”。无标签回调不能区分程序清选、用户取消或关闭，不能据此造 SDK 来源；只能本地失效 pending。补测：pending→clear→apply，锚点应为空；已提交→clear，锚点/标注保留；pending→clear→新非空→apply，只允许新代际提交。

**P1-2 几何有限正值缺口（确定缺口）**
`lib/pdf_probe/pdf_locate.dart:61-66` 的 `_insidePage` 只判 `>0`，`Size(infinity, 400)` 会通过，且 `right <= infinity` 成立。`lib/pdf_probe/pdf_probe_models.dart:14-22` 的 `PdfViewport` 构造无校验；`lib/pdf_probe/pdf_restore.dart:3-10` 原样写入恢复计划。另 `pdf_locate.dart:22-27` 只逐行检查 `pageSize`，未要求同页各行尺寸一致。补测：`Size(infinity/NaN/负值)`、viewport `inf/NaN/负宽高`、同一页不同 `pageSize`，均应失败关闭或 `unverified`，`planRestore` 不得产出有效恢复值。

**P1-3 证据来源未封闭（门禁缺口，非已发生设备误报）**
`lib/pdf_probe/pdf_probe_models.dart:10` 的 `externalFixture` 公开，`:56-63` 的 `PdfSelectionSnapshot` 可任意构造，`:173-184` 的 `ReadbackObservation` 布尔可任意注入；`lib/pdf_probe/pdf_probe_session.dart:86-97` 的 `reopen` 接受并置 verdict；`lib/pdf_probe/pdf_offline_probe_view.dart:22-28` 把 `selectionRestored` 显示为“原句已恢复”。`injected gates...` 单测已证明仅靠注入真值即可产生该状态。当前无生产接线，所以不是已发生设备误报；但 `externalFixture` 或合成布尔不能作为 SDK/设备独立证据，需 test-only/witness/source 门禁。另 `annotationApplications`（`pdf_probe_session.dart:17,62,96`）是内存请求计数，不是 `addAnnotation` 观测；`outboundRequestCount`（`:27`）是 const 0，也不是网络实测，应改名或与真实观测字段分离。

**范围与待证**
实际 SDK 探针未达：无 `SfPdfViewer`、无真实 PDF；14 个测试是 packet 自报，我未执行，不证明 SDK 通过。`publicCurrentPageGetter` 全拒 `pageIdentityUnproven` 是安全的，但没有真实成功路径。推进至少需要：独立于 `controller.pageNumber` 的页号或页局部坐标来源；真实非空选区与行框；已知页内容/槽位命中；真机可见性、字形覆盖、遮挡观察。仅当前页+同文、`externalFixture`、单测布尔都不够；这也不说明 SDK 必错。

文本规范化代码符合冻结口径：CRLF/CR→LF，整串首尾仅 ASCII 空格/LF；列出的不等价测试覆盖较好。缺 `invalidPage`、`pageSizeUnavailable/outside`、同页尺寸不一致等分支。测试还有空 anchor 掩盖：`test/pdf_offline_probe_test.dart` 的 `proposed numeric slack...` 用 `lines: []` 的锚点，`pdf_restore.dart:52-58` 又要求非空行，失败可能来自空锚点而非数值不精确；应改用非空锚点，并加 exact numbers + true visuals 的隔离阳性对照。

占位 widget 测试只证明固定 180px 槽与卡片在默认尺寸不重叠，不证明真实 PDF、窄屏、大字、键盘场景；这是范围不足，不是已证 bug。网络、撤销、缓存、删书未接线，不报已有泄露；未来三点检查仍须串行/原子提交，同 zoom/scroll 不证明可见同句。

**下一最小修补与停止条件**
只改探针模型/session/locate/restore 与测试：①清选失效 pending；②有限正值及同页尺寸一致性校验；③fixture/readback 来源分离，UI 只认真实来源；④修正空 anchor 测试。修完停在离线逻辑脚手架：不接生产、不联网/持久化、不冻结容差、不宣布真机或发布通过。下一步需真实 `SfPdfViewer`、独立页证据和目标设备观察，才谈校准。