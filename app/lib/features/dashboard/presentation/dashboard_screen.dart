import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/services/app_lock_service.dart';
import '../../../core/services/app_update_service.dart';
import '../../../core/services/home_widget_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/widgets/app_shimmer.dart';
import '../../accounts/data/accounts_repository.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/presentation/profile_screen.dart';
import '../../budgets/presentation/budgets_screen.dart';
import '../../investments/data/investments_repository.dart';
import '../../person_ledger/data/person_ledger_repository.dart';
import '../../reminders/presentation/reminders_screen.dart';
import '../../shell/appearance_sheet.dart';
import '../../transactions/data/transactions_repository.dart';
import '../../trips/data/trips_repository.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good Morning';
    if (hour < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  String _maskOrFormat(double value, bool hidden) {
    return hidden ? '₹••••••' : CurrencyFormatter.format(value);
  }

  void _shiftMonth(int delta) {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedMonth = DateTime(
        _selectedMonth.year,
        _selectedMonth.month + delta,
      );
    });
  }

  Future<void> _refreshAll() async {
    ref.invalidate(accountsProvider);
    ref.invalidate(transactionsProvider);
    ref.invalidate(categoriesProvider);
    ref.invalidate(personLedgersProvider);
    ref.invalidate(investmentSummariesProvider);
    ref.invalidate(tripsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final accountsAsync = ref.watch(accountsProvider);
    final transactionsAsync = ref.watch(transactionsProvider);
    final categoriesAsync = ref.watch(categoriesProvider);
    final ledgersAsync = ref.watch(personLedgersProvider);
    final portfolioAsync = ref.watch(investmentSummariesProvider);
    final tripsAsync = ref.watch(tripsProvider);

    final isInitialLoading =
        (accountsAsync.isLoading && !accountsAsync.hasValue) ||
        (transactionsAsync.isLoading && !transactionsAsync.hasValue) ||
        (ledgersAsync.isLoading && !ledgersAsync.hasValue) ||
        (portfolioAsync.isLoading && !portfolioAsync.hasValue);

    final accounts = accountsAsync.valueOrNull ?? const [];
    final transactions = transactionsAsync.valueOrNull ?? const [];
    final categories = categoriesAsync.valueOrNull ?? const [];
    final ledgers = ledgersAsync.valueOrNull ?? const [];
    final portfolio = portfolioAsync.valueOrNull ?? const [];
    final trips = tripsAsync.valueOrNull ?? const [];
    final hideBalances = ref.watch(hideBalancesProvider);

    final categoryMap = {for (final c in categories) c.id: c.name};

    final totalBalance = accounts.fold<double>(0, (sum, a) => sum + a.balance);
    final totalInvestments =
        portfolio.fold<double>(0, (sum, s) => sum + s.currentValue);
    final totalHolding = ledgers
        .where((l) => l.isHoldingForThem && l.status != 'settled')
        .fold<double>(0, (sum, l) => sum + l.remainingAmount);
    final totalLent = ledgers
        .where((l) => !l.isHoldingForThem && l.status != 'settled')
        .fold<double>(0, (sum, l) => sum + l.remainingAmount);
    final activeTripsCount = trips.where((t) => t.status == 'active').length;

    final netWorth =
        totalBalance + totalInvestments + totalLent - totalHolding;

    final monthTx = transactions.where(
      (t) =>
          t.occurredAt.year == _selectedMonth.year &&
          t.occurredAt.month == _selectedMonth.month,
    );
    final monthlyIncome = monthTx
        .where((t) => t.kind == 'income')
        .fold<double>(0, (sum, t) => sum + t.amount);
    final monthlyExpense = monthTx
        .where((t) => t.kind == 'expense')
        .fold<double>(0, (sum, t) => sum + t.amount);
    if (!isInitialLoading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        HomeWidgetService.updateSummary(
          netWorth: netWorth,
          cashAndBank: totalBalance,
          monthlyIncome: monthlyIncome,
          monthlyExpense: monthlyExpense,
          hideBalances: hideBalances,
        );
      });
    }
    final savingsRate = monthlyIncome > 0
        ? (((monthlyIncome - monthlyExpense) / monthlyIncome) * 100)
            .clamp(-999, 100)
        : 0.0;

    // Expense category breakdown for selected month
    final expenseByCat = <String, double>{};
    for (final tx in monthTx.where((t) => t.kind == 'expense')) {
      final catName = categoryMap[tx.categoryId] ?? 'Other';
      expenseByCat[catName] = (expenseByCat[catName] ?? 0) + tx.amount;
    }
    final topCategories = expenseByCat.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    // Due / overdue ledger alerts (within 3 days or past due)
    final today = DateTime.now();
    final dueAlerts = ledgers
        .where(
          (l) =>
              l.status != 'settled' &&
              l.dueDate != null &&
              l.dueDate!.difference(today).inDays <= 3,
        )
        .toList();

    final recent = transactions.take(5).toList();
    final accent = ref.watch(accentColorProvider);
    final accentDark = Color.lerp(accent, Colors.black, 0.22) ?? accent;
    final session = ref.watch(authSessionProvider);
    final displayName = (session?.fullName?.trim().isNotEmpty == true)
        ? session!.fullName!.trim()
        : (session?.username ?? 'Guest');
    final photoUrl = session?.photoUrl?.trim();
    final hasPhoto = photoUrl != null && photoUrl.isNotEmpty;
    final initial = displayName.substring(0, 1).toUpperCase();

    return Scaffold(
      key: _scaffoldKey,
      drawer: Drawer(
        child: SafeArea(
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [accent, accentDark],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 30,
                      backgroundColor: Colors.white.withValues(alpha: 0.22),
                      backgroundImage:
                          hasPhoto ? NetworkImage(photoUrl) : null,
                      child: hasPhoto
                          ? null
                          : Text(
                              initial,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 24,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      displayName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (session != null)
                      Text(
                        '@${session.username}',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 13,
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.only(top: 8),
                  children: [
                    if (session != null)
                      ListTile(
                        leading: const Icon(Icons.person_outline),
                        title: const Text('Edit Profile'),
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.of(context, rootNavigator: true).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const ProfileScreen(),
                            ),
                          );
                        },
                      ),
                    ListTile(
                      leading: const Icon(Icons.credit_card_outlined),
                      title: const Text('Credit Cards & EMIs'),
                      subtitle: const Text('Limits, billing dates & EMIs'),
                      onTap: () {
                        Navigator.pop(context);
                        context.push('/credit-cards');
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.flight_takeoff_outlined),
                      title: const Text('Trips'),
                      subtitle: const Text('Group trips & split expenses'),
                      onTap: () {
                        Navigator.pop(context);
                        context.push('/trips');
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.savings_outlined),
                      title: const Text('Budgets & Recurring'),
                      subtitle: const Text('Category limits & 1-tap bills'),
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const BudgetsAndRecurringScreen(),
                          ),
                        );
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.lock_outline),
                      title: const Text('App Lock'),
                      subtitle: Text(
                        ref.watch(appLockProvider).isEnabled
                            ? 'PIN protection ON'
                            : 'Set 4-digit PIN',
                      ),
                      onTap: () {
                        Navigator.pop(context);
                        showAppLockSettingsDialog(context, ref);
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.notifications_active_outlined),
                      title: const Text('Reminders'),
                      subtitle: const Text('Daily & weekly alerts'),
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const RemindersScreen(),
                          ),
                        );
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.palette_outlined),
                      title: const Text('Appearance'),
                      subtitle: const Text('Theme & accent color'),
                      onTap: () {
                        Navigator.pop(context);
                        showAppearanceSheet(context);
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.system_update_outlined),
                      title: const Text('Check for Update'),
                      subtitle: const Text('Version v$kAppVersion'),
                      onTap: () {
                        Navigator.pop(context);
                        AppUpdateService.checkAndShowDialog(context);
                      },
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              if (session != null)
                ListTile(
                  leading: const Icon(Icons.logout, color: AppColors.expense),
                  title: const Text(
                    'Sign Out',
                    style: TextStyle(
                      color: AppColors.expense,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () async {
                    Navigator.pop(context);
                    await ref.read(authSessionProvider.notifier).logout();
                    if (context.mounted) context.go('/login');
                  },
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
      appBar: AppBar(
        toolbarHeight: 68,
        leadingWidth: 60,
        leading: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Center(
            child: InkWell(
              borderRadius: BorderRadius.circular(24),
              onTap: () => _scaffoldKey.currentState?.openDrawer(),
              child: CircleAvatar(
                radius: 19,
                backgroundColor: accent.withValues(alpha: 0.16),
                backgroundImage: hasPhoto ? NetworkImage(photoUrl) : null,
                child: hasPhoto
                    ? null
                    : Text(
                        initial,
                        style: TextStyle(
                          color: accent,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
          ),
        ),
        titleSpacing: 8,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _greeting(),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
            ),
            Text(
              displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ],
        ),
        actions: [
          if (SupabaseConfig.demoMode)
            const Padding(
              padding: EdgeInsets.only(right: 12),
              child: Chip(
                label: Text('Demo'),
                visualDensity: VisualDensity.compact,
              ),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refreshAll,
        child: isInitialLoading
            ? ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                children: const [AppDashboardSkeleton()],
              )
            : AppFadeSlideIn(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                  children: [
            if (!SupabaseConfig.isConfigured && !SupabaseConfig.demoMode) ...[
              Card(
                color: Colors.amber.shade50,
                child: const ListTile(
                  leading: Icon(Icons.info_outline, color: Color(0xFFB45309)),
                  title: Text(
                    'Supabase not connected yet',
                    style: TextStyle(
                      color: Color(0xFF78350F),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    'Run with --dart-define-from-file=env.json',
                    style: TextStyle(color: Color(0xFF92400E)),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],

            // Month Switcher
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  tooltip: 'Previous Month',
                  onPressed: () => _shiftMonth(-1),
                  icon: const Icon(Icons.chevron_left),
                ),
                Text(
                  DateFormat('MMMM yyyy').format(_selectedMonth),
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                IconButton(
                  tooltip: 'Next Month',
                  onPressed: () => _shiftMonth(1),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            const SizedBox(height: 4),

            // Hero Net Worth & Cash Card
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [accent, accentDark],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.25),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Available Cash & Bank',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'Net Worth: ${_maskOrFormat(netWorth, hideBalances)}',
                          style: AppTheme.tabularNumber.copyWith(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Expanded(
                        child: Text(
                          _maskOrFormat(totalBalance, hideBalances),
                          style: AppTheme.tabularNumber.copyWith(
                            color: Colors.white,
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ),
                      if (monthlyIncome > 0)
                        Text(
                          'Saved ${savingsRate.toStringAsFixed(0)}%',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _HeroMetric(
                            icon: Icons.arrow_downward_rounded,
                            iconColor: const Color(0xFF86EFAC),
                            label: 'This Month Income',
                            amount: _maskOrFormat(monthlyIncome, hideBalances),
                          ),
                        ),
                        Container(
                          width: 1,
                          height: 34,
                          color: Colors.white.withValues(alpha: 0.2),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _HeroMetric(
                            icon: Icons.arrow_upward_rounded,
                            iconColor: const Color(0xFFFCA5A5),
                            label: 'This Month Expenses',
                            amount: _maskOrFormat(monthlyExpense, hideBalances),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Quick Actions
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _QuickActionPill(
                    icon: Icons.add_circle_outline,
                    label: 'Add Entry',
                    onTap: () => context.go('/transactions'),
                  ),
                  const SizedBox(width: 8),
                  _QuickActionPill(
                    icon: Icons.trending_up,
                    label: 'Investments',
                    onTap: () => context.go('/investments'),
                  ),
                  const SizedBox(width: 8),
                  _QuickActionPill(
                    icon: Icons.lock_clock_outlined,
                    label: 'To Pay',
                    onTap: () => context.go('/ledger'),
                  ),
                  const SizedBox(width: 8),
                  _QuickActionPill(
                    icon: Icons.flight_takeoff,
                    label: 'Trips ($activeTripsCount)',
                    onTap: () => context.push('/trips'),
                  ),
                ],
              ),
            ),

            if (dueAlerts.isNotEmpty) ...[
              const SizedBox(height: 14),
              Card(
                color: AppColors.safekeeping.withValues(alpha: 0.1),
                child: ListTile(
                  leading: const Icon(
                    Icons.notifications_active_outlined,
                    color: AppColors.safekeeping,
                  ),
                  title: Text(
                    '${dueAlerts.length} Due / Overdue Reminder${dueAlerts.length > 1 ? 's' : ''}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    dueAlerts.map((l) => l.personName).join(', '),
                  ),
                  trailing: TextButton(
                    onPressed: () => context.go('/ledger'),
                    child: const Text('View'),
                  ),
                ),
              ),
            ],

            const SizedBox(height: 16),

            // Responsive 2-column (mobile) / 4-column (wide) Stat Grid
            LayoutBuilder(
              builder: (context, constraints) {
                final cols = constraints.maxWidth >= 720 ? 4 : 2;
                const spacing = 12.0;
                final cardWidth =
                    (constraints.maxWidth - spacing * (cols - 1)) / cols;

                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: [
                    _StatTile(
                      width: cardWidth,
                      icon: Icons.show_chart_rounded,
                      title: 'Investments (Stocks, SIP, Gold)',
                      amount: _maskOrFormat(totalInvestments, hideBalances),
                      color: AppColors.investment,
                      onTap: () => context.go('/investments'),
                    ),
                    _StatTile(
                      width: cardWidth,
                      icon: Icons.savings_outlined,
                      title: 'To Pay (Holding)',
                      amount: _maskOrFormat(totalHolding, hideBalances),
                      color: AppColors.safekeeping,
                      onTap: () => context.go('/ledger'),
                    ),
                    _StatTile(
                      width: cardWidth,
                      icon: Icons.outbound_outlined,
                      title: 'Lent to Others',
                      amount: _maskOrFormat(totalLent, hideBalances),
                      color: AppColors.lending,
                      onTap: () => context.go('/ledger'),
                    ),
                    _StatTile(
                      width: cardWidth,
                      icon: Icons.flight_takeoff_rounded,
                      title: 'Active Trips',
                      amount: '$activeTripsCount Active',
                      color: accent,
                      onTap: () => context.go('/trips'),
                    ),
                  ],
                );
              },
            ),

            if (topCategories.isNotEmpty) ...[
              const SizedBox(height: 22),
              Text(
                'Top Spending Categories',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 8),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    children: [
                      for (final entry in topCategories.take(4)) ...[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              entry.key,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            Text(
                              _maskOrFormat(entry.value, hideBalances),
                              style: AppTheme.tabularNumber.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: monthlyExpense > 0
                                ? (entry.value / monthlyExpense).clamp(0.0, 1.0)
                                : 0,
                            minHeight: 6,
                            color: accent,
                            backgroundColor: accent.withValues(alpha: 0.14),
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                    ],
                  ),
                ),
              ),
            ],

            const SizedBox(height: 22),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Recent Activity',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                TextButton(
                  onPressed: () => context.go('/transactions'),
                  child: const Text('See All'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (recent.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Center(child: Text('No transactions recorded yet.')),
                ),
              )
            else
              Card(
                child: Column(
                  children: [
                    for (var i = 0; i < recent.length; i++) ...[
                      if (i > 0) const Divider(height: 1, indent: 64),
                      _RecentTile(
                        title: categoryMap[recent[i].categoryId] ??
                            recent[i].kind.toUpperCase(),
                        subtitle: DateFormat('dd MMM yyyy • hh:mm a')
                            .format(recent[i].occurredAt),
                        kind: recent[i].kind,
                        amountText: hideBalances
                            ? '₹••••••'
                            : '${recent[i].kind == 'income' ? '+' : (recent[i].kind == 'transfer' ? '' : '-')}${CurrencyFormatter.format(recent[i].amount)}',
                      ),
                    ],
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

class _HeroMetric extends StatelessWidget {
  const _HeroMetric({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.amount,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String amount;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        CircleAvatar(
          radius: 14,
          backgroundColor: Colors.white.withValues(alpha: 0.16),
          child: Icon(icon, size: 16, color: iconColor),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.8),
                  fontSize: 11,
                ),
              ),
              Text(
                amount,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.tabularNumber.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _QuickActionPill extends StatelessWidget {
  const _QuickActionPill({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      avatar: Icon(icon, size: 18, color: AppColors.primary),
      label: Text(label),
      onPressed: onTap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.width,
    required this.icon,
    required this.title,
    required this.amount,
    required this.color,
    required this.onTap,
  });

  final double width;
  final IconData icon;
  final String title;
  final String amount;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: color.withValues(alpha: 0.12),
                  child: Icon(icon, size: 18, color: color),
                ),
                const SizedBox(height: 10),
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  amount,
                  style: AppTheme.tabularNumber.copyWith(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RecentTile extends StatelessWidget {
  const _RecentTile({
    required this.title,
    required this.subtitle,
    required this.kind,
    required this.amountText,
  });

  final String title;
  final String subtitle;
  final String kind;
  final String amountText;

  @override
  Widget build(BuildContext context) {
    final isIncome = kind == 'income';
    final isTransfer = kind == 'transfer';
    final color = isIncome
        ? AppColors.income
        : (isTransfer ? AppColors.transfer : AppColors.expense);
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.12),
        child: Icon(
          isIncome
              ? Icons.arrow_downward_rounded
              : (isTransfer
                  ? Icons.swap_horiz_rounded
                  : Icons.arrow_upward_rounded),
          color: color,
          size: 20,
        ),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
      trailing: Text(
        amountText,
        style: AppTheme.tabularNumber.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 15,
        ),
      ),
    );
  }
}
