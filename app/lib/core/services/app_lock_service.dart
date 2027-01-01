import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/form_helpers.dart';

const _kAppLockPinKey = 'hisabkitab_app_lock_pin';

final appLockProvider = StateNotifierProvider<AppLockNotifier, AppLockState>(
  (ref) => AppLockNotifier(),
);

class AppLockState {
  const AppLockState({
    required this.pin,
    required this.isLocked,
    required this.loaded,
  });

  final String? pin;
  final bool isLocked;
  final bool loaded;

  bool get isEnabled => pin != null && pin!.length == 4;

  AppLockState copyWith({
    String? pin,
    bool clearPin = false,
    bool? isLocked,
    bool? loaded,
  }) {
    return AppLockState(
      pin: clearPin ? null : (pin ?? this.pin),
      isLocked: isLocked ?? this.isLocked,
      loaded: loaded ?? this.loaded,
    );
  }
}

class AppLockNotifier extends StateNotifier<AppLockState> {
  AppLockNotifier()
      : super(const AppLockState(pin: null, isLocked: false, loaded: false)) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_kAppLockPinKey);
    final hasPin = saved != null && saved.length == 4;
    state = AppLockState(
      pin: hasPin ? saved : null,
      isLocked: hasPin,
      loaded: true,
    );
  }

  Future<void> setPin(String pin) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kAppLockPinKey, pin);
    state = AppLockState(pin: pin, isLocked: false, loaded: true);
  }

  Future<void> disablePin() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kAppLockPinKey);
    state = const AppLockState(pin: null, isLocked: false, loaded: true);
  }

  bool unlock(String input) {
    if (state.pin == input) {
      HapticFeedback.lightImpact();
      state = state.copyWith(isLocked: false);
      return true;
    }
    HapticFeedback.heavyImpact();
    return false;
  }

  void lockNow() {
    if (state.isEnabled) {
      state = state.copyWith(isLocked: true);
    }
  }
}

/// Full-screen 4-digit PIN lock overlay shown when App Lock is enabled.
class AppLockGate extends ConsumerStatefulWidget {
  const AppLockGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate> {
  final _pinCtrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _pinCtrl.dispose();
    super.dispose();
  }

  void _tryUnlock() {
    final ok = ref.read(appLockProvider.notifier).unlock(_pinCtrl.text.trim());
    if (!ok) {
      setState(() {
        _error = 'Incorrect PIN. Please try again.';
        _pinCtrl.clear();
      });
    } else {
      setState(() {
        _error = null;
        _pinCtrl.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final lock = ref.watch(appLockProvider);
    if (!lock.loaded || !lock.isLocked) {
      return widget.child;
    }

    return Navigator(
      onGenerateRoute: (_) => MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                        radius: 32,
                        backgroundColor: Theme.of(context)
                            .colorScheme
                            .primary
                            .withValues(alpha: 0.14),
                        child: Icon(
                          Icons.lock_outline,
                          size: 32,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'HisabKitab Locked',
                        style: Theme.of(context)
                            .textTheme
                            .titleLarge
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Enter your 4-digit PIN to continue',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 20),
                      TextField(
                        controller: _pinCtrl,
                        obscureText: true,
                        maxLength: 4,
                        autofocus: true,
                        textAlign: TextAlign.center,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(
                          fontSize: 24,
                          letterSpacing: 12,
                          fontWeight: FontWeight.w700,
                        ),
                        decoration: InputDecoration(
                          counterText: '',
                          hintText: '••••',
                          errorText: _error,
                        ),
                        onChanged: (v) {
                          if (v.length == 4) _tryUnlock();
                        },
                        onSubmitted: (_) => _tryUnlock(),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _tryUnlock,
                          child: const Text('Unlock'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> showAppLockSettingsDialog(
  BuildContext context,
  WidgetRef ref,
) async {
  final current = ref.read(appLockProvider);
  final pinCtrl = TextEditingController();
  final formKey = GlobalKey<FormState>();

  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('App Lock (4-Digit PIN)'),
      content: Form(
        key: formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              current.isEnabled
                  ? 'App Lock is currently ON. Enter a new PIN to change it, or tap Disable.'
                  : 'Set a 4-digit PIN to lock HisabKitab when reopened.',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: pinCtrl,
              obscureText: true,
              maxLength: 4,
              keyboardType: TextInputType.number,
              decoration: requiredInputDecoration(
                current.isEnabled ? 'New 4-Digit PIN' : '4-Digit PIN',
              ),
              validator: (v) {
                final s = v?.trim() ?? '';
                if (s.length != 4 || int.tryParse(s) == null) {
                  return 'Enter exactly 4 digits';
                }
                return null;
              },
            ),
          ],
        ),
      ),
      actions: [
        if (current.isEnabled)
          TextButton(
            onPressed: () async {
              await ref.read(appLockProvider.notifier).disablePin();
              if (ctx.mounted) Navigator.pop(ctx);
              if (context.mounted) {
                showAppSnackBar(context, 'App Lock disabled');
              }
            },
            child: const Text('Disable'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () async {
            if (!(formKey.currentState?.validate() ?? false)) return;
            await ref
                .read(appLockProvider.notifier)
                .setPin(pinCtrl.text.trim());
            if (ctx.mounted) Navigator.pop(ctx);
            if (context.mounted) {
              showAppSnackBar(context, 'App Lock PIN saved');
            }
          },
          child: const Text('Save PIN'),
        ),
      ],
    ),
  );

  Future<void>.delayed(const Duration(milliseconds: 300), () {
    pinCtrl.dispose();
  });
}
