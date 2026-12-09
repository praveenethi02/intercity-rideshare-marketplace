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

  static String _shortDate(DateTime d) => formatDate(d).replaceFirst(RegExp(r'^\w+, '), '').replaceFirst(
        RegExp(r' \d{4}$'),
        '',
      );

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
            final toggle = _PeriodToggle(value: _period, onChanged: _choose);
            final header = [
              if (isTab)
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  runSpacing: AppSpacing.sm,
                  children: [const DriverPageTitle('Earnings'), toggle],
                )
              else
                Align(alignment: Alignment.centerRight, child: toggle),
              const SizedBox(height: AppSpacing.md),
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
                range: '${_shortDate(_start(_period))} – ${_shortDate(_today)}',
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
  final String range;
  final VoidCallback onOpenHistory;
  const _EarningsBody({required this.view, required this.title, required this.range, required this.onOpenHistory});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final e = view.period;
    final average = e.completedTrips == 0 ? 0 : (e.seatEarnings / e.completedTrips).round();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _TotalCard(title: title, range: range, earnings: e, months: view.lastSixMonths.monthly),
      const SizedBox(height: AppSpacing.md),
      Row(children: [
        Expanded(child: _StatTile(label: 'Trips', value: '${e.completedTrips}')),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: _StatTile(label: 'A trip, avg', value: formatLkr(average).replaceFirst('LKR ', ''))),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: _StatTile(label: 'Cargo', value: formatLkr(e.cargoEarnings).replaceFirst('LKR ', ''))),
      ]),
      const SizedBox(height: AppSpacing.xl),
      DriverSectionHeader('By trip', action: 'Trip history', onAction: onOpenHistory),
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
        'Earnings are the confirmed bookings on your completed trips, in LKR. '
        'Fees and payouts will appear here once payments are available.',
        style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
      ),
    ]);
  }
}

/// Week, Month or Year, as a small grey track with the chosen one raised in white.
class _PeriodToggle extends StatelessWidget {
  final EarningsPeriod value;
  final ValueChanged<EarningsPeriod> onChanged;
  const _PeriodToggle({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: colors.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (final (period, label) in const [
          (EarningsPeriod.week, 'Week'),
          (EarningsPeriod.month, 'Month'),
          (EarningsPeriod.year, 'Year'),
        ])
          Semantics(
            inMutuallyExclusiveGroup: true,
            checked: period == value,
            button: true,
            child: Material(
              color: period == value ? colors.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(9),
              elevation: period == value ? 1 : 0,
              child: InkWell(
                borderRadius: BorderRadius.circular(9),
                onTap: () => onChanged(period),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 36),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  alignment: Alignment.center,
                  child: Text(
                    label,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: period == value ? FontWeight.w700 : FontWeight.w600,
                      color: period == value ? colors.onPrimaryContainer : colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

class _TotalCard extends StatelessWidget {
  final String title;
  final String range;
  final DriverEarnings earnings;
  final List<EarningsMonth> months;
  const _TotalCard({required this.title, required this.range, required this.earnings, required this.months});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    const light = Color(0xFFD8E3FF);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(color: colors.onPrimaryContainer, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('$title · $range', style: theme.textTheme.bodySmall?.copyWith(color: light)),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            formatLkr(earnings.seatEarnings),
            style: theme.textTheme.headlineMedium?.copyWith(
              color: colors.onPrimary,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          'Seat earnings by month',
          style: theme.textTheme.labelMedium?.copyWith(color: light, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: AppSpacing.sm),
        EarningsChart(months: months, onDark: true),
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
