import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:intl/intl.dart';

import '../utils/currency_formatter.dart';

/// Updates the Android home screen widget with the latest financial summary.
/// Safe no-op on Web and unsupported platforms.
class HomeWidgetService {
  const HomeWidgetService._();

  static const _androidWidgetName = 'HisabKitabWidgetProvider';
  static String? _lastSignature;

  static Future<void> updateSummary({
    required double netWorth,
    required double cashAndBank,
    required double monthlyIncome,
    required double monthlyExpense,
    bool hideBalances = false,
  }) async {
    if (kIsWeb) return;
    final nw = hideBalances ? '₹••••••' : CurrencyFormatter.format(netWorth);
    final cb = hideBalances ? '₹••••••' : CurrencyFormatter.format(cashAndBank);
    final inc =
        hideBalances ? '₹••••' : CurrencyFormatter.format(monthlyIncome);
    final exp =
        hideBalances ? '₹••••' : CurrencyFormatter.format(monthlyExpense);
    final signature = '$nw|$cb|$inc|$exp';
    if (_lastSignature == signature) return;
    _lastSignature = signature;

    try {
      await Future.wait([
        HomeWidget.saveWidgetData<String>('net_worth', nw),
        HomeWidget.saveWidgetData<String>('cash_bank', cb),
        HomeWidget.saveWidgetData<String>('month_income', inc),
        HomeWidget.saveWidgetData<String>('month_expense', exp),
        HomeWidget.saveWidgetData<String>(
          'updated_at',
          DateFormat('hh:mm a').format(DateTime.now()),
        ),
      ]);
      await HomeWidget.updateWidget(androidName: _androidWidgetName);
    } catch (_) {
      // Widget update is best-effort and must never break app UI
    }
  }
}
