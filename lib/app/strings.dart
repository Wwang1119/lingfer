import 'auth_strings.dart';
export 'auth_strings.dart';
export 'library_strings.dart';
export 'lookup_strings.dart';
export 'onboarding_strings.dart';
export 'passage_strings.dart';
export 'privacy_strings.dart';
export 'reader_strings.dart';
export 'vocab_profile_strings.dart';

/// Centralized user-facing UI strings for Lingfer v2 (`docs/PLAN.md` Rule 7).
abstract final class LingferStrings {
  static const String appName = '语渡';
  static const String appFullTitle = '语渡 Lingfer';

  // Bottom navigation tabs
  static const String tabLibrary = '书架';
  static const String tabVocab = '生词';
  static const String tabSettings = '设置';

  // Themes
  static const String themeLight = '浅色';
  static const String themeSepia = '米黄';
  static const String themeDark = '深色';

  // Vocabulary levels
  static const String levelZk = '中考';
  static const String levelGk = '高考';
  static const String levelCet4 = '四级';
  static const String levelCet6 = '六级';
  static const String levelKy = '考研';
  static const String levelIelts = '雅思';
  static const String levelToefl = '托福';
  static const String levelGre = 'GRE';
  static const String levelAdvanced = '高阶';
  static const String levelGeneral = '日常阅读';

  // Gloss densities
  static const String densityOff = '关闭';
  static const String densityLow = '低';
  static const String densityMedium = '中';
  static const String densityHigh = '高';
  static const String settingsDensityLow = '少';
  static const String settingsDensityMedium = '适中';
  static const String settingsDensityHigh = '多';
  static const String densityLowHint = '平均每 40 词标 1 处最难超纲词，版面最克制';
  static const String densityMediumHint = '平均每 20 词标 1 处超纲词，兼顾流畅阅读与提示';
  static const String densityHighHint = '平均每 10 词标 1 处且重复出现也标注，适合密集精读';

  static String glossDensityHint(String name) => switch (name) {
    'low' => densityLowHint,
    'high' => densityHighHint,
    _ => densityMediumHint,
  };

  // Library & Bookshelf
  static const String continueReading = '继续阅读';
  static const String addContent = '添加内容';
  static const String p1ImportFile = '导入文件';
  static const String p1CameraOcr = '拍照识字';
  static const String p1PickPhotos = '从相册选取';
  static const String p1CuratedBooks = '精选原著';
  static const String photoPreviewTitle = '预览已选图片';
  static String photoPreviewCountSummary(int count) =>
      '已选 $count 张，确认后按顺序识字合并为一本读物';
  static String photoPreviewConfirmAction(int count) => '开始识字导入（$count 页）';
  static const String photoPreviewRemoveSemantics = '移除此张图片';
  static const String booklistLocalReady = '本地可用';
  static const String booklistNeedsDownload = '需下载';
  static const String booklistAlreadyOnShelf = '已在书架';
  static const String emptyFilterBrowseCatalogAction = '浏览精选原著';
  static const String emptyFilterAddImportAction = '导入文件或拍照识字';
  static const String addReadingContentTitle = '添加阅读内容';
  static const String addReadingContentSubtitle = '也可在微信或系统文件长按文档，选择「用语渡打开」';
  static const String addDocCardTitle = '导入本地文档';
  static const String addDocCardDesc = '支持 PDF 学术论文、EPUB 电子书与 TXT 文本';
  static const String addOcrCardTitle = '拍照或相册识字';
  static const String addOcrCardDesc = '拍摄纸质书页或讲义，离线 OCR 智能提取英文段落';
  static const String addCatalogCardTitle = '浏览精选原著';
  static const String addCatalogCardDesc = '内置经典公版英文读物，按词汇量分级即点即读';
  static const String importFile = '导入文件（EPUB / TXT / PDF）';
  static const String importFromCamera = '拍照识字导入';
  static const String importFromCameraDesc = '现场拍摄纸质书页、论文讲义并提取英文段落';
  static const String importFromPhotos = '从相册选择图片';
  static const String importFromPhotosDesc = '可一次多选书页截图，按顺序合并为一本读物';
  static const String browseBooklist = '从分级公版书单添加';
  static const String shelfFilterAll = '全部';
  static const String shelfFilterImported = '我的导入';
  static const String shelfFilterCatalog = '精选原著';
  static const String shelfSortRecentRead = '最近阅读';
  static const String shelfSortRecentAdded = '最近添加';
  static const String shelfSortTitle = '按书名';
  static const String renameBookAction = '重命名与作者';
  static const String renameBookTitle = '编辑书籍信息';
  static const String bookTitlePlaceholder = '输入书名';
  static const String bookAuthorPlaceholder = '输入作者或课程备注';
  static const String saveChanges = '保存修改';
  static const String emptyFilterMessage = '该分类下暂无书籍';
  static const String pdfCornerBadge = 'PDF';
  static const String emptyLibraryTitle = '书架还没有书';
  static const String emptyLibrarySubtitle =
      '从下方推荐公版英文书开始，或点击右上角“+”导入你自己的书籍与论文。';
  static const String unsupportedIncomingTitle = '不支持此格式';
  static const String unsupportedIncomingMessage =
      '语渡目前仅支持打开 PDF、EPUB 与 TXT 文档。';
  static const String incomingReadFailedMessage =
      '未能读取该文件，请从文件来源重新选择“用其他应用打开”。';
  static const String incomingTooLargeMessage =
      '文件超过 150 MB，暂时无法导入。可以先拆分或压缩后再试。';
  static const String deleteBookTitle = '删除这本书？';
  static const String deleteBookMessage = '书籍正文与章节缓存将被移除；你在书中收藏过的生词会继续保留在生词本中。';
  static const String deletedBookPlaceholder = '已删除的书';
  static const String cancel = '取消';
  static const String delete = '删除';
  static const String confirm = '确认';
  static const String retry = '重试';
  static const String close = '关闭';

  // Reader & Lookup
  static const String tableOfContents = '目录';
  static const String typographyPanelTitle = '排版与注释';
  static const String fontSizeLabel = '阅读字号';
  static const String lookupFontSizeLabel = '释义字号';
  static const String lookupFontSizePdfHint = '用于词卡释义与重排阅读，不改写原版页面';
  static const String typographyFirstTimeHint = '正文、译文与词卡共用此字号；打开词卡后也可直接缩放';
  static const String pdfPageZoomLabel = '页面缩放';
  static const String pdfSwitchToReflow = '切换重排';
  static const String pdfResetZoom = '重置';
  static const String decreaseFontSizeSemantics = '减小阅读字号';
  static const String increaseFontSizeSemantics = '增大阅读字号';
  static const String adjustFontSizeSemantics = '调整阅读字号';
  static const String zoomOutPageSemantics = '缩小页面';
  static const String zoomInPageSemantics = '放大页面';
  static const String settingsFontPreviewBody =
      'The difference was statistically significant across repeated trials.';
  static const String settingsSharedSampleBody =
      'Repeated trials show a significant difference behind subtle daily '
      'habit: calm patience preserves clarity through quiet accumulation, '
      'even while ubiquitous noise fills every ordinary winter evening '
      'across busy modern city streets.';
  static const String settingsSharedSampleTranslation =
      '多次试验表明，细微日常习惯背后存在显著差异：即使喧嚣噪音充满繁忙现代街巷的寻常冬夜，沉静耐心仍能借点滴积累保持明晰。';
  static const String settingsSampleTapHint =
      '轻触英文单词可预览词卡并直接调字号（离线预览，不联网、不计入生词）';
  static const String settingsFontPreviewSense = '在这句话里的意思：adj. 统计显著的';
  static const String settingsFontPreviewExample =
      'She made a significant contribution.';
  static const String themeLabel = '阅读主题';
  static const String appearanceSectionTitle = '外观';
  static const String readingPreferencesSectionTitle = '阅读偏好';
  static const String glossToggleLabel = '超纲词轻注释';
  static const String glossDensityLabel = '注释密度';
  static const String viewOriginalPdf = '看原版 PDF';
  static const String pdfModeOriginal = '原版';
  static const String pdfModeReflow = '重排';
  static const String modeStudy = '学习';
  static const String modeReading = '阅读';
  static const String modeParallel = '对照';
  static const String modeAuto = '自动';
  static const String newBookDefaultModeLabel = '默认阅读模式';
  static const String modeAutoHint = '精选原著用学习模式，导入文件用阅读模式';
  static const String modeStudyHint = '在超纲难词上方浮出中文小字，适合精读与积累词汇';
  static const String modeReadingHint = '隐藏行内中文，仅保留淡蓝难词标记，需要时点词查看语境释义';
  static const String modeParallelHint = '隐去单词标记，在每段原文下方直接附上整段中文译文';

  static String readingModeHint(String modeKey) => switch (modeKey) {
    'study' => modeStudyHint,
    'reading' => modeReadingHint,
    'parallel' => modeParallelHint,
    _ => modeAutoHint,
  };
  static const String translateWholeParagraph = '整段译文';
  static const String aiPassageGuide = '导读';
  static const String passageTranslationTab = '译文';
  static const String copyText = '复制';
  static const String copiedSelectedTextToast = '已复制选中文字';
  static const String boxSelectPdf = '框选';
  static const String boxSelectArmedHint = '拖动框选区域 · 点空白处取消';
  static const String boxSelectRecognizing = '识别中…';
  static const String switchToOcrResult = '用 OCR 结果';
  static const String wholeParagraphAction = '整段';
  static const String guideStyleAcademic = '学术';
  static const String guideStyleLiterary = '文学';
  static const String guideSectionCore = '核心意思';
  static const String guideSectionArgumentRole = '在论证里的位置';
  static const String guideSectionLiteraryRole = '语气与脉络';
  static const String guideSectionKeyPoints = '指代与难点';
  static const String passageGuideFailed = '暂时无法获取段落导读';
  static const String switchToNovelLens = '换成小说视角';
  static const String switchToPaperLens = '换成论文视角';
  static const String parallelNeedsReflowTitle = '切换至重排版式';
  static const String parallelNeedsReflowMessage = '对照模式需要重排版式，将自动切换';
  static const String suspectMergedTitle = '可能是识别粘连词';
  static const String stillSaveWord = '仍要保存';
  static const String vocabFixWrongWord = '这个词识别错了';
  static const String vocabFixRenameTab = '改词';
  static const String vocabFixSplitTab = '拆开';
  static const String vocabFixRenameHint = '输入正确拼写（如 superpixel）';
  static const String vocabFixSplitHint = '用空格分隔多个词（如 superpixel guided）';
  static const String vocabFixApply = '保存修正';
  static const String pdfDebugOverlayToggle = 'PDF 分栏调试框（Debug）';
  static const String glossDebugOverlayToggle = '行间词注基线调试框（Debug）';
  static const String nextReviewTomorrow = '下次复习：明天';
  static String nextReviewInDays(int days) => '下次复习：$days 天后';
  static String suspectMergedSaveConfirm(String word) =>
      '「$word」在词典里查不到，可能是 PDF 识别把几个词粘在一起了。仍要保存吗？';
  static const String appendScanPages = '追加拍照页面';
  static const String highlightParagraph = '高亮这一段';
  static const String removeHighlight = '取消高亮';
  static const String translateParagraph = '翻译这一段';
  static const String collapseTranslation = '收起译文';
  static const String senseInContextLabel = '在这句话里的意思';
  static const String dictionarySenseLabel = '词典释义';
  static const String expandDictSense = '展开完整词典释义';
  static const String collapseDictSense = '收起词典释义';
  static const String wordNotInDictionary = '词典里没有这个词';
  static const String contextSenseUnavailable = '暂时无法获取语境释义';
  static const String paragraphTranslationFailed = '暂时无法获取段落译文';
  static const String addToVocab = '收进生词本';
  static const String alreadyInVocab = '已在生词本';
  static const String markAsKnown = '我认识';
  static const String markedKnownToast = '已标记认识，后续不再注释该词';

  // Vocab & SM-2 Review
  static const String startReview = '开始复习';
  static const String noVocabTitle = '生词本还是空的';
  static const String noVocabSubtitle = '阅读英文原文时点任意单词，即可查看语境释义并连同原句一键收藏。';
  static const String noMasteredVocabTitle = '还没有已掌握的词';
  static const String noMasteredVocabSubtitle =
      '在查词卡点“我认识”或复习连续达标后，单词会归入这里且不再在正文中画虚线打扰。';
  static const String noReviewDue = '今天待复习 0 个，继续去读书吧';
  static const String noReviewDueSubtitle = '继续去读书吧，遇到好词随手收藏';
  static const String vocabTabLearningLabel = '学习中';
  static const String vocabTabMasteredLabel = '已掌握';
  static const String jumpToSource = '跳回书中原文';
  static const String markMasteredAction = '标为已掌握';
  static const String relearnAction = '重新学习';
  static const String tapCardToFlip = '轻触卡片查看释义与出处';
  static const String reviewRevealDirectly = '想不起来，直接看解析';
  static const String reviewNextItem = '下一个';
  static const String reviewMarkMastered = '太熟了，标为已掌握';
  static const String reviewRetryLater = '记住了，稍后再测';
  static const String reviewRequeueBadge = '错词巩固';
  static const String reviewChoosePrompt = '结合上方语境，选出最贴切的释义';
  static const String reviewNoSentenceHint = '暂无原句上下文，请选择核心词义';
  static const String gradeAgain = '忘了';
  static const String gradeHard = '模糊';
  static const String gradeGood = '记得';
  static const String gradeEasy = '简单';
  static const String reviewCompleteTitle = '本组复习完成';
  static const String backToVocab = '返回生词本';

  // Onboarding
  static const String onboardingLangTitle = '你常读哪种语言？';
  static const String onboardingLangSubtitle = '英语支持离线查词和分级注释。选段翻译与解读需开启在线释义。';
  static const String langEnglish = '英语';
  static const String langEnglishDesc = '原著与论文，可在难词上方显示中文';
  static const String langJapanese = '日语';
  static const String langJapaneseDesc = '保留日文原文，可选段翻译';
  static const String langEuropean = '法 / 德 / 西';
  static const String langEuropeanDesc = '法语、德语和西班牙语，可选段翻译';
  static const String langChinese = '中文与古籍';
  static const String langChineseDesc = '古文与论文，可选段查看白话解读';
  static const String langOther = '其他外语';
  static const String langOtherDesc = '俄语、韩语等，可选段翻译';
  static const String onboardingStep1Title = '你在准备什么？';
  static const String onboardingStep1Subtitle = '按你的目标优先标注难词，之后可在设置中调整。';
  static const String onboardingStep2Title = '选个舒服的注释密度';
  static const String onboardingStep2Subtitle = '试着点一个英文单词。这里的查词和收藏不会写入学习记录。';
  static const String onboardingDensityLiveHint = '阅读中可随时调整或关闭注释';
  static const String onboardingStep3Title = '选一篇短篇试读';
  static const String onboardingStep3Subtitle =
      '点选即可加入书架，全文离线可读。也可以到书架导入自己的文件。';
  static const String nextStep = '下一步';
  static const String startReadingNow = '开始阅读';

  // Settings & Diagnostics
  static const String readingLanguageSetting = '原文语言';
  static const String myLevelSetting = '词汇等级';
  static const String myLevelSettingHint = '优先标注高于此等级的词';
  static const String nonEnglishSettingHint =
      '已收起英语分级注释设置（原英语偏好已保留）；阅读时可长按或框选段落获取中文译文与导读。';
  static const String chineseSettingHint =
      '已收起英语分级注释设置（原英语偏好已保留）；阅读时可长按或框选段落获取白话释读与脉络导读。';
  static const String glossDensitySetting = '注释密度';
  static const String replayOnboarding = '重新打开新手引导';
  static const String exportUsageStats = '导出本机使用统计（JSON）';
  static const String readingNetworkInlineNote =
      '启用在线释义时，阅读停留预取语境释义、对照模式自动译文，以及点词、选段导读和识字清洗会发送相应文本片段；离线时自动使用本地词典。';
  static const String privacyAndAbout = '关于与隐私说明';
  static const String privacySummary =
      '书籍、阅读进度、生词与复习记录默认保存在本机。邮箱登录、在线释义和下载远程书目需要联网。';
  static const String privacyViewDetailsAction = '处理范围与删除说明';
  static const String privacyDetailSheetTitle = '隐私处理范围与删除说明';
  static const String privacyScopeLocalTitle = '保存在本机的内容';
  static const String privacyScopeLocalDesc =
      '导入的 PDF、EPUB、TXT 全文，书架封面与阅读进度，生词本、已掌握词表、复习记录与高亮默认保存在设备本地，离线也可阅读和复习。';
  static const String privacyScopeAutoAiTitle = '停留预取与对照翻译（自动联网）';
  static const String privacyScopeAutoAiDesc =
      '开启在线释义后，阅读英文停留时会自动预取当前及相邻段落难词的语境释义。切换到「对照」模式时会自动请求可见段落译文。未开启时不发送在线释义请求。';
  static const String privacyScopeManualAiTitle = '主动查词、段落解读与识字清洗';
  static const String privacyScopeManualAiDesc =
      '开启后，查词、段落翻译、解读或清洗识别文字时，会通过加密连接发送相应文本，并在本机缓存结果。扫描识字在本机进行，论文导读的原文摘录也在本机生成。';
  static const String privacyScopeDeleteTitle = '账号与本机数据删除方式';
  static const String privacyScopeDeleteDesc =
      '可在设置的账号入口退出登录或删除云端账号。长按书架中的书可删除导入副本，原文件不受影响。生词和例句需在生词本中另行删除。已导出的文件、系统备份请到相应位置管理。';
  static const String debugComponentGallery = '基础组件预览（Debug）';

  // Account & Email Verification Auth
  static const String emailLoginEntryTitle = '邮箱登录';
  static const String emailLoginEntrySubtitle = '不登录也能阅读和复习';
  static const String emailLoginAction = '登录';
  static const String accountStatusActive = '已登录';
  static const String accountStatusRestoring = '正在校验会话…';
  static const String accountSignedInSubtitle = '书籍和学习记录仍在本机 · 轻触管理账号';
  static const String emailLoginSheetTitle = '邮箱验证码登录';
  static const String emailLoginSheetIntro = '首次验证后自动创建账号';
  static const String emailInputPlaceholder = '输入常用邮箱（支持 QQ、163 等）';
  static const String emailLocalDataReassurance = '书籍和学习记录仍在本机';
  static const String sendSixDigitCode = '获取 6 位验证码';
  static const String verifyCodeSheetTitle = '输入 6 位验证码';
  static const String changeEmailAction = '‹ 更换邮箱';
  static const String verifyAndSignIn = '验证并登录';
  static const String resendVerificationCode = '重新发送验证码';
  static const String codeExpiredInlineHint = LingferAuthStrings.expired;
  static String codeSentToMaskedEmail(String maskedEmail) =>
      '验证码已发送至 $maskedEmail，请查收邮件并输入 6 位数字。';
  static String resendCountdownLabel(int seconds) => '$seconds 秒后可重新发送';
  static const String accountSheetTitle = '语渡账号';
  static const String accountDataBoundaryTitle = '云端账号与本机数据边界';
  static const String accountCloudDataTitle = '云端账号数据';
  static const String accountCloudDataDesc = '服务端处理登录邮箱、验证码与会话信息，用于验证身份和管理账号。';
  static const String accountDeviceDataTitle = '设备上的书籍与学习数据';
  static const String accountDeviceDataDesc =
      '导入的 PDF/EPUB/TXT 文档、阅读进度、生词本、复习状态与批注均保存在本机。';
  static const String signOutAction = '退出登录';
  static const String signOutHint = '退出仅清除本机登录会话，不影响书架上的书籍与生词。';
  static const String deleteAccountAction = '删除账号';
  static const String deleteAccountSheetTitle = '确认删除语渡账号？';
  static const String deleteAccountWarningIntro = '请核对要删除的账号及其对本机阅读记录的影响。';
  static const String deleteAccountCloudImpactTitle = '将被永久删除（云端账号）';
  static const String deleteAccountCloudImpactDesc =
      '服务端将立即注销你的语渡账号、清除邮箱绑定并撤销全部会话，不可恢复。';
  static const String deleteAccountLocalKeptTitle = '继续保留在本机（书籍数据）';
  static const String deleteAccountLocalKeptDesc =
      '当前设备上的导入书籍、阅读进度、生词本与批注不会丢失，你仍可离线继续阅读。';
  static const String confirmPermanentDeleteAccount = '确认永久删除账号';
  static const String backToAccountDetail = '返回账号详情';

  static String dueReviewBadge(int count) => '今天待复习 $count 个词';
  static String dueReviewHeader(int count) => '今天待复习 $count 个';
  static String vocabTabLearning(int count) => '学习中 ($count)';
  static String vocabTabMastered(int count) => '已掌握 ($count)';
  static String reviewFromBook(String title) => '来自《$title》';
  static String firstEncounteredIn(String bookTitle) => '你在《$bookTitle》里第一次遇到它';
  static String migratedBooksBanner(int count) => '已为你迁移 $count 本书';
  static String onboardingDensityHint(int count) =>
      '当前档位在此段标注 $count 处难词（点选单词也可直接查词）';
  static String reviewSummaryStats(int total, int remembered) =>
      '本次共复习 $total 个词，记住 $remembered 个';

  // P2 switchable iOS bottom bar prototype comparison labels
  static const String iosBottomBarPrototypeTitle = '底栏实现对比';
  static const String iosBottomBarFlutter = 'Flutter 胶囊';
  static const String iosBottomBarNativeGlass = '原生玻璃';
  static const String iosBottomBarSystemTab = '系统标签栏';

  // L1 Multi-context vocabulary, provenance, source review, and reliable jump
  static const String saveAdditionalContext = '再存这个例句';
  static const String senseSourceAi = 'AI 语境';
  static const String senseSourceDictionary = '词典释义';
  static const String senseSourceUser = '已修订';
  static const String primaryContextBadge = '主例句';
  static const String setAsPrimaryContext = '设为主例句';
  static const String savedContextsHeader = '已存语境与例句';
  static const String editContextAndWord = '编辑词形与例句';
  static const String removeSavedCard = '删除生词卡';
  static String removeCardTitle(String lemma) => '删除“$lemma”的生词卡？';
  static String removeCardDetails(bool mastered) =>
      '将删除这张卡的例句和复习计划。原书会保留。'
      '${mastered ? '这个词仍标为认识，可在“已掌握”中撤销。' : ''}';
  static const String vocabUpdateFailed = '未能更新生词';
  static const String vocabLocalWriteFailed = '未能保存这次修改，请稍后重试。';
  static const String vocabEntryChanged = '词条已更新或移除，请回到生词列表查看。';
  static const String vocabLoadFailed = '暂时无法读取生词，请稍后重试。';
  static const String deleteSingleContext = '删除此例句';
  static const String reviewBySourceAction = '按来源';
  static const String reviewTodayDueTitle = '今天待复习';
  static const String reviewAllSourcesFilter = '全部来源';
  static const String reviewSourcePickerTitle = '按来源复习';
  static const String reviewOtherContextsLabel = '其他已存语境';
  static const String reviewSurfaceFormLabel = '原词';
  static const String missingSourceSheetTitle = '原文未在当前设备';
  static const String missingSourceSheetDesc =
      '原文件已移除或尚未在此设备导入，已保存的词义、例句与复习记录完好保留。';
  static const String relinkLocalSourceFile = '在本机选择原文';
  static const String continueReviewAction = '继续复习';
  static const String relinkNoReliableMatch = '所选文档中未找到与这句原文可靠匹配的位置，已保留原有记录。';
  static String contextsCountBadge(int count) => '$count 处语境';
}
