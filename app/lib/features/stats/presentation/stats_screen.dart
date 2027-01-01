import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/form_helpers.dart';
import '../../../core/widgets/app_filter_chips.dart';
import '../../../core/widgets/app_shimmer.dart';
import '../../accounts/data/accounts_repository.dart';
import '../../investments/data/investments_repository.dart';
import '../../person_ledger/data/person_ledger_repository.dart';
import '../../transactions/data/transactions_repository.dart';
import '../../trips/data/trips_repository.dart';

enum _StatsRange {
  thisMonth('1M'),
  threeMonths('3M'),
  sixMonths('6M'),
  thisYear('1Y'),
  all('All');

  const _StatsRange(this.label);
  final String label;
}

const _chartPalette = <Color>[
  Color(0xFF0F766E),
  Color(0xFF2563EB),
  Color(0xFFD97706),
  Color(0xFFDC2626),
  Color(0xFF7C3AED),
  Color(0xFF0891B2),
  Color(0xFF65A30D),
  Color(0xFFDB2777),
];

class StatsScreen extends ConsumerStatefulWidget {
  const StatsScreen({super.key});

  @override
  ConsumerState<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends ConsumerState<StatsScreen> {
  _StatsRange _range = _StatsRange.thisMonth;

  Future<void> _refresh() async {
    ref.invalidate(accountsProvider);
    ref.invalidate(transactionsProvider);
    ref.invalidate(categoriesProvider);
    ref.invalidate(investmentSummariesProvider);
    ref.invalidate(personLedgersProvider);
    ref.invalidate(tripsProvider);
  }

  DateTime? _rangeStart() {
    final now = DateTime.now();
    switch (_range) {
      case _StatsRange.thisMonth:
        return DateTime(now.year, now.month);
      case _StatsRange.threeMonths:
        return DateTime(now.year, now.month - 2);
      case _StatsRange.sixMonths:
        return DateTime(now.year, now.month - 5);
      case _StatsRange.thisYear:
        return DateTime(now.year);
      case _StatsRange.all:
        return null;
    }
  }

  String _fmt(double v, bool hidden) =>
      hidden ? '₹••••••' : CurrencyFormatter.format(v);

  String _fmtCompact(double v, bool hidden) {
    if (hidden) return '••••';
    if (v.abs() >= 100000) return '₹${(v / 100000).toStringAsFixed(1)}L';
    if (v.abs() >= 1000) return '₹${(v / 1000).toStringAsFixed(1)}k';
    return '₹${v.toStringAsFixed(0)}';
  }

  @override
  Widget build(BuildContext context) {
    final accountsAsync = ref.watch(accountsProvider);
    final transactionsAsync = ref.watch(transactionsProvider);
    final portfolioAsync = ref.watch(investmentSummariesProvider);
    final ledgersAsync = ref.watch(personLedgersProvider);

    final isInitialLoading =
        (accountsAsync.isLoading && !accountsAsync.hasValue) ||
        (transactionsAsync.isLoading && !transactionsAsync.hasValue) ||
        (portfolioAsync.isLoading && !portfolioAsync.hasValue) ||
        (ledgersAsync.isLoading && !ledgersAsync.hasValue);

    final accounts = accountsAsync.valueOrNull ?? const [];
    final transactions = transactionsAsync.valueOrNull ?? const [];
    final categories = ref.watch(categoriesProvider).valueOrNull ?? const [];
    final portfolio = portfolioAsync.valueOrNull ?? const [];
    final ledgers = ledgersAsync.valueOrNull ?? const [];
    final trips = ref.watch(tripsProvider).valueOrNull ?? const [];
    final hidden = ref.watch(hideBalancesProvider);
    final accent = ref.watch(accentColorProvider);

    final catMap = {for (final c in categories) c.id: c.name};
    final start = _rangeStart();
    final filteredTx = start == null
        ? transactions
        : transactions.where((t) => !t.occurredAt.isBefore(start)).toList();

    final rangeIncome = filteredTx
        .where((t) => t.kind == 'income')
        .fold<double>(0, (s, t) => s + t.amount);
    final rangeExpense = filteredTx
        .where((t) => t.kind == 'expense')
        .fold<double>(0, (s, t) => s + t.amount);
    final netSavings = rangeIncome - rangeExpense;
    final savingsRate =
        rangeIncome > 0 ? ((netSavings / rangeIncome) * 100) : 0.0;

    final totalCash = accounts.fold<double>(0, (s, a) => s + a.balance);
    final totalInvCurrent =
        portfolio.fold<double>(0, (s, p) => s + p.currentValue);
    final totalInvInvested =
        portfolio.fold<double>(0, (s, p) => s + p.investedCostBasis);
    final totalHolding = ledgers
        .where((l) => l.isHoldingForThem && l.status != 'settled')
        .fold<double>(0, (s, l) => s + l.remainingAmount);
    final totalLent = ledgers
        .where((l) => !l.isHoldingForThem && l.status != 'settled')
        .fold<double>(0, (s, l) => s + l.remainingAmount);
    final netWorth = totalCash + totalInvCurrent + totalLent - totalHolding;

    // This month vs last month comparison
    final now = DateTime.now();
    final thisMonthStart = DateTime(now.year, now.month);
    final lastMonthStart = DateTime(now.year, now.month - 1);
    final thisMonthIncome = transactions
        .where((t) =>
            t.kind == 'income' && !t.occurredAt.isBefore(thisMonthStart))
        .fold<double>(0, (s, t) => s + t.amount);
    final lastMonthIncome = transactions
        .where((t) =>
            t.kind == 'income' &&
            !t.occurredAt.isBefore(lastMonthStart) &&
            t.occurredAt.isBefore(thisMonthStart))
        .fold<double>(0, (s, t) => s + t.amount);
    final thisMonthExpense = transactions
        .where((t) =>
            t.kind == 'expense' && !t.occurredAt.isBefore(thisMonthStart))
        .fold<double>(0, (s, t) => s + t.amount);
    final lastMonthExpense = transactions
        .where((t) =>
            t.kind == 'expense' &&
            !t.occurredAt.isBefore(lastMonthStart) &&
            t.occurredAt.isBefore(thisMonthStart))
        .fold<double>(0, (s, t) => s + t.amount);

    // 6-month trend bars
    final monthlyBars = <_MonthBar>[];
    for (var i = 5; i >= 0; i--) {
      final m = DateTime(now.year, now.month - i);
      final nextM = DateTime(m.year, m.month + 1);
      final inc = transactions
          .where((t) =>
              t.kind == 'income' &&
              !t.occurredAt.isBefore(m) &&
              t.occurredAt.isBefore(nextM))
          .fold<double>(0, (s, t) => s + t.amount);
      final exp = transactions
          .where((t) =>
              t.kind == 'expense' &&
              !t.occurredAt.isBefore(m) &&
              t.occurredAt.isBefore(nextM))
          .fold<double>(0, (s, t) => s + t.amount);
      monthlyBars.add(
        _MonthBar(label: DateFormat('MMM').format(m), income: inc, expense: exp),
      );
    }

    // Category breakdowns
    final expByCat = <String, double>{};
    final incByCat = <String, double>{};
    for (final tx in filteredTx) {
      final name = catMap[tx.categoryId] ?? 'Other';
      if (tx.kind == 'expense') {
        expByCat[name] = (expByCat[name] ?? 0) + tx.amount;
      } else if (tx.kind == 'income') {
        incByCat[name] = (incByCat[name] ?? 0) + tx.amount;
      }
    }
    final topExp = expByCat.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final topInc = incByCat.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    // Investment allocation by type
    final invTypes = <String, ({double invested, double current})>{};
    for (final item in portfolio) {
      final key = item.investment.assetType;
      final prev = invTypes[key] ?? (invested: 0.0, current: 0.0);
      invTypes[key] = (
        invested: prev.invested + item.investedCostBasis,
        current: prev.current + item.currentValue,
      );
    }

    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        title: const Text('Statistics'),
        actions: [
          IconButton(
            tooltip: 'Copy Monthly Report',
            icon: const Icon(Icons.share_outlined),
            onPressed: () async {
              final buffer = StringBuffer()
                ..writeln('HisabKitab Summary (${_range.label})')
                ..writeln('----------------------------')
                ..writeln('Income     : ${CurrencyFormatter.format(rangeIncome)}')
                ..writeln('Expense    : ${CurrencyFormatter.format(rangeExpense)}')
                ..writeln('Net Savings: ${CurrencyFormatter.format(netSavings)} (${savingsRate.toStringAsFixed(1)}%)')
                ..writeln('Net Worth  : ${CurrencyFormatter.format(netWorth)}')
                ..writeln('Cash & Bank: ${CurrencyFormatter.format(totalCash)}')
                ..writeln('Investments: ${CurrencyFormatter.format(totalInvCurrent)}')
                ..writeln('To Pay     : ${CurrencyFormatter.format(totalHolding)}')
                ..writeln('To Receive : ${CurrencyFormatter.format(totalLent)}');
              if (topExp.isNotEmpty) {
                buffer.writeln('\nTop Expenses:');
                for (final e in topExp.take(5)) {
                  buffer.writeln(
                    '- ${e.key}: ${CurrencyFormatter.format(e.value)}',
                  );
                }
              }
              await Clipboard.setData(ClipboardData(text: buffer.toString()));
              if (context.mounted) {
                showAppSnackBar(
                  context,
                  'Report copied! Paste in WhatsApp / Email / Notes.',
                );
              }
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: isInitialLoading
            ? ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: const [AppStatsSkeleton()],
              )
            : AppFadeSlideIn(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
            // Range selector
            AppFilterChips<_StatsRange>(
              padding: EdgeInsets.zero,
              selected: _range,
              onSelected: (v) => setState(() => _range = v),
              options: [
                for (final r in _StatsRange.values)
                  AppFilterChipOption(value: r, label: r.label),
              ],
            ),
            const SizedBox(height: 16),

            // 2x2 KPI Summary
            Row(
              children: [
                Expanded(
                  child: _KpiTile(
                    label: 'Income',
                    value: _fmt(rangeIncome, hidden),
                    color: AppColors.income,
                    icon: Icons.south_west,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _KpiTile(
                    label: 'Expense',
                    value: _fmt(rangeExpense, hidden),
                    color: AppColors.expense,
                    icon: Icons.north_east,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _KpiTile(
                    label:
                        'Savings (${savingsRate.toStringAsFixed(1)}%)',
                    value: _fmt(netSavings, hidden),
                    color: netSavings >= 0 ? AppColors.income : AppColors.expense,
                    icon: Icons.savings_outlined,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _KpiTile(
                    label: 'Net Worth',
                    value: _fmt(netWorth, hidden),
                    color: accent,
                    icon: Icons.account_balance_wallet_outlined,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // This Month vs Last Month comparison
            _SectionCard(
              title: 'This Month vs Last Month',
              child: Row(
                children: [
                  Expanded(
                    child: _CompareColumn(
                      label: 'Income',
                      current: thisMonthIncome,
                      previous: lastMonthIncome,
                      hidden: hidden,
                      higherIsBetter: true,
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 64,
                    color: Theme.of(context).dividerColor,
                  ),
                  Expanded(
                    child: _CompareColumn(
                      label: 'Expense',
                      current: thisMonthExpense,
                      previous: lastMonthExpense,
                      hidden: hidden,
                      higherIsBetter: false,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // 6-Month Income vs Expense Bar Chart
            _SectionCard(
              title: 'Income vs Expense (Last 6 Months)',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _LegendDot(color: AppColors.income, label: 'In'),
                  const SizedBox(width: 8),
                  _LegendDot(color: AppColors.expense, label: 'Out'),
                ],
              ),
              child: SizedBox(
                height: 190,
                child: Column(
                  children: [
                    Expanded(
                      child: CustomPaint(
                        size: const Size(double.infinity, double.infinity),
                        painter: _BarChartPainter(
                          bars: monthlyBars,
                          gridColor:
                              Theme.of(context).dividerColor.withValues(alpha: 0.4),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        for (final b in monthlyBars)
                          Expanded(
                            child: Column(
                              children: [
                                Text(
                                  b.label,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
                                Text(
                                  _fmtCompact(b.income - b.expense, hidden),
                                  style: TextStyle(
                                    fontSize: 9,
                                    color: (b.income - b.expense) >= 0
                                        ? AppColors.income
                                        : AppColors.expense,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Expense Breakdown Donut + Ranked Bars
            _SectionCard(
              title: 'Spending by Category',
              child: topExp.isEmpty
                  ? const _EmptyHint('No expenses recorded in this period.')
                  : Column(
                      children: [
                        SizedBox(
                          height: 160,
                          child: Row(
                            children: [
                              SizedBox(
                                width: 140,
                                height: 140,
                                child: CustomPaint(
                                  painter: _DonutChartPainter(
                                    values: [
                                      for (final e in topExp.take(6)) e.value,
                                      if (topExp.length > 6)
                                        topExp
                                            .skip(6)
                                            .fold<double>(0, (s, e) => s + e.value),
                                    ],
                                    colors: _chartPalette,
                                  ),
                                  child: Center(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          'Total',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                                        Text(
                                          _fmtCompact(rangeExpense, hidden),
                                          style: AppTheme.tabularNumber.copyWith(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    for (var i = 0;
                                        i < math.min(5, topExp.length);
                                        i++)
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 3),
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 10,
                                              height: 10,
                                              decoration: BoxDecoration(
                                                color: _chartPalette[
                                                    i % _chartPalette.length],
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Text(
                                                topExp[i].key,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                    fontSize: 12),
                                              ),
                                            ),
                                            Text(
                                              '${rangeExpense > 0 ? (topExp[i].value / rangeExpense * 100).toStringAsFixed(0) : 0}%',
                                              style: AppTheme.tabularNumber
                                                  .copyWith(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 20),
                        for (var i = 0; i < topExp.length; i++)
                          _PercentRow(
                            label: topExp[i].key,
                            amount: _fmt(topExp[i].value, hidden),
                            ratio: rangeExpense > 0
                                ? (topExp[i].value / rangeExpense)
                                : 0,
                            color: _chartPalette[i % _chartPalette.length],
                          ),
                      ],
                    ),
            ),
            const SizedBox(height: 14),

            // Income Sources Breakdown
            _SectionCard(
              title: 'Income Sources',
              child: topInc.isEmpty
                  ? const _EmptyHint('No income recorded in this period.')
                  : Column(
                      children: [
                        for (var i = 0; i < topInc.length; i++)
                          _PercentRow(
                            label: topInc[i].key,
                            amount: _fmt(topInc[i].value, hidden),
                            ratio: rangeIncome > 0
                                ? (topInc[i].value / rangeIncome)
                                : 0,
                            color: AppColors.income,
                          ),
                      ],
                    ),
            ),
            const SizedBox(height: 14),

            // Accounts Comparison
            _SectionCard(
              title: 'Accounts Distribution',
              trailing: Text(
                _fmt(totalCash, hidden),
                style: AppTheme.tabularNumber.copyWith(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              child: accounts.isEmpty
                  ? const _EmptyHint('No accounts added yet.')
                  : Column(
                      children: [
                        for (var i = 0; i < accounts.length; i++)
                          _PercentRow(
                            label: accounts[i].name,
                            amount: _fmt(accounts[i].balance, hidden),
                            ratio: totalCash > 0
                                ? (accounts[i].balance / totalCash)
                                    .clamp(0.0, 1.0)
                                : 0,
                            color: _chartPalette[i % _chartPalette.length],
                          ),
                      ],
                    ),
            ),
            const SizedBox(height: 14),

            // Investment Allocation & P/L Comparison
            _SectionCard(
              title: 'Investments Breakdown',
              trailing: totalInvInvested > 0
                  ? Text(
                      '${(totalInvCurrent - totalInvInvested) >= 0 ? '+' : ''}${(((totalInvCurrent - totalInvInvested) / totalInvInvested) * 100).toStringAsFixed(1)}%',
                      style: AppTheme.tabularNumber.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: (totalInvCurrent - totalInvInvested) >= 0
                            ? AppColors.income
                            : AppColors.expense,
                      ),
                    )
                  : null,
              child: portfolio.isEmpty
                  ? const _EmptyHint('No investments added yet.')
                  : Column(
                      children: [
                        for (final entry in invTypes.entries) ...[
                          _InvestmentCompareRow(
                            label: entry.key == 'stock'
                                ? 'Shares'
                                : (entry.key == 'sip'
                                    ? 'SIP / Mutual Funds'
                                    : (entry.key == 'gold' ? 'Gold' : 'Other')),
                            invested: entry.value.invested,
                            current: entry.value.current,
                            totalPortfolio: totalInvCurrent,
                            hidden: hidden,
                          ),
                          const SizedBox(height: 8),
                        ],
                      ],
                    ),
            ),
            const SizedBox(height: 14),

            // Sachavva Mate, Lending & Trips Overview
            _SectionCard(
              title: 'Ledger & Trips Summary',
              child: Column(
                children: [
                  _SimpleStatRow(
                    label: 'To Pay (Borrowed / Kept)',
                    value: _fmt(totalHolding, hidden),
                    color: AppColors.safekeeping,
                  ),
                  const Divider(height: 16),
                  _SimpleStatRow(
                    label: 'To Receive (Lent)',
                    value: _fmt(totalLent, hidden),
                    color: AppColors.lending,
                  ),
                  const Divider(height: 16),
                  _SimpleStatRow(
                    label: 'Active Trips',
                    value:
                        '${trips.where((t) => t.status == 'active').length} of ${trips.length}',
                    color: AppColors.investment,
                  ),
                ],
              ),
            ),
          ],
        ),
              ),
      ),
    );
  }
}

class _MonthBar {
  const _MonthBar({
    required this.label,
    required this.income,
    required this.expense,
  });

  final String label;
  final double income;
  final double expense;
}

class _BarChartPainter extends CustomPainter {
  const _BarChartPainter({required this.bars, required this.gridColor});

  final List<_MonthBar> bars;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    final maxVal = bars.fold<double>(
      1,
      (m, b) => math.max(m, math.max(b.income, b.expense)),
    );

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = size.height * (i / 3);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final slotW = size.width / bars.length;
    final barW = math.min(14.0, slotW * 0.28);
    final incPaint = Paint()..color = AppColors.income;
    final expPaint = Paint()..color = AppColors.expense;

    for (var i = 0; i < bars.length; i++) {
      final cx = slotW * i + slotW / 2;
      final incH = (bars[i].income / maxVal) * (size.height - 6);
      final expH = (bars[i].expense / maxVal) * (size.height - 6);

      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(cx - barW - 2, size.height - incH, barW, incH),
          const Radius.circular(4),
        ),
        incPaint,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(cx + 2, size.height - expH, barW, expH),
          const Radius.circular(4),
        ),
        expPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BarChartPainter oldDelegate) =>
      oldDelegate.bars != bars;
}

class _DonutChartPainter extends CustomPainter {
  const _DonutChartPainter({required this.values, required this.colors});

  final List<double> values;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final total = values.fold<double>(0, (s, v) => s + v);
    if (total <= 0) return;

    final rect = Offset.zero & size;
    final center = rect.center;
    final radius = math.min(size.width, size.height) / 2 - 10;
    const strokeW = 18.0;

    var startAngle = -math.pi / 2;
    for (var i = 0; i < values.length; i++) {
      final sweep = (values[i] / total) * math.pi * 2;
      final paint = Paint()
        ..color = colors[i % colors.length]
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeW
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        math.max(0.02, sweep - 0.03),
        false,
        paint,
      );
      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutChartPainter oldDelegate) =>
      oldDelegate.values != values;
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });

  final String label;
  final String value;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 15,
              backgroundColor: color.withValues(alpha: 0.14),
              child: Icon(icon, size: 16, color: color),
            ),
            const SizedBox(height: 10),
            Text(
              label,
              style: Theme.of(context).textTheme.bodySmall,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Text(
              value,
              style: AppTheme.tabularNumber.copyWith(
                fontWeight: FontWeight.w800,
                fontSize: 15,
                color: color,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.child,
    this.trailing,
  });

  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                if (trailing != null) trailing!,
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class _CompareColumn extends StatelessWidget {
  const _CompareColumn({
    required this.label,
    required this.current,
    required this.previous,
    required this.hidden,
    required this.higherIsBetter,
  });

  final String label;
  final double current;
  final double previous;
  final bool hidden;
  final bool higherIsBetter;

  @override
  Widget build(BuildContext context) {
    final diff = current - previous;
    final pct = previous > 0 ? (diff / previous) * 100 : null;
    final isGood = higherIsBetter ? diff >= 0 : diff <= 0;
    final color = isGood ? AppColors.income : AppColors.expense;

    return Column(
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 4),
        Text(
          hidden ? '₹••••••' : CurrencyFormatter.format(current),
          style: AppTheme.tabularNumber.copyWith(
            fontWeight: FontWeight.w800,
            fontSize: 16,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          pct == null
              ? 'Prev: ${hidden ? '••••' : CurrencyFormatter.format(previous)}'
              : '${diff >= 0 ? '▲' : '▼'} ${pct.abs().toStringAsFixed(1)}% vs last mo',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: previous > 0 ? color : Theme.of(context).textTheme.bodySmall?.color,
          ),
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11)),
      ],
    );
  }
}

class _PercentRow extends StatelessWidget {
  const _PercentRow({
    required this.label,
    required this.amount,
    required this.ratio,
    required this.color,
  });

  final String label;
  final String amount;
  final double ratio;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
              ),
              Text(
                '$amount (${(ratio * 100).toStringAsFixed(1)}%)',
                style: AppTheme.tabularNumber.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: ratio.clamp(0.0, 1.0),
              minHeight: 7,
              color: color,
              backgroundColor: color.withValues(alpha: 0.14),
            ),
          ),
        ],
      ),
    );
  }
}

class _InvestmentCompareRow extends StatelessWidget {
  const _InvestmentCompareRow({
    required this.label,
    required this.invested,
    required this.current,
    required this.totalPortfolio,
    required this.hidden,
  });

  final String label;
  final double invested;
  final double current;
  final double totalPortfolio;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final pnl = current - invested;
    final pct = invested > 0 ? (pnl / invested) * 100 : 0.0;
    final ratio = totalPortfolio > 0 ? (current / totalPortfolio) : 0.0;
    final color = pnl >= 0 ? AppColors.income : AppColors.expense;

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            Text(
              hidden ? '₹••••••' : CurrencyFormatter.format(current),
              style: AppTheme.tabularNumber.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            Expanded(
              child: Text(
                'Invested: ${hidden ? '••••' : CurrencyFormatter.format(invested)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            Text(
              '${pnl >= 0 ? '+' : ''}${hidden ? '••••' : CurrencyFormatter.format(pnl)} (${pct.toStringAsFixed(1)}%)',
              style: AppTheme.tabularNumber.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: ratio.clamp(0.0, 1.0),
            minHeight: 6,
            color: AppColors.investment,
            backgroundColor: AppColors.investment.withValues(alpha: 0.14),
          ),
        ),
      ],
    );
  }
}

class _SimpleStatRow extends StatelessWidget {
  const _SimpleStatRow({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w500),
          ),
        ),
        Text(
          value,
          style: AppTheme.tabularNumber.copyWith(
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: Text(
          text,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    );
  }
}
