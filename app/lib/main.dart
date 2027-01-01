import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config/supabase_config.dart';
import 'core/router/app_router.dart';
import 'core/services/app_lock_service.dart';
import 'core/services/reminder_service.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/data/auth_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await ReminderService.instance.init();
  } catch (e) {
    debugPrint('ReminderService init skipped: $e');
  }

  if (SupabaseConfig.isConfigured) {
    await Supabase.initialize(
      url: SupabaseConfig.url,
      anonKey: SupabaseConfig.anonKey,
    );
  }

  final container = ProviderContainer();
  try {
    await restoreThemePreferences(container);
  } catch (e) {
    debugPrint('Theme restore skipped: $e');
  }
  try {
    await container.read(authSessionProvider.notifier).restoreSession();
  } catch (e) {
    debugPrint('Session restore skipped: $e');
  }

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const MoneyManagerApp(),
    ),
  );
}

class MoneyManagerApp extends ConsumerWidget {
  const MoneyManagerApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);
    final accentColor = ref.watch(accentColorProvider);

    return MaterialApp.router(
      title: 'HisabKitab',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(accentColor),
      darkTheme: AppTheme.dark(accentColor),
      themeMode: themeMode,
      routerConfig: router,
      builder: (_, child) => AppLockGate(child: child ?? const SizedBox()),
    );
  }
}
