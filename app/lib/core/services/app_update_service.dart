import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/supabase_config.dart';
import '../utils/form_helpers.dart';

/// Keep this synced with `version:` in `pubspec.yaml`.
const String kAppVersion = '1.0.5';

class AppUpdateInfo {
  const AppUpdateInfo({
    required this.latestVersion,
    required this.apkUrl,
    required this.releaseNotes,
  });

  final String latestVersion;
  final String apkUrl;
  final String releaseNotes;

  bool get hasUpdate => _isNewerVersion(latestVersion, kAppVersion);

  static bool _isNewerVersion(String latest, String current) {
    final l = latest.split('+').first.split('.').map((p) => int.tryParse(p) ?? 0).toList();
    final c = current.split('+').first.split('.').map((p) => int.tryParse(p) ?? 0).toList();
    for (var i = 0; i < 3; i++) {
      final lv = i < l.length ? l[i] : 0;
      final cv = i < c.length ? c[i] : 0;
      if (lv > cv) return true;
      if (lv < cv) return false;
    }
    return false;
  }
}

class AppUpdateService {
  const AppUpdateService._();

  static Future<AppUpdateInfo?> fetchLatest() async {
    if (!SupabaseConfig.isConfigured || SupabaseConfig.demoMode) return null;
    final rows = await Supabase.instance.client.rpc<List<dynamic>>(
      'PR_SEC_GlobalConfig_SelectAppUpdate',
    );
    final map = <String, String>{};
    for (final row in rows) {
      final r = row as Map<String, dynamic>;
      final k = r['ConfigKey'] as String?;
      final v = r['ConfigValue'] as String?;
      if (k != null && v != null) map[k] = v.trim();
    }
    final latest = map['app_latest_version'] ?? kAppVersion;
    final url = map['app_apk_url'] ?? '';
    final notes = map['app_release_notes'] ?? '';
    return AppUpdateInfo(
      latestVersion: latest,
      apkUrl: url,
      releaseNotes: notes,
    );
  }

  static Future<void> checkAndShowDialog(BuildContext context) async {
    try {
      final info = await fetchLatest();
      if (!context.mounted) return;
      if (info == null) {
        showAppSnackBar(context, 'Update check is unavailable in Demo Mode.');
        return;
      }

      if (!info.hasUpdate) {
        showAppSnackBar(
          context,
          'You are on the latest version (v$kAppVersion).',
        );
        return;
      }

      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Update Available • v${info.latestVersion}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Installed: v$kAppVersion  →  Latest: v${info.latestVersion}',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              if (info.releaseNotes.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(info.releaseNotes),
              ],
              if (info.apkUrl.isEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Download link is not set yet in Supabase.',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Later'),
            ),
            if (info.apkUrl.isNotEmpty)
              FilledButton.icon(
                icon: const Icon(Icons.download_outlined, size: 18),
                label: const Text('Update Now'),
                onPressed: () async {
                  final uri = Uri.tryParse(info.apkUrl);
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (uri != null) {
                    final opened = await launchUrl(
                      uri,
                      mode: LaunchMode.externalApplication,
                    );
                    if (!opened && context.mounted) {
                      showAppSnackBar(
                        context,
                        'Could not open download link.',
                        isError: true,
                      );
                    }
                  }
                },
              ),
          ],
        ),
      );
    } catch (e) {
      if (context.mounted) {
        showAppSnackBar(context, friendlyErrorMessage(e), isError: true);
      }
    }
  }
}
