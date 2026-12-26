/// Plain-spoken Chinese status & error messages for `AI1 · 修复 DeepSeek 查词与翻译`.
abstract final class LingferAiStatusStrings {
  static const String missingSentence = '未提取到完整原句，请先参考本地词典释义。';
  static const String aliyunConsentOff = '在线释义未开启，仍可使用本机词典。';
  static const String unconfigured = '当前未连接在线释义服务，本地词典、生词收藏与复习均可正常使用。';
  static const String offline = '网络未连接。可先查看本地词典，恢复网络后再重试。';
  static const String timeout = '在线释义超时，请重试。本地词典仍可使用。';
  static const String unauthorized = '在线释义验证未通过，本地词典仍可用。';
  static const String rateLimited = '请求较频繁或今日额度已用完，请稍后再试。本地词典仍可用。';
  static const String budgetExceeded = '在线服务繁忙或今日公共额度已满，请稍后再试。本地词典仍可用。';
  static const String protocolMismatch = '在线释义接口版本不匹配，需要更新服务配置。本地词典仍可用。';
  static const String streamInterrupted = '内容传输中断，未保存不完整结果，请点重试。';
  static const String pdfNoTextLayerHint = '此页无内嵌文字层 · 长按可框选识字翻译';
}
