import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/data/auth_repository.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/credit_cards/presentation/credit_cards_screen.dart';
import '../../features/dashboard/presentation/dashboard_screen.dart';
import '../../features/investments/presentation/investments_screen.dart';
import '../../features/person_ledger/presentation/person_ledger_screen.dart';
import '../../features/shell/app_shell.dart';
import '../../features/stats/presentation/stats_screen.dart';
import '../../features/transactions/presentation/transactions_screen.dart';
import '../../features/trips/presentation/trip_detail_screen.dart';
import '../../features/trips/presentation/trips_screen.dart';
import '../config/supabase_config.dart';

Page<void> _fadeTabPage(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 180),
    transitionsBuilder: (_, animation, __, child) => FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
      child: child,
    ),
  );
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final session = ref.watch(authSessionProvider);

  return GoRouter(
    initialLocation: '/dashboard',
    redirect: (context, state) {
      if (!SupabaseConfig.isConfigured && !SupabaseConfig.demoMode) return null;
      final isLoggingIn = state.uri.path == '/login';
      if (session == null && !isLoggingIn) return '/login';
      if (session != null && isLoggingIn) return '/dashboard';
      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      ShellRoute(
        builder: (context, state, child) => AppShell(
          location: state.uri.path,
          child: child,
        ),
        routes: [
          GoRoute(
            path: '/dashboard',
            pageBuilder: (context, state) => _fadeTabPage(
              state,
              const DashboardScreen(),
            ),
          ),
          GoRoute(
            path: '/transactions',
            pageBuilder: (context, state) => _fadeTabPage(
              state,
              const TransactionsScreen(),
            ),
          ),
          GoRoute(
            path: '/investments',
            pageBuilder: (context, state) => _fadeTabPage(
              state,
              const InvestmentsScreen(),
            ),
          ),
          GoRoute(
            path: '/ledger',
            pageBuilder: (context, state) => _fadeTabPage(
              state,
              const PersonLedgerScreen(),
            ),
          ),
          GoRoute(
            path: '/stats',
            pageBuilder: (context, state) => _fadeTabPage(
              state,
              const StatsScreen(),
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/credit-cards',
        builder: (context, state) => const CreditCardsScreen(),
      ),
      GoRoute(
        path: '/trips',
        builder: (context, state) => const TripsScreen(),
        routes: [
          GoRoute(
            path: ':id',
            builder: (context, state) {
              final tripId = int.parse(state.pathParameters['id']!);
              return TripDetailScreen(tripId: tripId);
            },
          ),
        ],
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      body: Center(
        child: Text('Page not found: ${state.uri.path}'),
      ),
    ),
  );
});
