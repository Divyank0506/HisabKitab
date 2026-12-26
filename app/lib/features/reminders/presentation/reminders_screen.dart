import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/reminder_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/form_helpers.dart';

class RemindersScreen extends ConsumerWidget {
  const RemindersScreen({super.key});

  String _formatTime(BuildContext context, TimeOfDay time) {
    return MaterialLocalizations.of(context).formatTimeOfDay(time);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reminders = ref.watch(remindersProvider);
    final accent = ref.watch(accentColorProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reminders'),
        actions: [
          if (!kIsWeb)
            IconButton(
              tooltip: 'Send Test Notification',
              icon: const Icon(Icons.notifications_active_outlined),
              onPressed: () async {
                try {
                  await ReminderService.instance.sendTestNotification();
                  if (context.mounted) {
                    showAppSnackBar(context, 'Test notification sent');
                  }
                } catch (e) {
                  if (context.mounted) {
                    showAppSnackBar(
                      context,
                      friendlyErrorMessage(e),
                      isError: true,
                    );
                  }
                }
              },
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showReminderSheet(context, ref),
        icon: const Icon(Icons.add_alarm_outlined),
        label: const Text('Add Reminder'),
      ),
      body: reminders.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 34,
                      backgroundColor: accent.withValues(alpha: 0.12),
                      child: Icon(
                        Icons.notifications_none_outlined,
                        size: 36,
                        color: accent,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'No reminders set',
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Set a daily or weekly notification to remind you to add your income and expenses.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (kIsWeb) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Note: Scheduled notifications trigger on the Android app.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: AppColors.safekeeping,
                            ),
                      ),
                    ],
                  ],
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              itemCount: reminders.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final rule = reminders[index];
                return Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () =>
                        _showReminderSheet(context, ref, editing: rule),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _formatTime(context, rule.time),
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineSmall
                                      ?.copyWith(
                                        fontWeight: FontWeight.w800,
                                        color: rule.enabled
                                            ? null
                                            : Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant,
                                      ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  rule.title,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
                                if (rule.body.trim().isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    rule.body,
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                                const SizedBox(height: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: accent.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    rule.daysSummary,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: accent,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Switch(
                                value: rule.enabled,
                                onChanged: (v) async {
                                  await ref
                                      .read(remindersProvider.notifier)
                                      .toggleReminder(rule.id, v);
                                },
                              ),
                              IconButton(
                                tooltip: 'Delete',
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 20,
                                  color: AppColors.expense,
                                ),
                                onPressed: () =>
                                    _confirmDelete(context, ref, rule),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    ReminderRule rule,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Reminder?'),
        content: Text('Remove "${rule.title}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.expense,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(remindersProvider.notifier).deleteReminder(rule.id);
      if (context.mounted) {
        showAppSnackBar(context, 'Reminder deleted');
      }
    }
  }

  Future<void> _showReminderSheet(
    BuildContext context,
    WidgetRef ref, {
    ReminderRule? editing,
  }) async {
    final formKey = GlobalKey<FormState>();
    final titleCtrl = TextEditingController(
      text: editing?.title ?? 'Daily Hisab Reminder',
    );
    final bodyCtrl = TextEditingController(
      text: editing?.body ?? 'Add today\'s income and expenses.',
    );
    TimeOfDay selectedTime =
        editing?.time ?? const TimeOfDay(hour: 21, minute: 0);
    final selectedDays = <int>{
      ...(editing?.weekdays ?? const [1, 2, 3, 4, 5, 6, 7]),
    };
    bool saving = false;

    const dayItems = [
      (1, 'Mon'),
      (2, 'Tue'),
      (3, 'Wed'),
      (4, 'Thu'),
      (5, 'Fri'),
      (6, 'Sat'),
      (7, 'Sun'),
    ];

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final formatted =
              MaterialLocalizations.of(ctx).formatTimeOfDay(selectedTime);
          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              4,
              20,
              MediaQuery.viewInsetsOf(ctx).bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      editing == null ? 'New Reminder' : 'Edit Reminder',
                      style: Theme.of(ctx)
                          .textTheme
                          .titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: titleCtrl,
                      decoration: requiredInputDecoration('Title'),
                      validator: (v) => validateRequired(v, 'Title'),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: bodyCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Message (optional)',
                      ),
                    ),
                    const SizedBox(height: 14),
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.access_time_outlined),
                        title: const Text('Reminder Time'),
                        subtitle: Text(
                          formatted,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () async {
                          final picked = await showTimePicker(
                            context: ctx,
                            initialTime: selectedTime,
                          );
                          if (picked != null) {
                            setSheetState(() => selectedTime = picked);
                          }
                        },
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Repeat on Days *',
                      style: Theme.of(ctx)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final d in dayItems)
                          FilterChip(
                            label: Text(d.$2),
                            selected: selectedDays.contains(d.$1),
                            onSelected: (on) {
                              setSheetState(() {
                                if (on) {
                                  selectedDays.add(d.$1);
                                } else {
                                  selectedDays.remove(d.$1);
                                }
                              });
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        ActionChip(
                          label: const Text('Every day'),
                          onPressed: () => setSheetState(() {
                            selectedDays
                              ..clear()
                              ..addAll(const [1, 2, 3, 4, 5, 6, 7]);
                          }),
                        ),
                        ActionChip(
                          label: const Text('Weekdays'),
                          onPressed: () => setSheetState(() {
                            selectedDays
                              ..clear()
                              ..addAll(const [1, 2, 3, 4, 5]);
                          }),
                        ),
                        ActionChip(
                          label: const Text('Weekends'),
                          onPressed: () => setSheetState(() {
                            selectedDays
                              ..clear()
                              ..addAll(const [6, 7]);
                          }),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      height: 48,
                      child: FilledButton(
                        onPressed: saving
                            ? null
                            : () async {
                                if (!(formKey.currentState?.validate() ??
                                    false)) {
                                  return;
                                }
                                if (selectedDays.isEmpty) {
                                  showAppSnackBar(
                                    ctx,
                                    'Select at least one day.',
                                    isError: true,
                                  );
                                  return;
                                }
                                setSheetState(() => saving = true);
                                try {
                                  final notifier =
                                      ref.read(remindersProvider.notifier);
                                  if (editing == null) {
                                    await notifier.addReminder(
                                      title: titleCtrl.text,
                                      body: bodyCtrl.text,
                                      time: selectedTime,
                                      weekdays: selectedDays.toList(),
                                    );
                                  } else {
                                    await notifier.updateReminder(
                                      editing.copyWith(
                                        title: titleCtrl.text.trim(),
                                        body: bodyCtrl.text.trim(),
                                        hour: selectedTime.hour,
                                        minute: selectedTime.minute,
                                        weekdays: selectedDays.toList()..sort(),
                                      ),
                                    );
                                  }
                                  if (ctx.mounted) {
                                    Navigator.pop(ctx);
                                  }
                                  if (context.mounted) {
                                    showAppSnackBar(
                                      context,
                                      editing == null
                                          ? 'Reminder saved'
                                          : 'Reminder updated',
                                    );
                                  }
                                } catch (e) {
                                  setSheetState(() => saving = false);
                                  if (ctx.mounted) {
                                    showAppSnackBar(
                                      ctx,
                                      friendlyErrorMessage(e),
                                      isError: true,
                                    );
                                  }
                                }
                              },
                        child: saving
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                editing == null
                                    ? 'Save Reminder'
                                    : 'Update Reminder',
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );

    Future.delayed(const Duration(milliseconds: 300), () {
      titleCtrl.dispose();
      bodyCtrl.dispose();
    });
  }
}
