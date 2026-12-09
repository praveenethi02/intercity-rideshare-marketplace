import 'package:flutter/material.dart';

import '../../../core/api_client.dart';
import '../../../core/formatters.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/common_widgets.dart';
import '../data/booking_api.dart';
import '../data/booking_models.dart';
import '../widgets/booking_widgets.dart';
import 'booking_details_screen.dart';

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

/// "24 November 2026".
String formatLongDate(DateTime d) => '${d.day} ${_monthNames[d.month - 1]} ${d.year}';

/// Which list a booking belongs in.
enum ActivityTab { upcoming, completed, cancelled }

ActivityTab activityTabOf(Booking b) {
  if (b.isCancelled || b.tripStatus == 'CANCELLED') return ActivityTab.cancelled;
  if (b.tripStatus == 'COMPLETED') return ActivityTab.completed;
  return ActivityTab.upcoming;
}

/// The passenger's Activities tab: their rides as cards, under Upcoming, Completed and Cancelled.
class ActivitiesScreen extends StatefulWidget {
  final BookingApi api;
  const ActivitiesScreen({super.key, required this.api});

  @override
  State<ActivitiesScreen> createState() => _ActivitiesScreenState();
}

class _ActivitiesScreenState extends State<ActivitiesScreen> {
  late Future<List<BookingPage>> _future = _load();

  /// Pages of past bookings after the first one.
  final List<BookingPage> _morePast = [];
  bool _loadingMore = false;

  Future<List<BookingPage>> _load() =>
      Future.wait([widget.api.mine(BookingWhen.upcoming), widget.api.mine(BookingWhen.past)]);

  Future<void> _reload() async {
    final future = _load();
    setState(() {
      _future = future;
      _morePast.clear();
      _loadingMore = false;
    });
    await future.then((_) {}, onError: (_) {});
  }

  Future<void> _loadMore(int page) async {
    final list = _future;
    setState(() => _loadingMore = true);
    try {
      final next = await widget.api.mine(BookingWhen.past, page: page);
      if (mounted && identical(list, _future)) setState(() => _morePast.add(next));
    } catch (e) {
      if (mounted) showSnack(context, e is ApiException ? e.message : '$e');
    } finally {
      if (mounted && identical(list, _future)) setState(() => _loadingMore = false);
    }
  }

  Future<void> _open(Booking booking) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => BookingDetailsScreen(api: widget.api, bookingId: booking.id)),
    );
    if (mounted) await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: colors.surfaceContainerLowest,
        appBar: AppBar(
          title: Text(
            'Your activities',
            style:
                theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700, color: colors.onPrimaryContainer),
          ),
          centerTitle: false,
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelStyle: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            unselectedLabelColor: colors.onSurfaceVariant,
            indicatorWeight: 3,
            tabs: const [Tab(text: 'Upcoming'), Tab(text: 'Completed'), Tab(text: 'Cancelled')],
          ),
        ),
        body: FutureBuilder<List<BookingPage>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const SkeletonList();
            if (snap.hasError) return ErrorView(error: snap.error!, onRetry: _reload);
            final pages = [...snap.data!, ..._morePast];
            final lastPast = _morePast.isEmpty ? snap.data![1] : _morePast.last;
            // A booking made while paging can come twice, so keep one of each.
            final all = {
              for (final page in pages)
                for (final b in page.items) b.id: b,
            }.values.toList();
            List<Booking> of(ActivityTab tab) {
              final list = all.where((b) => activityTabOf(b) == tab).toList();
              list.sort((a, b) => tab == ActivityTab.upcoming
                  ? a.departureTime.compareTo(b.departureTime)
                  : b.departureTime.compareTo(a.departureTime));
              return list;
            }

            Widget list(ActivityTab tab, String empty) => _ActivityList(
                  bookings: of(tab),
                  emptyMessage: empty,
                  onRefresh: _reload,
                  onOpen: _open,
                  loadMore: tab == ActivityTab.upcoming || !lastPast.hasMore
                      ? null
                      : _loadingMore
                          ? () {}
                          : () => _loadMore(lastPast.page + 1),
                  loadingMore: _loadingMore,
                );

            return TabBarView(children: [
              list(ActivityTab.upcoming, 'No upcoming rides.\nFind a ride from Home to book a seat.'),
              list(ActivityTab.completed, 'Your completed rides will show here.'),
              list(ActivityTab.cancelled, 'No cancelled rides.'),
            ]);
          },
        ),
      ),
    );
  }
}

class _ActivityList extends StatelessWidget {
  final List<Booking> bookings;
  final String emptyMessage;
  final Future<void> Function() onRefresh;
  final ValueChanged<Booking> onOpen;
  final VoidCallback? loadMore;
  final bool loadingMore;
  const _ActivityList({
    required this.bookings,
    required this.emptyMessage,
    required this.onRefresh,
    required this.onOpen,
    required this.loadMore,
    required this.loadingMore,
  });

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: bookings.isEmpty && loadMore == null
          ? ListView(children: [
              const SizedBox(height: 80),
              EmptyView(icon: Icons.event_note_outlined, message: emptyMessage),
            ])
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, AppSpacing.xxl),
              itemCount: bookings.length + (loadMore == null ? 0 : 1),
              separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.lg),
              itemBuilder: (_, i) {
                if (i == bookings.length) {
                  return OutlinedButton(
                    onPressed: loadingMore ? null : loadMore,
                    child: Text(loadingMore ? 'Loading…' : 'Load more'),
                  );
                }
                return ActivityCard(booking: bookings[i], onOpen: () => onOpen(bookings[i]));
              },
            ),
    );
  }
}

/// One ride: when, its status, the pickup and drop with their times, and the price.
class ActivityCard extends StatelessWidget {
  final Booking booking;
  final VoidCallback onOpen;
  const ActivityCard({super.key, required this.booking, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final b = booking;
    final (status, tone) = bookingStatus(b);
    final toneColor = AppStatusColors.of(context, tone).foreground;
    final muted = theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant);
    final divider = Divider(height: AppSpacing.xl, color: colors.outlineVariant);
    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg + 2),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: colors.secondaryContainer,
                child: Icon(Icons.directions_car_rounded, color: colors.primary, size: 22),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Ride', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                  Text(
                    '${b.reference} · ${b.seats} ${b.seats == 1 ? 'seat' : 'seats'}',
                    style: muted,
                    overflow: TextOverflow.ellipsis,
                  ),
                ]),
              ),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(formatLongDate(b.departureTime), textAlign: TextAlign.end, style: theme.textTheme.bodyMedium),
                  Text(formatTime(b.departureTime), style: muted),
                ]),
              ),
            ]),
            divider,
            Row(children: [
              Icon(Icons.circle, size: 10, color: toneColor),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(status, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              ),
            ]),
            divider,
            _RoutePoint(
              name: b.pickup.name,
              time: b.pickup.plannedTime ?? b.departureTime,
              color: colors.primary,
              showLine: true,
            ),
            _RoutePoint(name: b.drop.name, time: b.drop.plannedTime, color: const Color(0xFFF08A24)),
            divider,
            Row(children: [
              TextButton(
                onPressed: onOpen,
                style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(48, 40)),
                child: const Text('Details'),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  formatLkr(b.totalCents),
                  textAlign: TextAlign.end,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              const Icon(Icons.payments_outlined, color: Color(0xFF2E9D5B)),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// A ringed dot with a place and its time, joined to the next point by a dotted line.
class _RoutePoint extends StatelessWidget {
  final String name;
  final DateTime? time;
  final Color color;
  final bool showLine;
  const _RoutePoint({required this.name, required this.time, required this.color, this.showLine = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final t = time;
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 24,
          child: Column(children: [
            const SizedBox(height: 2),
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color.withValues(alpha: 0.2),
                border: Border.all(color: color, width: 4),
              ),
            ),
            if (showLine)
              Expanded(
                child: CustomPaint(painter: _DashedLine(colors.outline), child: const SizedBox(width: 2)),
              ),
          ]),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: showLine ? AppSpacing.md : 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyLarge),
              if (t != null)
                Text(formatTime(t), style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant)),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _DashedLine extends CustomPainter {
  final Color color;
  const _DashedLine(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    final x = size.width / 2;
    for (var y = 4.0; y < size.height - 2; y += 6) {
      canvas.drawLine(Offset(x, y), Offset(x, y + 3), paint);
    }
  }

  @override
  bool shouldRepaint(_DashedLine old) => old.color != color;
}
