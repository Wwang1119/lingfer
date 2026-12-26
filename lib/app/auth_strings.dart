abstract final class LingferAuthStrings {
  static const returnToAccount = '‹ 返回';
  static const changed = '登录状态已变化，请重新打开账号管理。';
  static const manage = '轻触管理账号与本机资料';
  static const cloudWithPilot = '登录使用邮箱与会话。只有另行开启同步，才会保存所选学习记录。';
  static const localProfile = '原书保存在本机账号书架。可以在学习同步中导出学习记录、暂停同步或删除云端副本。';
  static const profileSignOut =
      '退出会停止同步并返回游客书架。未上传的修改保留在本机账号内，用同一账号登录后可再次确认同步。';
  static const eraseWithPilot = '服务端会清除邮箱绑定和所有云端学习记录，撤销全部会话。重新注册无法恢复原账号。';
  static const eraseLocalTitle = '本机账号书架将无法再访问';
  static const eraseLocalNote =
      '游客资料不变。当前账号的本机书架将被隔离，注销后无法再打开。请先导出需要保留的记录，并确认已另存原书。';
  static const exportFirst = '先查看或导出学习记录';
  static const logoutFailed = '暂时无法退出，请重试。';
  static const cleanupPending = '本次登录已结束，设备未确认清除凭据。请解锁后重新打开应用。';
  static const closeNotice = '关闭提示';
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
