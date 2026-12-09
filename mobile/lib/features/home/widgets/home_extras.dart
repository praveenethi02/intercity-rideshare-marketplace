import 'package:flutter/material.dart';

import '../../../core/formatters.dart';
import '../../../core/theme/app_spacing.dart';
import '../../bookings/bookings.dart';

typedef _Slide = ({String asset, String label});

const homeSlides = <_Slide>[
  (asset: 'assets/images/home/slide_traveller.png', label: 'A traveller with a bag books a ride on his phone'),
  (asset: 'assets/images/home/slide_car_sharing.png', label: 'Car sharing: a driver hands over the keys in the city'),
  (asset: 'assets/images/home/slide_arriving.png', label: 'A passenger waits as the app shows the car arriving soon'),
];

/// Pictures across the top of Home that the passenger swipes sideways, with dots under them.
class HomePictureCarousel extends StatefulWidget {
  const HomePictureCarousel({super.key});

  @override
  State<HomePictureCarousel> createState() => _HomePictureCarouselState();
}

class _HomePictureCarouselState extends State<HomePictureCarousel> {
  final _controller = PageController(viewportFraction: 0.9);
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(children: [
        LayoutBuilder(
          builder: (context, c) => SizedBox(
            // The pictures are about 3:2, so keep that shape on every phone width.
            height: (c.maxWidth * 0.9 - 12) / 1.5,
            child: PageView.builder(
              controller: _controller,
              itemCount: homeSlides.length,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (context, i) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Semantics(
                  image: true,
                  label: '${homeSlides[i].label}. Picture ${i + 1} of ${homeSlides.length}',
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: colors.surface),
                      child: Image.asset(homeSlides[i].asset, fit: BoxFit.cover, excludeFromSemantics: true),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        ExcludeSemantics(
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < homeSlides.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: i == _page ? 18 : 6,
                height: 6,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                decoration: BoxDecoration(
                  color: i == _page ? colors.primary : colors.outlineVariant,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}

/// "in 18 h", "in 25 min", "in 3 d" from [now] to [at].
String startsIn(DateTime at, DateTime now) {
  final d = at.difference(now);
  if (d.inMinutes < 1) return 'now';
  if (d.inMinutes < 60) return 'in ${d.inMinutes} min';
  if (d.inHours < 48) return 'in ${d.inHours} h';
  return 'in ${d.inDays} d';
}

/// The passenger's next confirmed ride as a navy card, or a nudge to find one.
class NextRideSection extends StatefulWidget {
  final BookingApi api;
  final VoidCallback onSeeAll;
  final VoidCallback onFindRide;
  final DateTime Function() clock;
  const NextRideSection({
    super.key,
    required this.api,
    required this.onSeeAll,
    required this.onFindRide,
    this.clock = DateTime.now,
  });

  @override
  State<NextRideSection> createState() => _NextRideSectionState();
}

class _NextRideSectionState extends State<NextRideSection> {
  late Future<Booking?> _next = _load();

  Future<Booking?> _load() async {
    final page = await widget.api.mine(BookingWhen.upcoming);
    final rides = page.items.where((b) => !b.isCancelled && b.tripStatus != 'CANCELLED').toList()
      ..sort((a, b) => a.departureTime.compareTo(b.departureTime));
    return rides.isEmpty ? null : rides.first;
  }

  Future<void> _open(Booking b) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => BookingDetailsScreen(api: widget.api, bookingId: b.id)),
    );
    if (mounted) setState(() => _next = _load());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return FutureBuilder<Booking?>(
      future: _next,
      builder: (context, snap) {
        // Home still works when the bookings cannot load, so a failure just hides the card.
        if (snap.connectionState != ConnectionState.done || snap.hasError) return const SizedBox.shrink();
        final ride = snap.data;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Your next ride',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                ),
              ),
              TextButton(onPressed: widget.onSeeAll, child: const Text('All trips')),
            ]),
            if (ride == null)
              Material(
                color: colors.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(color: colors.outlineVariant),
                ),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  leading: Icon(Icons.event_seat_outlined, color: colors.primary),
                  title: const Text('No rides booked yet'),
                  subtitle: const Text('Find a ride and book your seat.'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: widget.onFindRide,
                ),
              )
            else
              NextRideCard(booking: ride, now: widget.clock(), onTap: () => _open(ride)),
          ]),
        );
      },
    );
  }
}

class NextRideCard extends StatelessWidget {
  final Booking booking;
  final DateTime now;
  final VoidCallback onTap;
  const NextRideCard({super.key, required this.booking, required this.now, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final b = booking;
    const light = Color(0xFFD8E3FF);
    final leave = b.pickup.plannedTime ?? b.departureTime;
    final arrive = b.drop.plannedTime;
    final day = formatDate(leave).replaceFirst(RegExp(r' \d{4}$'), '');
    final onTheWay = b.tripStatus == 'IN_PROGRESS';
    final timeStyle = theme.textTheme.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w800);
    final placeStyle = theme.textTheme.bodySmall?.copyWith(color: light);
    return Material(
      color: colors.onPrimaryContainer,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(
                child: Text(
                  '$day · ${startsIn(leave, now)}',
                  style: theme.textTheme.bodyMedium?.copyWith(color: light, fontWeight: FontWeight.w600),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: onTheWay ? const Color(0xFFFFE2A8) : const Color(0xFFD7F5E5),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  onTheWay ? 'On the way' : 'Confirmed',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: onTheWay ? const Color(0xFF7A4B00) : const Color(0xFF0B6B47),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ]),
            const SizedBox(height: AppSpacing.md),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                flex: 3,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  FittedBox(fit: BoxFit.scaleDown, child: Text(formatTime(leave), style: timeStyle)),
                  Text(b.pickup.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: placeStyle),
                ]),
              ),
              Expanded(
                flex: 2,
                child: Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Column(children: [
                    if (arrive != null)
                      Text(
                        formatDuration(arrive.difference(leave)),
                        style: theme.textTheme.labelSmall?.copyWith(color: light),
                      ),
                    const SizedBox(height: 4),
                    Row(children: [
                      const Icon(Icons.circle, size: 6, color: light),
                      Expanded(child: Container(height: 1.5, color: light.withValues(alpha: 0.5))),
                      const Icon(Icons.circle, size: 6, color: light),
                    ]),
                  ]),
                ),
              ),
              Expanded(
                flex: 3,
                child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(arrive == null ? '--:--' : formatTime(arrive), style: timeStyle),
                  ),
                  Text(
                    b.drop.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: placeStyle,
                  ),
                ]),
              ),
            ]),
            Divider(height: AppSpacing.xl, color: light.withValues(alpha: 0.2)),
            Row(children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: Colors.white.withValues(alpha: 0.15),
                child: const Icon(Icons.event_seat, size: 16, color: Colors.white),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  '${b.seats} ${b.seats == 1 ? 'seat' : 'seats'} · ${b.reference}',
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(color: light),
                ),
              ),
              Text(
                formatLkr(b.totalCents),
                style: theme.textTheme.titleSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}
