import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/ai/ai_client.dart';
import '../../../shared/widgets/widgets.dart';
import '../../learning_sync/domain/learning_scope.dart';

/// Inspectable privacy processing scope & deletion instructions sheet (`R3`).
/// Accurately covers local storage, automatic scroll-stop contextual prefetch &
/// Parallel-mode translation, manual lookup/guide/OCR cleanup, and deletion paths.
class SettingsPrivacySheet extends ConsumerWidget {
  const SettingsPrivacySheet({super.key});

  /// Use the same disclosure and explicit session switch from the reader.
  /// Visiting or dismissing the sheet never enables network access.
  static Future<void> showForReading(BuildContext context) =>
      LingferBottomSheetShell.show<void>(
        context: context,
        builder: (_) => const SettingsPrivacySheet(),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ai = ref.watch(aiClientProvider);
    final palette = LingferAppTheme.paletteOf(context);

    return LingferBottomSheetShell(
      title: LingferStrings.privacyDetailSheetTitle,
      maxHeightFactor: 0.84,
      child: SingleChildScrollView(
        child: Container(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
            border: Border.all(color: palette.divider),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _PrivacyScopeSection(
                icon: CupertinoIcons.device_phone_portrait,
                title: LingferStrings.privacyScopeLocalTitle,
                description: LingferStrings.privacyScopeLocalDesc,
                palette: palette,
              ),
              Container(height: 1, color: palette.divider),
              if (ref.watch(learningPilotProvider)) ...[
                _PrivacyScopeSection(
                  icon: CupertinoIcons.cloud,
                  title: '学习同步（试用，默认关闭）',
                  description:
                      '登录后需要另行确认，才会向账号服务发送已收藏或标为认识的词、状态、学习日汇总和复习进度。例句与句中义、阅读位置指纹可分开选择。原书和 AI 缓存不上传。可在学习同步中暂停、导出或删除云端副本。删号后会撤销会话并清除关联的云端学习记录。恢复旧快照时会核对独立的删除记录。',
                  palette: palette,
                ),
                Container(height: 1, color: palette.divider),
              ],
              _PrivacyScopeSection(
                icon: CupertinoIcons.arrow_2_circlepath,
                title: LingferStrings.privacyScopeAutoAiTitle,
                description: LingferStrings.privacyScopeAutoAiDesc,
                palette: palette,
              ),
              Container(height: 1, color: palette.divider),
              _PrivacyScopeSection(
                icon: CupertinoIcons.hand_point_right,
                title: LingferStrings.privacyScopeManualAiTitle,
                description: LingferStrings.privacyScopeManualAiDesc,
                palette: palette,
              ),
              Container(height: 1, color: palette.divider),
              if (ai.canEnableAliyun) ...[
                _PrivacyScopeSection(
                  icon: CupertinoIcons.cloud,
                  title: '在线释义与导读（默认关闭）',
                  description:
                      '开启后，语渡会通过阿里云将上述文本交给 DeepSeek 处理。'
                      '导读和翻译还可能使用书名、开篇内容、章节、图注、术语和相邻段落。'
                      '中转服务会用随机安装标识及 IP 地址限制调用量。请勿发送敏感内容。'
                      'AI 生成的内容可能有误。关闭后停止新请求，已发送的内容无法撤回。'
                      '重新启动应用后需再次开启。',
                  palette: palette,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '本次使用期间同意并开启',
                          style: TextStyle(color: palette.ink),
                        ),
                      ),
                      StatefulBuilder(
                        builder: (_, setState) => CupertinoSwitch(
                          key: const Key('allow_aliyun_ai'),
                          value: ai.aliyunAllowed,
                          onChanged: (value) =>
                              setState(() => ai.allowAliyunForSession(value)),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(height: 1, color: palette.divider),
              ],
              _PrivacyScopeSection(
                icon: CupertinoIcons.trash,
                title: LingferStrings.privacyScopeDeleteTitle,
                description: LingferStrings.privacyScopeDeleteDesc,
                palette: palette,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PrivacyScopeSection extends StatelessWidget {
  const _PrivacyScopeSection({
    required this.icon,
    required this.title,
    required this.description,
    required this.palette,
  });

  final IconData icon;
  final String title;
  final String description;
  final LingferPalette palette;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(LingferTokens.space16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 18, color: palette.brand),
          ),
          const SizedBox(width: LingferTokens.space12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: TextStyle(
                    color: palette.ink,
                    fontSize: LingferTokens.fontSizeCaption + 2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: LingferTokens.space4),
                Text(
                  description,
                  style: TextStyle(
                    color: palette.inkSecondary,
                    fontSize: LingferTokens.fontSizeCaption,
                    height: 1.48,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
