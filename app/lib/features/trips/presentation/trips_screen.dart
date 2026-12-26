import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/form_helpers.dart';
import '../data/trips_repository.dart';
import '../domain/trip_model.dart';
import 'trip_form_screens.dart';

class TripsScreen extends ConsumerWidget {
  const TripsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tripsAsync = ref.watch(tripsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Trips & Group Split')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const TripFormScreen(),
          ),
        ),
        icon: const Icon(Icons.add),
        label: const Text('New Trip'),
      ),
      body: tripsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(friendlyErrorMessage(err)),
              const SizedBox(height: 8),
              FilledButton.tonal(
                onPressed: () => ref.invalidate(tripsProvider),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
        data: (trips) {
          if (trips.isEmpty) {
            return RefreshIndicator(
              onRefresh: () async => ref.invalidate(tripsProvider),
              child: ListView(
                children: const [
                  SizedBox(height: 80),
                  Center(
                    child: Column(
                      children: [
                        Icon(Icons.flight_takeoff_outlined, size: 48),
                        SizedBox(height: 8),
                        Text('No trips yet. Tap "New Trip" to start tracking.'),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(tripsProvider),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
              itemCount: trips.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final trip = trips[index];
                return _TripTile(
                  trip: trip,
                  onTap: () => context.go('/trips/${trip.id}'),
                );
              },
            ),
          );
        },
      ),
    );
  }

  Future<void> _showCreateTripDialog(BuildContext context, WidgetRef ref) async {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController();
    final destCtrl = TextEditingController();
    final budgetCtrl = TextEditingController();
    final membersCtrl = TextEditingController();
    bool isGroup = true;
    DateTime startDate = DateTime.now();
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Create Trip'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: nameCtrl,
                    autofocus: true,
                    textInputAction: TextInputAction.next,
                    decoration: requiredInputDecoration('Trip Name'),
                    validator: (v) => validateRequired(v, 'Trip name'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: destCtrl,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Destination (optional)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: budgetCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [decimalInputFormatter(decimals: 2)],
                    decoration: const InputDecoration(
                      labelText: 'Budget ₹ (optional)',
                    ),
                    validator: (v) => validateNonNegativeNumber(v, 'Budget'),
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Group Trip (Split Expenses)'),
                    value: isGroup,
                    onChanged: (v) => setDialogState(() => isGroup = v),
                  ),
                  if (isGroup)
                    TextFormField(
                      controller: membersCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Other Members (comma separated)',
                        hintText: 'e.g. Rahul, Priya, Amit',
                      ),
                    ),
                  const SizedBox(height: 8),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      'Start: ${DateFormat('dd MMM yyyy').format(startDate)}',
                    ),
                    trailing: const Icon(Icons.calendar_today),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: startDate,
                        firstDate: DateTime(2020),
                        lastDate:
                            DateTime.now().add(const Duration(days: 365)),
                      );
                      if (picked != null) {
                        setDialogState(() => startDate = picked);
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (!(formKey.currentState?.validate() ?? false)) return;
                      setDialogState(() => saving = true);
                      try {
                        final memberNames = isGroup
                            ? membersCtrl.text
                                .split(',')
                                .map((e) => e.trim())
                                .where((e) => e.isNotEmpty)
                                .toList()
                            : const <String>[];

                        await ref.read(tripsRepositoryProvider).createTrip(
                              name: nameCtrl.text,
                              destination: destCtrl.text,
                              startDate: startDate,
                              isGroupTrip: isGroup,
                              budget: double.tryParse(budgetCtrl.text),
                              otherMemberNames: memberNames,
                            );
                        ref.invalidate(tripsProvider);
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (context.mounted) {
                          showAppSnackBar(context, 'Trip created');
                        }
                      } catch (e) {
                        setDialogState(() => saving = false);
                        if (context.mounted) {
                          showAppSnackBar(context, friendlyErrorMessage(e), isError: true);
                        }
                      }
                    },
              child: saving
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Create'),
            ),
          ],
        ),
      ),
    );

    Future<void>.delayed(const Duration(milliseconds: 300), () {
      nameCtrl.dispose();
      destCtrl.dispose();
      budgetCtrl.dispose();
      membersCtrl.dispose();
    });
  }
}

class _TripTile extends StatelessWidget {
  const _TripTile({
    required this.trip,
    required this.onTap,
  });

  final TripModel trip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          child: Icon(trip.isGroupTrip ? Icons.groups : Icons.person),
        ),
        title: Text(
          trip.name,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          [
            if (trip.destination != null) trip.destination!,
            DateFormat('dd MMM yyyy').format(trip.startDate),
            if (trip.budget != null)
              'Budget: ${CurrencyFormatter.format(trip.budget!)}',
          ].join(' • '),
        ),
        trailing: Chip(
          label: Text(trip.status == 'settled' ? 'Settled' : 'Active'),
        ),
      ),
    );
  }
}
