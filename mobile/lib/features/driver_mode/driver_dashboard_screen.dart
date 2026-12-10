import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/api_client.dart';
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
import '../vehicle/vehicle.dart' show noUsableVehicleMessage;
import 'widgets/driver_mode_widgets.dart';
import 'widgets/driver_tips_carousel.dart';

/// What the driver home shows. [driver] is null until the user registers as a driver.
class _Dashboard {
  final DriverProfile? driver;
  final DriverEarnings? lastWeek;
  final List<Trip> upcoming;

  /// True when the driver has not added any vehicle yet.
  final bool noVehicle;
  const _Dashboard({this.driver, this.lastWeek, this.upcoming = const [], this.noVehicle = false});
}

/// The first driver tab: a greeting, the last 7 days' earnings, the next trip and the ones after it.
/// Someone who picked Driver at sign-up but has not registered yet sees the invitation to register.
class DriverDashboardScreen extends StatefulWidget {
  final AppUser user;
  final DriverRepository repository;

  /// Opens the Earnings tab.
  final VoidCallback onOpenEarnings;

  /// Opens the Account tab when the avatar is tapped.
  final VoidCallback onOpenAccount;

  /// Lets the app switch this user to the driver view after they register.
  final VoidCallback? onBecameDriver;

  /// The app changes this each time the Home tab is opened again, so the page loads afresh.
  final int refreshKey;

  /// Lets tests fix the time.
  final DateTime Function() clock;

  const DriverDashboardScreen({
    super.key,
    required this.user,
    required this.repository,
    required this.onOpenEarnings,
    required this.onOpenAccount,
    this.onBecameDriver,
    this.refreshKey = 0,
    this.clock = DateTime.now,
  });

  @override
  State<DriverDashboardScreen> createState() => _DriverDashboardScreenState();
}

/// The message for a driver with no vehicle at all. Any other vehicle message means one was added.
final _noVehicles = noUsableVehicleMessage(const []);

/// Shown on the earnings card until the first earnings come in.
const _noEarnings = DriverEarnings(
  currency: 'LKR',
  seatEarnings: 0,
  cargoEarnings: 0,
  platformFees: 0,
  paidOut: 0,
  pendingPayout: 0,
  completedTrips: 0,
);

class _DriverDashboardScreenState extends State<DriverDashboardScreen> {
  late Future<_Dashboard> _future = _load();

  @override
  void didUpdateWidget(DriverDashboardScreen old) {
    super.didUpdateWidget(old);
    if (old.refreshKey != widget.refreshKey) _reload();
  }

  Future<_Dashboard> _load() async {
    // Read before the first await, while the context is sure to be mounted.
    final services = AppServices.of(context);
    final trips = services.trips;
    final driver = await widget.repository.myProfile();
    if (driver == null) return const _Dashboard();
    final today = widget.clock();
    final results = await Future.wait([
      widget.repository.earnings(from: isoDate(today.subtract(const Duration(days: 6))), to: isoDate(today)),
      trips.myTrips(),
      // Loads the vehicles again, so one added or approved since shows up here and in Create trip.
      services.checkDriverVehicle?.call() ?? Future.value(services.driverVehicleId == null ? _noVehicles : null),
    ]);
    final upcoming = (results[1] as List<Trip>).where((t) => t.isUpcoming || t.isActive).toList()
      ..sort((a, b) => a.departureTime.compareTo(b.departureTime));
    return _Dashboard(
      driver: driver,
      lastWeek: results[0] as DriverEarnings,
      upcoming: upcoming,
      noVehicle: results[2] == _noVehicles,
    );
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

  /// The documents notice for someone not registered yet: the details form comes first, then documents.
  Future<void> _openDocuments(DriverProfile? driver) async {
    if (driver == null) {
      final registered = await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => BecomeDriverScreen(repository: widget.repository)),
      );
      if (registered != true || !mounted) return;
      widget.onBecameDriver?.call();
    }
    if (mounted) await _push(DriverVerificationScreen(repository: widget.repository));
  }

  void _openTrip(Trip trip) =>
      _push(trip.isActive ? ActiveTripScreen(tripId: trip.id) : DriverTripDetailScreen(tripId: trip.id));

  Future<void> _openVehicles() async {
    await Navigator.of(context).pushNamed('/vehicles');
    if (mounted) _reload();
  }

  Future<void> _startTrip(Trip trip) async {
    final ok = await confirmDialog(
      context,
      title: 'Start this trip?',
      message: '${_route(trip)}. Passengers see that you are on the way.',
      confirmLabel: 'Start trip',
    );
    if (!ok || !mounted) return;
    try {
      await AppServices.of(context).trips.start(trip.id);
      if (mounted) await _push(ActiveTripScreen(tripId: trip.id));
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    }
  }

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
    final later = data.upcoming.skip(1).take(3).toList();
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
        if (driver == null) ...[
          // A new driver: two things to do before offering trips.
          _SetupCard(
            icon: Icons.badge_outlined,
            title: 'Verify your driver details',
            message: 'Add your licence, NIC and address so we can check them.',
            onTap: _register,
          ),
          const SizedBox(height: AppSpacing.sm),
          _SetupCard(
            icon: Icons.upload_file_outlined,
            title: 'Enter your document details',
            message: 'Upload your licence, NIC and vehicle papers for review.',
            onTap: () => _openDocuments(null),
          ),
          const SizedBox(height: AppSpacing.md),
        ] else if (_setupStep(driver) case (final title, final message)) ...[
          _SetupCard(
            icon: Icons.upload_file_outlined,
            title: title,
            message: message,
            onTap: () => _openDocuments(driver),
          ),
          const SizedBox(height: AppSpacing.md),
        ] else if (data.noVehicle) ...[
          _SetupCard(
            icon: Icons.directions_car_outlined,
            title: 'Add your vehicle',
            message: 'Add a vehicle and get it approved to start offering trips.',
            onTap: _openVehicles,
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (driver?.verification != 'APPROVED') ...[
          const _JoinPicture(),
          const SizedBox(height: AppSpacing.md),
        ],
        _EarningsCard(earnings: week ?? _noEarnings, onTap: widget.onOpenEarnings),
        const SizedBox(height: AppSpacing.md),
        const DriverTipsCarousel(),
        const SizedBox(height: AppSpacing.md),
        if (next == null)
          const _NoTrips()
        else
          _NextTripCard(
            trip: next,
            now: widget.clock(),
            onPassengers: () => _push(DriverTripDetailScreen(tripId: next.id)),
            onStart: () => next.isActive ? _openTrip(next) : _startTrip(next),
            onOpen: () => _openTrip(next),
          ),
        if (later.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          DriverSectionHeader('Upcoming', action: 'See all', onAction: () => _push(const DriverTripsScreen())),
          for (final trip in later) ...[
            _UpcomingRow(trip: trip, onTap: () => _openTrip(trip)),
            const SizedBox(height: AppSpacing.sm),
          ],
        ],
      ],
    );
  }

  /// What still stops this driver from offering trips, as a title and message, or null when nothing does.
  (String, String)? _setupStep(DriverProfile driver) {
    if (driver.accountStatus != 'ACTIVE') {
      return ('Account not active', 'Your driver account is not active. Contact support for help.');
    }
    if (driver.verification == 'REJECTED') {
      return ('Fix your application', 'Your application needs changes. See what to fix.');
    }
    if (driver.verification != 'APPROVED') {
      final uploaded = driverDocumentTypes.where((t) => driver.documents.any((d) => d.type == t)).length;
      final missing = driverDocumentTypes.length - uploaded;
      return missing > 0
          ? (
              'Enter your document details',
              'Upload $missing more ${missing == 1 ? 'document' : 'documents'} to finish your application.',
            )
          : ('Documents in review', 'An admin is checking your documents.');
    }
    return null;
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

/// "Join RideShare, earn more money": shown until the driver is approved.
class _JoinPicture extends StatelessWidget {
  const _JoinPicture();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: 'Join RideShare and earn more money. A driver follows the route on the app.',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: AspectRatio(
          aspectRatio: 1466 / 1073,
          child: Image.asset('assets/images/home/driver_join.webp', fit: BoxFit.cover, excludeFromSemantics: true),
        ),
      ),
    );
  }
}

/// A step the driver still has to finish, as a tappable notice.
class _SetupCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final VoidCallback onTap;
  const _SetupCard({required this.icon, required this.title, required this.message, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: theme.colorScheme.surface, borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: tone.foreground, size: 22),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(message, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              ]),
            ),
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

/// "Today 13:00", "Tomorrow 07:30" or "Fri, 12 Dec 07:30".
String _when(DateTime at, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(at.year, at.month, at.day);
  final days = day.difference(today).inDays;
  final label = switch (days) {
    0 => 'Today',
    1 => 'Tomorrow',
    _ => formatDate(at).replaceFirst(RegExp(r' \d{4}$'), ''),
  };
  return '$label ${formatTime(at)}';
}

/// "in 4 h", "in 25 min" or "in 3 d".
String _startsIn(DateTime at, DateTime now) {
  final d = at.difference(now);
  if (d.isNegative || d.inMinutes < 1) return 'now';
  if (d.inMinutes < 60) return 'in ${d.inMinutes} min';
  if (d.inHours < 48) return 'in ${d.inHours} h';
  return 'in ${d.inDays} d';
}

class _NextTripCard extends StatelessWidget {
  final Trip trip;
  final DateTime now;
  final VoidCallback onPassengers;
  final VoidCallback onStart;
  final VoidCallback onOpen;
  const _NextTripCard({
    required this.trip,
    required this.now,
    required this.onPassengers,
    required this.onStart,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final booked = _seatsBooked(trip);
    final draft = trip.status == TripStatus.draft;
    final label = trip.isActive
        ? 'On the road now'
        : '${draft ? 'Draft' : 'Next trip'} · ${_when(trip.departureTime, now)} · '
            '${_startsIn(trip.departureTime, now)}';
    final buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
    return DriverCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.labelLarge?.copyWith(color: colors.primary, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: colors.secondaryContainer, borderRadius: BorderRadius.circular(999)),
            child: Text(
              trip.pricingMode == PricingMode.auction ? 'Auction' : 'Fixed',
              style:
                  theme.textTheme.labelMedium?.copyWith(color: colors.onPrimaryContainer, fontWeight: FontWeight.w700),
            ),
          ),
        ]),
        const SizedBox(height: AppSpacing.sm),
        Text(
          _route(trip),
          style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: colors.onPrimaryContainer),
        ),
        const SizedBox(height: AppSpacing.md),
        Semantics(
          label: '$booked of ${trip.seatsOffered} seats booked',
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              _SeatDots(booked: booked, offered: trip.seatsOffered),
              Text.rich(
                TextSpan(children: [
                  TextSpan(
                    text: '$booked of ${trip.seatsOffered}',
                    style: TextStyle(fontWeight: FontWeight.w700, color: colors.onSurface),
                  ),
                  TextSpan(text: ' booked · ${formatLkr(trip.basePriceCents * booked)}'),
                ]),
                style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (draft)
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: onOpen,
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44), shape: buttonShape),
              child: const Text('Open draft'),
            ),
          )
        else
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: onPassengers,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  shape: buttonShape,
                  side: BorderSide(color: colors.outlineVariant),
                ),
                child: const Text('Passengers'),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: FilledButton(
                onPressed: onStart,
                style: FilledButton.styleFrom(minimumSize: const Size(0, 44), shape: buttonShape),
                child: Text(trip.isActive ? 'Continue trip' : 'Start trip'),
              ),
            ),
          ]),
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
            width: 24,
            height: 24,
            margin: const EdgeInsets.only(right: 4),
            decoration: BoxDecoration(
              color: i < booked ? colors.primary : null,
              border: i < booked ? null : Border.all(color: colors.outline, width: 2),
              borderRadius: BorderRadius.circular(7),
            ),
          ),
      ]),
    );
  }
}

class _NoTrips extends StatelessWidget {
  const _NoTrips();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DriverCard(
      child: Row(children: [
        CircleAvatar(
          radius: 22,
          backgroundColor: colors.secondaryContainer,
          child: Icon(Icons.event_available_outlined, color: colors.primary),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('No trips coming up', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(
              'Driving between cities soon? Offer your empty seats from the Create trip tab.',
              style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
            ),
          ]),
        ),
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
              trip.pricingMode == PricingMode.auction
                  ? '${formatTime(d)} · Auction · ${_seatsBooked(trip)} of ${trip.seatsOffered} booked'
                  : '${formatTime(d)} · ${_seatsBooked(trip)} of ${trip.seatsOffered} booked',
              style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
            ),
          ]),
        ),
        Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
      ]),
    );
  }
}
