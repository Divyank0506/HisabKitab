import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

const _kRemindersKey = 'hisabkitab_reminders_v1';
const _kChannelId = 'hisabkitab_reminders';
const _kChannelName = 'HisabKitab Reminders';
const _kChannelDesc = 'Daily and weekly reminders to record your entries';

/// Day numbers follow Dart [DateTime] convention: 1 = Mon .. 7 = Sun.
class ReminderRule {
  const ReminderRule({
    required this.id,
    required this.title,
    required this.body,
    required this.hour,
    required this.minute,
    required this.weekdays,
    required this.enabled,
  });

  final int id;
  final String title;
  final String body;
  final int hour;
  final int minute;
  final List<int> weekdays;
  final bool enabled;

  TimeOfDay get time => TimeOfDay(hour: hour, minute: minute);

  ReminderRule copyWith({
    String? title,
    String? body,
    int? hour,
    int? minute,
    List<int>? weekdays,
    bool? enabled,
  }) {
    return ReminderRule(
      id: id,
      title: title ?? this.title,
      body: body ?? this.body,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      weekdays: weekdays ?? this.weekdays,
      enabled: enabled ?? this.enabled,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'body': body,
        'hour': hour,
        'minute': minute,
        'weekdays': weekdays,
        'enabled': enabled,
      };

  factory ReminderRule.fromJson(Map<String, dynamic> json) {
    final days = (json['weekdays'] as List<dynamic>?)
            ?.map((e) => (e as num).toInt())
            .where((d) => d >= 1 && d <= 7)
            .toList() ??
        [1, 2, 3, 4, 5, 6, 7];
    return ReminderRule(
      id: (json['id'] as num).toInt(),
      title: (json['title'] as String?) ?? 'Daily Hisab Reminder',
      body: (json['body'] as String?) ?? 'Add today\'s income and expenses.',
      hour: (json['hour'] as num).toInt(),
      minute: (json['minute'] as num).toInt(),
      weekdays: days.isEmpty ? [1, 2, 3, 4, 5, 6, 7] : days,
      enabled: (json['enabled'] as bool?) ?? true,
    );
  }

  String get daysSummary {
    final sorted = [...weekdays]..sort();
    if (sorted.length == 7) return 'Every day';
    if (listEquals(sorted, const [1, 2, 3, 4, 5])) return 'Weekdays';
    if (listEquals(sorted, const [6, 7])) return 'Weekends';
    const labels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return sorted.map((d) => labels[d - 1]).join(', ');
  }
}

class ReminderService {
  ReminderService._();
  static final ReminderService instance = ReminderService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  Future<void> init() async {
    if (kIsWeb || _initialized) return;
    tzdata.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
    } catch (_) {
      tz.setLocalLocation(tz.UTC);
    }

    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const settings = InitializationSettings(android: androidSettings);
    await _plugin.initialize(settings);
    _initialized = true;
  }

  Future<bool> requestPermission() async {
    if (kIsWeb) return false;
    await init();
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return true;
    final granted = await android.requestNotificationsPermission();
    return granted ?? true;
  }

  NotificationDetails _details() {
    return const NotificationDetails(
      android: AndroidNotificationDetails(
        _kChannelId,
        _kChannelName,
        channelDescription: _kChannelDesc,
        importance: Importance.high,
        priority: Priority.high,
        icon: '@mipmap/ic_launcher',
      ),
    );
  }

  /// Generates a stable, unique notification ID per reminder + weekday.
  int _notifId(int ruleId, int weekday) => ruleId * 10 + weekday;

  Future<void> cancelRule(int ruleId) async {
    if (kIsWeb) return;
    await init();
    for (var day = 1; day <= 7; day++) {
      await _plugin.cancel(_notifId(ruleId, day));
    }
  }

  Future<void> scheduleRule(ReminderRule rule) async {
    if (kIsWeb) return;
    await init();
    await cancelRule(rule.id);
    if (!rule.enabled) return;

    final bodyText = rule.body.trim().isEmpty
        ? 'Time to record your income and expenses.'
        : rule.body.trim();

    for (final day in rule.weekdays) {
      final scheduled = _nextInstanceOfWeekdayTime(
        weekday: day,
        hour: rule.hour,
        minute: rule.minute,
      );
      await _plugin.zonedSchedule(
        _notifId(rule.id, day),
        rule.title,
        bodyText,
        scheduled,
        _details(),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      );
    }
  }

  tz.TZDateTime _nextInstanceOfWeekdayTime({
    required int weekday,
    required int hour,
    required int minute,
  }) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    while (scheduled.weekday != weekday || !scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }

  Future<void> sendTestNotification() async {
    if (kIsWeb) return;
    await init();
    await requestPermission();
    await _plugin.show(
      999999,
      'HisabKitab Reminder',
      'Notifications are working! You will be reminded at your set time.',
      _details(),
    );
  }
}

final remindersProvider =
    StateNotifierProvider<RemindersNotifier, List<ReminderRule>>(
  (ref) => RemindersNotifier(),
);

class RemindersNotifier extends StateNotifier<List<ReminderRule>> {
  RemindersNotifier() : super(const []) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kRemindersKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = (jsonDecode(raw) as List<dynamic>)
          .map((e) => ReminderRule.fromJson(e as Map<String, dynamic>))
          .toList();
      state = decoded;
    } catch (_) {
      state = const [];
    }
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kRemindersKey,
      jsonEncode(state.map((e) => e.toJson()).toList()),
    );
  }

  int _nextId() {
    if (state.isEmpty) return 1;
    final maxId =
        state.map((r) => r.id).reduce((a, b) => a > b ? a : b);
    return maxId + 1;
  }

  Future<void> addReminder({
    required String title,
    required String body,
    required TimeOfDay time,
    required List<int> weekdays,
  }) async {
    await ReminderService.instance.requestPermission();
    final rule = ReminderRule(
      id: _nextId(),
      title: title.trim(),
      body: body.trim(),
      hour: time.hour,
      minute: time.minute,
      weekdays: [...weekdays]..sort(),
      enabled: true,
    );
    state = [...state, rule];
    await _persist();
    await ReminderService.instance.scheduleRule(rule);
  }

  Future<void> updateReminder(ReminderRule updated) async {
    if (updated.enabled) {
      await ReminderService.instance.requestPermission();
    }
    state = [
      for (final r in state) r.id == updated.id ? updated : r,
    ];
    await _persist();
    await ReminderService.instance.scheduleRule(updated);
  }

  Future<void> toggleReminder(int id, bool enabled) async {
    final current = state.firstWhere((r) => r.id == id);
    await updateReminder(current.copyWith(enabled: enabled));
  }

  Future<void> deleteReminder(int id) async {
    state = state.where((r) => r.id != id).toList();
    await _persist();
    await ReminderService.instance.cancelRule(id);
  }
}
