import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/utils/form_helpers.dart';
import '../auth/data/auth_repository.dart';

class _NavDestination {
  const _NavDestination({
    required this.path,
    required this.label,
    required this.mobileLabel,
    required this.icon,
    required this.selectedIcon,
  });

  final String path;
  final String label;
  final String mobileLabel;
  final IconData icon;
  final IconData selectedIcon;
}

const _destinations = <_NavDestination>[
  _NavDestination(
    path: '/dashboard',
    label: 'Dashboard',
    mobileLabel: 'Dashboard',
    icon: Icons.dashboard_outlined,
    selectedIcon: Icons.dashboard,
  ),
  _NavDestination(
    path: '/transactions',
    label: 'Income & Expense',
    mobileLabel: 'Cashflow',
    icon: Icons.swap_vert_outlined,
    selectedIcon: Icons.swap_vert,
  ),
  _NavDestination(
    path: '/investments',
    label: 'Investments',
    mobileLabel: 'Investments',
    icon: Icons.trending_up_outlined,
    selectedIcon: Icons.trending_up,
  ),
  _NavDestination(
    path: '/ledger',
    label: 'People Ledger',
    mobileLabel: 'Ledger',
    icon: Icons.people_outline,
    selectedIcon: Icons.people,
  ),
  _NavDestination(
    path: '/stats',
    label: 'Statistics',
    mobileLabel: 'Stats',
    icon: Icons.bar_chart_outlined,
    selectedIcon: Icons.bar_chart,
  ),
];

/// Adaptive shell using [NavigationRail] on Web/Desktop and [NavigationBar] on mobile.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({
    super.key,
    required this.location,
    required this.child,
  });

  final String location;
  final Widget child;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  DateTime? _lastBackPress;

  int get _selectedIndex {
    final idx =
        _destinations.indexWhere((d) => widget.location.startsWith(d.path));
    return idx < 0 ? 0 : idx;
  }

  void _onSelect(BuildContext context, int index) {
    FocusScope.of(context).unfocus();
    HapticFeedback.selectionClick();
    context.go(_destinations[index].path);
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 800;
    final session = ref.watch(authSessionProvider);

    final constrainedChild = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120),
        child: widget.child,
      ),
    );

    return PopScope(
      canPop: _selectedIndex != 0,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_selectedIndex != 0) {
          context.go('/dashboard');
          return;
        }
        final now = DateTime.now();
        if (_lastBackPress == null ||
            now.difference(_lastBackPress!) > const Duration(seconds: 2)) {
          _lastBackPress = now;
          showAppSnackBar(context, 'Press back again to exit');
        } else {
          SystemNavigator.pop();
        }
      },
      child: isWide
          ? Scaffold(
              body: Row(
                children: [
                  NavigationRail(
                    selectedIndex: _selectedIndex,
                    onDestinationSelected: (i) => _onSelect(context, i),
                    extended: MediaQuery.sizeOf(context).width >= 1100,
                    leading: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Icon(Icons.account_balance_wallet, size: 32),
                    ),
                    trailing: session == null
                        ? null
                        : Expanded(
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 16),
                                child: IconButton(
                                  tooltip: 'Sign Out (${session.username})',
                                  icon: const Icon(Icons.logout),
                                  onPressed: () async {
                                    await ref
                                        .read(authSessionProvider.notifier)
                                        .logout();
                                    if (context.mounted) context.go('/login');
                                  },
                                ),
                              ),
                            ),
                          ),
                    destinations: [
                      for (final d in _destinations)
                        NavigationRailDestination(
                          icon: Icon(d.icon),
                          selectedIcon: Icon(d.selectedIcon),
                          label: Text(d.label),
                        ),
                    ],
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: constrainedChild),
                ],
              ),
            )
          : Scaffold(
              resizeToAvoidBottomInset: false,
              body: widget.child,
              bottomNavigationBar: NavigationBar(
                selectedIndex: _selectedIndex,
                onDestinationSelected: (i) => _onSelect(context, i),
                destinations: [
                  for (final d in _destinations)
                    NavigationDestination(
                      icon: Icon(d.icon),
                      selectedIcon: Icon(d.selectedIcon),
                      label: d.mobileLabel,
                    ),
                ],
              ),
            ),
    );
  }
}
