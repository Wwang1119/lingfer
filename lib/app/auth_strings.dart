abstract final class LingferAuthStrings {
  static const invalidAddress = '请输入格式正确的邮箱地址';
  static const unavailable = '无法连接账号服务，请检查网络后重试';
  static const clearAddress = '清空邮箱';
  static const ambiguous = '请只粘贴一组 6 位验证码。';
  static const enterCode = '输入 6 位邮箱验证码';
  static const expired = '验证码已失效，请重新发送';
  static const addressShort = '常用邮箱';
  static String waitForCode(int seconds) => '$seconds 秒后可重新获取';
  static String waitToVerify(int seconds) => '$seconds 秒后可重试';
  static String validity(int seconds) {
    if (seconds < 60) return '剩余 $seconds 秒';
    final minutes = (seconds / 60).ceil();
    return seconds % 60 == 0 ? '剩余 $minutes 分钟' : '剩余约 $minutes 分钟';
  }
}
