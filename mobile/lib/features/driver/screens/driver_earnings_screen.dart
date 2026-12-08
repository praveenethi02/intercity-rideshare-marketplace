import 'package:flutter/material.dart';

import '../../../core/formatters.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../driver_mode/widgets/driver_mode_widgets.dart';
import '../data/driver_repository.dart';
import '../models/driver_models.dart';
import '../widgets/earnings_chart.dart';
import 'driver_trip_history_screen.dart';

/// The stretch of time the totals cover.
enum EarningsPeriod { week, month, year }

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

class _EarningsView {
  final DriverEarnings period;
  final DriverEarnings lastSixMonths;
  final List<DriverTripSummary> recentTrips;
  const _EarningsView(this.period, this.lastSixMonths, this.recentTrips);
}

/// SCRUM-45: what the driver earned this week, month or year, a chart of the last six months and
/// the latest completed trips. Fees and payouts stay at zero until the payments module exists.
class DriverEarningsScreen extends StatefulWidget {
  final DriverRepository repository;
  final DateTime Function() clock;
  const DriverEarningsScreen({super.key, required this.repository, this.clock = DateTime.now});

  @override
  State<DriverEarningsScreen> createState() => _DriverEarningsScreenState();
}

class _DriverEarningsScreenState extends State<DriverEarningsScreen> {
  EarningsPeriod _period = EarningsPeriod.month;
  late Future<_EarningsView> _future = _load();

  DateTime get _today {
    final now = widget.clock();
    return DateTime(now.year, now.month, now.day);
  }

  DateTime _start(EarningsPeriod period) {
    final today = _today;
    return switch (period) {
      EarningsPeriod.week => today.subtract(const Duration(days: 6)),
      EarningsPeriod.month => DateTime(today.year, today.month),
      EarningsPeriod.year => DateTime(today.year),
    };
  }

  String _periodTitle(EarningsPeriod period) {
    final today = _today;
    return switch (period) {
      EarningsPeriod.week => 'Earned in the last 7 days',
      EarningsPeriod.month => 'Earned in ${_monthNames[today.month - 1]}',
      EarningsPeriod.year => 'Earned in ${today.year}',
    };
  }

  Future<_EarningsView> _load() async {
    final repo = widget.repository;
    final today = _today;
    final to = isoDate(today);
    final totals = Future.wait([
      repo.earnings(from: isoDate(_start(_period)), to: to),
      repo.earnings(from: isoDate(DateTime(today.year, today.month - 5)), to: to),
    ]);
    // Recent trips are extra: if they fail, the totals still show.
    final recent = repo
        .trips(status: 'COMPLETED', limit: 5)
        .then((page) => page.trips)
        .catchError((Object _) => const <DriverTripSummary>[]);
    final results = await totals;
    return _EarningsView(results[0], results[1], await recent);
  }

  void _reload() => setState(() {
        _future = _load();
      });

  void _choose(EarningsPeriod period) {
    if (period == _period) return;
    _period = period;
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final isTab = !Navigator.of(context).canPop();
    return Scaffold(
      appBar: isTab ? null : AppBar(title: const Text('Earnings')),
      body: SafeArea(
        bottom: false,
        child: FutureBuilder<_EarningsView>(
          future: _future,
          builder: (context, snap) {
            final header = [
              if (isTab) ...[
                const DriverPageTitle('Earnings'),
                const SizedBox(height: AppSpacing.md),
              ],
              SegmentedButton<EarningsPeriod>(
                segments: const [
                  ButtonSegment(value: EarningsPeriod.week, label: Text('Week')),
                  ButtonSegment(value: EarningsPeriod.month, label: Text('Month')),
                  ButtonSegment(value: EarningsPeriod.year, label: Text('Year')),
                ],
                selected: {_period},
                showSelectedIcon: false,
                onSelectionChanged: (s) => _choose(s.first),
              ),
              const SizedBox(height: AppSpacing.lg),
            ];
            final Widget body;
            if (snap.connectionState != ConnectionState.done) {
              body = const SizedBox(height: 400, child: SkeletonDetail());
            } else if (snap.hasError) {
              body = SizedBox(height: 400, child: ErrorView(error: snap.error!, onRetry: _reload));
            } else {
              body = _EarningsBody(
                view: snap.data!,
                title: _periodTitle(_period),
                onOpenHistory: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => DriverTripHistoryScreen(repository: widget.repository)),
                ),
              );
            }
            return RefreshIndicator(
              onRefresh: () async {
                _reload();
                await _future.catchError((Object _) => const _EarningsView(_empty, _empty, []));
              },
              child: ListView(
                padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, AppSpacing.xxl),
                children: [...header, body],
              ),
            );
          },
        ),
      ),
    );
  }
}

const _empty = DriverEarnings(
  currency: 'LKR',
  seatEarnings: 0,
  cargoEarnings: 0,
  platformFees: 0,
  paidOut: 0,
  pendingPayout: 0,
  completedTrips: 0,
  monthly: [],
);

class _EarningsBody extends StatelessWidget {
  final _EarningsView view;
  final String title;
  final VoidCallback onOpenHistory;
  const _EarningsBody({required this.view, required this.title, required this.onOpenHistory});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final e = view.period;
    final average = e.completedTrips == 0 ? 0 : (e.seatEarnings / e.completedTrips).round();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _TotalCard(title: title, earnings: e),
      const SizedBox(height: AppSpacing.md),
      Row(children: [
        Expanded(child: _StatTile(label: 'Completed trips', value: '${e.completedTrips}')),
        const SizedBox(width: AppSpacing.md),
        Expanded(child: _StatTile(label: 'Average a trip', value: formatLkr(average))),
      ]),
      const SizedBox(height: AppSpacing.xl),
      const DriverSectionHeader('Seat earnings by month'),
      const SizedBox(height: AppSpacing.sm),
      DriverCard(child: EarningsChart(months: view.lastSixMonths.monthly)),
      const SizedBox(height: AppSpacing.xl),
      const DriverSectionHeader('Breakdown'),
      const SizedBox(height: AppSpacing.sm),
      DriverCard(
        child: Column(children: [
          InfoRow(icon: Icons.event_seat_outlined, label: 'Seat earnings', value: formatLkr(e.seatEarnings)),
          InfoRow(icon: Icons.inventory_2_outlined, label: 'Cargo earnings', value: formatLkr(e.cargoEarnings)),
          InfoRow(icon: Icons.percent, label: 'Platform fees', value: formatLkr(e.platformFees)),
          const Divider(),
          InfoRow(icon: Icons.account_balance_outlined, label: 'Paid out', value: formatLkr(e.paidOut)),
          InfoRow(icon: Icons.schedule, label: 'Pending payout', value: formatLkr(e.pendingPayout)),
        ]),
      ),
      const SizedBox(height: AppSpacing.xl),
      DriverSectionHeader('Recent trips', action: 'Trip history', onAction: onOpenHistory),
      const SizedBox(height: AppSpacing.sm),
      if (view.recentTrips.isEmpty)
        DriverCard(
          child: Text(
            'Your completed trips will show here.',
            style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
          ),
        )
      else
        for (final trip in view.recentTrips) ...[
          _RecentTripRow(trip: trip, onTap: onOpenHistory),
          const SizedBox(height: AppSpacing.sm),
        ],
      const SizedBox(height: AppSpacing.md),
      Text(
        'Seat earnings are the confirmed bookings on your completed trips. '
        'Fees and payouts will appear here once payments are available.',
        style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
      ),
    ]);
  }
}

class _TotalCard extends StatelessWidget {
  final String title;
  final DriverEarnings earnings;
  const _TotalCard({required this.title, required this.earnings});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(color: colors.onPrimaryContainer, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: theme.textTheme.bodyMedium?.copyWith(color: colors.primaryContainer)),
        const SizedBox(height: AppSpacing.xs),
        Text(
          formatLkr(earnings.seatEarnings),
          style: theme.textTheme.headlineMedium?.copyWith(color: colors.onPrimary, fontWeight: FontWeight.w800),
        ),
      ]),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final String value;
  const _StatTile({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DriverCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: colors.onPrimaryContainer),
          ),
        ),
      ]),
    );
  }
}

class _RecentTripRow extends StatelessWidget {
  final DriverTripSummary trip;
  final VoidCallback onTap;
  const _RecentTripRow({required this.trip, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final departure = trip.departureAt;
    final seats = trip.seatsOffered;
    final details = [
      if (departure != null) formatDate(departure),
      if (seats != null) '$seats ${seats == 1 ? 'seat' : 'seats'}',
    ].join(' · ');
    return DriverCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm + 2),
      child: Row(children: [
        CircleAvatar(
          radius: 18,
          backgroundColor: colors.secondaryContainer,
          child: Icon(Icons.flag_outlined, size: 18, color: colors.primary),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              '${trip.originName} → ${trip.destinationName}',
              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            if (details.isNotEmpty)
              Text(details, style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
          ]),
        ),
        Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
      ]),
    );
  }
}
