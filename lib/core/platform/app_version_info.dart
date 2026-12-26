import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ai/ai_dev_channel.dart';

const String kFallbackAppVersion = String.fromEnvironment(
  'LINGFER_BUILD_NAME',
  defaultValue: '2.7.1',
);

const String kFallbackAppBuildNumber = String.fromEnvironment(
  'LINGFER_BUILD_NUMBER',
  defaultValue: '45',
);

const String kCompiledGitSha = String.fromEnvironment('LINGFER_GIT_SHA');
const bool kShowBuildRevision =
    kEnableDevAiChannel || bool.fromEnvironment('LINGFER_INTERNAL_BUILD');

/// Formats the Settings version badge (`P4 · 同一提交出包`):
/// - Production release: `v2.7.1 (45)`
/// - Internal candidate (`showCommitSha && gitSha.isNotEmpty`): `v2.7.1 (45) · 85352a8`
String formatAppVersionBadge({
  required String version,
  required String buildNumber,
  String gitSha = '',
  bool showCommitSha = false,
}) {
  final cleanVersion = version.trim().isEmpty
      ? kFallbackAppVersion
      : version.trim();
  final normalizedVersion = cleanVersion.startsWith('v')
      ? cleanVersion.substring(1)
      : cleanVersion;
  final cleanBuild = buildNumber.trim();
  final base = cleanBuild.isEmpty
      ? 'v$normalizedVersion'
      : 'v$normalizedVersion ($cleanBuild)';

  if (!showCommitSha) return base;
  final trimmedSha = gitSha.trim();
  if (trimmedSha.isEmpty) return base;
  final shortSha = trimmedSha.length > 7
      ? trimmedSha.substring(0, 7)
      : trimmedSha;
  return '$base · $shortSha';
}

String fallbackAppVersionLabel({
  bool showCommitSha = kShowBuildRevision,
  String gitSha = kCompiledGitSha,
}) {
  return formatAppVersionBadge(
    version: kFallbackAppVersion,
    buildNumber: kFallbackAppBuildNumber,
    gitSha: gitSha,
    showCommitSha: showCommitSha,
  );
}

class AppVersionInfo {
  const AppVersionInfo({required this.version, required this.buildNumber});

  final String version;
  final String buildNumber;

  String displayBadge({
    bool showCommitSha = kShowBuildRevision,
    String gitSha = kCompiledGitSha,
  }) {
    return formatAppVersionBadge(
      version: version,
      buildNumber: buildNumber,
      gitSha: gitSha,
      showCommitSha: showCommitSha,
    );
  }
}

class AppMetadataClient {
  const AppMetadataClient({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('lingfer/app_metadata');

  final MethodChannel _channel;

  Future<AppVersionInfo> loadVersionInfo() async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'getVersionInfo',
      );
      final version = (raw?['version'] as String? ?? '').trim();
      final buildNumber = (raw?['buildNumber']?.toString() ?? '').trim();
      if (version.isNotEmpty) {
        return AppVersionInfo(
          version: version,
          buildNumber: buildNumber.isNotEmpty
              ? buildNumber
              : kFallbackAppBuildNumber,
        );
      }
    } catch (_) {
      // Fallback to compile-time version metadata in headless widget/unit tests.
    }
    return const AppVersionInfo(
      version: kFallbackAppVersion,
      buildNumber: kFallbackAppBuildNumber,
    );
  }
}

final appMetadataClientProvider = Provider<AppMetadataClient>(
  (_) => const AppMetadataClient(),
);

final appVersionInfoProvider = FutureProvider<AppVersionInfo>(
  (ref) => ref.watch(appMetadataClientProvider).loadVersionInfo(),
);
