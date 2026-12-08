import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/app_services.dart';
import '../../core/auth_service.dart';
import '../../core/formatters.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/common_widgets.dart';
import '../driver/driver.dart';
import '../home/home_screen.dart' show greetingFor;
import '../notifications/notifications_screen.dart';
import '../trips/trips.dart';
import 'widgets/driver_mode_widgets.dart';

/// What the driver home shows. [driver] is null until the user registers as a driver.
class _Dashboard {
  final DriverProfile? driver;
  final DriverEarnings? lastWeek;
  final List<Trip> upcoming;
  const _Dashboard({this.driver, this.lastWeek, this.upcoming = const []});
}

/// The first driver tab: a greeting, the last 7 days' earnings, the next trip and the ones after it.
/// Someone who picked Driver at sign-up but has not registered yet sees the invitation to register.
class DriverDashboardScreen extends StatefulWidget {
  final AppUser user;
  final DriverRepository repository;

  /// Opens the Earnings tab.
  final VoidCallback onOpenEarnings;

  /// Opens the Create trip tab.
  final VoidCallback onCreateTrip;

  /// Opens the Account tab when the avatar is tapped.
  final VoidCallback onOpenAccount;

  /// Lets the app switch this user to the driver view after they register.
  final VoidCallback? onBecameDriver;

  /// Lets tests fix the time.
  final DateTime Function() clock;

  const DriverDashboardScreen({
    super.key,
    required this.user,
    required this.repository,
    required this.onOpenEarnings,
    required this.onCreateTrip,
    required this.onOpenAccount,
    this.onBecameDriver,
    this.clock = DateTime.now,
  });

  @override
  State<DriverDashboardScreen> createState() => _DriverDashboardScreenState();
}

class _DriverDashboardScreenState extends State<DriverDashboardScreen> {
  late Future<_Dashboard> _future = _load();

  Future<_Dashboard> _load() async {
    // Read before the first await, while the context is sure to be mounted.
    final trips = AppServices.of(context).trips;
    final driver = await widget.repository.myProfile();
    if (driver == null) return const _Dashboard();
    final today = widget.clock();
    final results = await Future.wait([
      widget.repository.earnings(from: isoDate(today.subtract(const Duration(days: 6))), to: isoDate(today)),
      trips.myTrips(),
    ]);
    final upcoming = (results[1] as List<Trip>).where((t) => t.isUpcoming || t.isActive).toList()
      ..sort((a, b) => a.departureTime.compareTo(b.departureTime));
    return _Dashboard(driver: driver, lastWeek: results[0] as DriverEarnings, upcoming: upcoming);
  }

  Future<void> _reload() async {
    final future = _load();
    setState(() => _future = future);
    await future.then((_) {}, onError: (_) {});
  }

  Future<void> _push(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) _reload();
  }

  Future<void> _register() async {
    final registered = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => BecomeDriverScreen(repository: widget.repository)),
    );
    if (registered != true) return;
    widget.onBecameDriver?.call();
    if (mounted) _reload();
  }

  void _openTrip(Trip trip) =>
      _push(trip.isActive ? ActiveTripScreen(tripId: trip.id) : DriverTripDetailScreen(tripId: trip.id));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: FutureBuilder<_Dashboard>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const SkeletonDetail();
            if (snap.hasError) return ErrorView(error: snap.error!, onRetry: _reload);
            return RefreshIndicator(onRefresh: _reload, child: _body(snap.data!));
          },
        ),
      ),
    );
  }

  Widget _body(_Dashboard data) {
    final driver = data.driver;
    final week = data.lastWeek;
    final next = data.upcoming.isEmpty ? null : data.upcoming.first;
    final later = data.upcoming.skip(1).take(2).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, AppSpacing.xl),
      children: [
        _Greeting(
          user: widget.user,
          now: widget.clock(),
          onOpenNotifications: () => _push(const NotificationsScreen()),
          onOpenAccount: widget.onOpenAccount,
        ),
        const SizedBox(height: AppSpacing.lg),
        if (driver == null)
          _Invitation(onRegister: _register)
        else ...[
          if (_setupMessage(driver) case final message?) ...[
            _SetupCard(
              message: message,
              onTap: () => _push(DriverVerificationScreen(repository: widget.repository)),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          if (week != null) _EarningsCard(earnings: week, onTap: widget.onOpenEarnings),
          const SizedBox(height: AppSpacing.md),
          if (next == null)
            _NoTrips(onCreateTrip: widget.onCreateTrip)
          else
            _NextTripCard(trip: next, onOpen: () => _openTrip(next)),
          if (later.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            DriverSectionHeader('Upcoming', action: 'See all', onAction: () => _push(const DriverTripsScreen())),
            for (final trip in later) ...[
              _UpcomingRow(trip: trip, onTap: () => _openTrip(trip)),
              const SizedBox(height: AppSpacing.sm),
            ],
          ],
        ],
      ],
    );
  }

  /// What still stops this driver from offering trips, or null when nothing does.
  String? _setupMessage(DriverProfile driver) {
    if (driver.accountStatus != 'ACTIVE') return 'Your driver account is not active. Contact support for help.';
    if (driver.verification == 'REJECTED') return 'Your application needs changes. See what to fix.';
    if (driver.verification != 'APPROVED') {
      final uploaded = driverDocumentTypes.where((t) => driver.documents.any((d) => d.type == t)).length;
      final missing = driverDocumentTypes.length - uploaded;
      return missing > 0
          ? 'Upload $missing more ${missing == 1 ? 'document' : 'documents'} to finish your application.'
          : 'An admin is checking your documents.';
    }
    final hasVehicle = AppServices.of(context).driverVehicleId != null;
    return hasVehicle ? null : 'Add a vehicle and get it approved to start offering trips.';
  }
}

class _Greeting extends StatelessWidget {
  final AppUser user;
  final DateTime now;
  final VoidCallback onOpenNotifications;
  final VoidCallback onOpenAccount;
  const _Greeting({
    required this.user,
    required this.now,
    required this.onOpenNotifications,
    required this.onOpenAccount,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(formatDate(now), style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
          const SizedBox(height: 2),
          Semantics(
            header: true,
            child: Text(
              '${greetingFor(now)}, ${user.greetingName}',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
                color: colors.onPrimaryContainer,
              ),
            ),
          ),
        ]),
      ),
      IconButton.outlined(
        tooltip: 'Notifications',
        onPressed: onOpenNotifications,
        icon: const Icon(Icons.notifications_none),
      ),
      const SizedBox(width: AppSpacing.xs),
      Tooltip(
        message: 'Account',
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onOpenAccount,
          child: CircleAvatar(
            radius: 22,
            backgroundColor: colors.primary,
            child: Text(
              user.initials,
              style: theme.textTheme.titleSmall?.copyWith(color: colors.onPrimary, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ),
    ]);
  }
}

class _Invitation extends StatelessWidget {
  final VoidCallback onRegister;
  const _Invitation({required this.onRegister});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DriverCard(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(children: [
        const StateIcon(Icons.drive_eta_outlined),
        const SizedBox(height: AppSpacing.lg),
        Text('Earn from your empty seats', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Register as a driver with your licence and ID. Once an admin approves you, you can offer trips.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: AppSpacing.lg),
        FilledButton(onPressed: onRegister, child: const Text('Become a driver')),
      ]),
    );
  }
}

class _SetupCard extends StatelessWidget {
  final String message;
  final VoidCallback onTap;
  const _SetupCard({required this.message, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final tone = AppStatusColors.of(context, StatusTone.warning);
    return Material(
      color: tone.background,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(children: [
            Icon(Icons.warning_amber_rounded, color: tone.foreground),
            const SizedBox(width: AppSpacing.md),
            Expanded(child: Text(message, style: Theme.of(context).textTheme.bodyMedium)),
            Icon(Icons.chevron_right, color: tone.foreground),
          ]),
        ),
      ),
    );
  }
}

class _EarningsCard extends StatelessWidget {
  final DriverEarnings earnings;
  final VoidCallback onTap;
  const _EarningsCard({required this.earnings, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final trips = earnings.completedTrips;
    return Material(
      color: colors.onPrimaryContainer,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Earned in the last 7 days',
                    style: theme.textTheme.bodySmall?.copyWith(color: colors.primaryContainer)),
                Text(
                  formatLkr(earnings.seatEarnings),
                  style: theme.textTheme.headlineSmall?.copyWith(color: colors.onPrimary, fontWeight: FontWeight.w800),
                ),
                Text(
                  '$trips ${trips == 1 ? 'trip' : 'trips'} completed',
                  style: theme.textTheme.bodySmall?.copyWith(color: colors.primaryContainer),
                ),
              ]),
            ),
            Text('Earnings',
                style:
                    theme.textTheme.labelLarge?.copyWith(color: colors.primaryContainer, fontWeight: FontWeight.w700)),
            Icon(Icons.chevron_right, color: colors.primaryContainer),
          ]),
        ),
      ),
    );
  }
}

/// Seats booked on the busiest part of the route.
int _seatsBooked(Trip trip) => trip.legs.isEmpty ? 0 : trip.legs.map((l) => l.seatsReserved).reduce(math.max);

String _route(Trip trip) => '${trip.originName ?? trip.stops.first.name} → '
    '${trip.destinationName ?? trip.stops.last.name}';

class _NextTripCard extends StatelessWidget {
  final Trip trip;
  final VoidCallback onOpen;
  const _NextTripCard({required this.trip, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final booked = _seatsBooked(trip);
    final label = trip.isActive
        ? 'On the road now'
        : trip.status == TripStatus.draft
            ? 'Draft · ${formatDateTime(trip.departureTime)}'
            : 'Next trip · ${formatDateTime(trip.departureTime)}';
    return DriverCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(label,
                style: theme.textTheme.labelLarge?.copyWith(color: colors.primary, fontWeight: FontWeight.w700)),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: colors.secondaryContainer, borderRadius: BorderRadius.circular(999)),
            child: Text(
              trip.pricingMode == PricingMode.auction ? 'Auction' : 'Fixed',
              style: theme.textTheme.labelMedium?.copyWith(color: colors.onSecondaryContainer),
            ),
          ),
        ]),
        const SizedBox(height: AppSpacing.sm),
        Text(_route(trip),
            style:
                theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: colors.onPrimaryContainer)),
        const SizedBox(height: AppSpacing.sm),
        Row(children: [
          _SeatDots(booked: booked, offered: trip.seatsOffered),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              '$booked of ${trip.seatsOffered} booked · ${formatLkr(trip.basePriceCents)} a seat',
              style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
            ),
          ),
        ]),
        const SizedBox(height: AppSpacing.md),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: onOpen,
            child: Text(trip.isActive ? 'Continue trip' : 'Open trip'),
          ),
        ),
      ]),
    );
  }
}

class _SeatDots extends StatelessWidget {
  final int booked;
  final int offered;
  const _SeatDots({required this.booked, required this.offered});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < offered; i++)
          Container(
            width: 20,
            height: 20,
            margin: const EdgeInsets.only(right: 4),
            decoration: BoxDecoration(
              color: i < booked ? colors.primary : null,
              border: i < booked ? null : Border.all(color: colors.outline, width: 2),
              borderRadius: BorderRadius.circular(6),
            ),
          ),
      ]),
    );
  }
}

class _NoTrips extends StatelessWidget {
  final VoidCallback onCreateTrip;
  const _NoTrips({required this.onCreateTrip});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DriverCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('No trips coming up', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Driving between cities soon? Offer your empty seats.',
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: AppSpacing.md),
        FilledButton.icon(onPressed: onCreateTrip, icon: const Icon(Icons.add), label: const Text('Create trip')),
      ]),
    );
  }
}

class _UpcomingRow extends StatelessWidget {
  final Trip trip;
  final VoidCallback onTap;
  const _UpcomingRow({required this.trip, required this.onTap});

  static const _months = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final d = trip.departureTime;
    return DriverCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm + 2),
      child: Row(children: [
        SizedBox(
          width: 44,
          child: Column(children: [
            Text('${d.day}',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800, color: colors.onPrimaryContainer)),
            Text(_months[d.month - 1], style: theme.textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant)),
          ]),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_route(trip), style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
            Text(
              '${formatTime(d)} · ${_seatsBooked(trip)} of ${trip.seatsOffered} booked',
              style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
            ),
          ]),
        ),
        Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
      ]),
    );
  }
}
