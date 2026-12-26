/// Visible only in developer builds.
abstract final class LingferDeveloperStrings {
  static const panel = '调试代理';
  static const configured = '当前构建已指定服务，不能使用自定义代理。可在隐私设置里管理本次联网。';
  static const intro = '仅用于开发和内测。请填写自建代理的访问口令，模型密钥只放在服务端。选择“仅保存”会关闭本次调试联网。';
  static const auto = '自动';
  static const current = 'v2 代理';
  static const legacy = '旧版代理';
  static const gateway = 'HTTPS 代理地址';
  static const credential = '代理访问口令';
  static const reuse = '已保存，留空沿用';
  static const model = '旧版模型名（可选）';
  static const urlInvalid = '请填写完整的 HTTPS 代理地址，不要带账号、查询参数或片段。';
  static const credentialInvalid = '请为这个地址填写代理访问口令，不要填模型密钥。';
  static const modelInvalid = '模型名限 128 个英文字符、数字或点、横线、下划线、冒号和斜杠。';
  static const readFailed = '无法读取本机调试配置，请重试。';
  static const writeFailed = '未能确认本机配置已更新，本次调试联网已关闭。请重试。';
  static const save = '仅保存并保持离线';
  static const connect = '保存并在本次启用';
  static const confirm = '允许本次联网';
  static const consent = '允许发送到这个调试代理？';
  static const active = '调试代理已开启';
  static const stop = '停用本次调试代理';
  static const clear = '清除本机调试配置';
  static const remove = '清除调试配置？';
  static const removeInfo = '关闭本次调试连接，移除设备上保存的调试地址、口令和旧版调试密钥。账号、书架和生词本都会保留。';
  static String disclosure(String destination) =>
      '$destination\n\n请仅使用可信代理和测试文本。点词、停留预取、翻译、导读和英文识字清洗可能发送原句、选段、上下文、书名及随机安装标识。'
      '可随时在隐私设置里停用。重启后需重新授权。';
  static const sampleHint = '仅供预览。切换主题、收藏或标记不会改变实际设置和学习记录。';
  static const sampleWord = 'ubiquitous';
  static const sampleMeaning = '无所不在的，普遍存在的';
  static const sampleUsage =
      'Once rare, these small sensors are now ubiquitous.';
  static const sampleSaved = '已加入生词本，点按撤销';
}
