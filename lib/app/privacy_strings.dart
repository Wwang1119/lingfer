abstract final class LingferPrivacyStrings {
  static const online = '在线释义与段落导读';
  static const off = '未开启';
  static const on = '本次已开启';
  static const disabled = '默认在线服务未配置';
  static const optIn = '本次使用期间同意并开启';
  static const optInTitle = '在线释义与导读（默认关闭）';
  static const optInNote =
      '开启后，语渡会通过阿里云将上述文本交给 DeepSeek 处理。'
      '翻译或解读还可能使用书名、开篇内容、章节、图注、术语和相邻段落。'
      '中转服务会用随机安装标识及 IP 地址限制调用量。请勿发送敏感内容。'
      'AI 生成的内容可能有误。关闭后停止新请求，已发送的内容无法撤回。'
      '重新启动应用后需再次开启。';
  static const pilot = '学习同步（试用，默认关闭）';
  static const pilotSummary = '原书保存在本机。登录、学习同步和在线释义可分别使用，登录不会自动上传学习记录。';
  static const pilotNote =
      '登录后需要另行确认，才会向账号服务发送已收藏或标为认识的词、状态、学习日汇总和复习进度。'
      '例句与句中义、阅读位置指纹可分开选择。原书和 AI 缓存不上传。'
      '可在学习同步中暂停、导出或删除云端副本。删号后会撤销会话并清除关联的云端学习记录。'
      '恢复旧快照时会核对独立的删除记录。';
  static const cache = '本机 AI 缓存';
  static const cacheNote = '关闭在线释义后，仍可离线重看已缓存的结果。清理只影响当前书架的缓存，已收藏的词义和例句会保留。';
  static String count(int entries) => '$entries 条';
  static const unavailable = '暂时无法读取缓存。';
  static const clear = '清理缓存';
  static const clearTitle = '清理本机 AI 缓存？';
  static const clearNote = '会清空当前书架缓存的在线释义、译文和解读。以后查看时可能需要重新联网。';
  static const clearAndStop = '同时会关闭本次在线释义，停止正在进行的请求。';
  static const cleared = '已清理缓存';
  static const failed = '暂时无法清理缓存，请稍后重试。';
  static const retry = '重新读取';
}
