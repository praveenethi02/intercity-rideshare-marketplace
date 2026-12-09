import 'package:flutter/material.dart';

import '../../../../core/formatters.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/common_widgets.dart';
import '../../data/towns.dart';
import '../../models/search.dart';
import '../../models/trip.dart';
import '../../models/trip_draft.dart';
import '../shared/stop_picker_screen.dart';
import 'search_results_screen.dart';

/// Passenger: finding a ride in two steps (SCRUM-68). First where from, where to and when, then
/// how many seats, the price type and how far to go for the pickup.
class SearchTripsScreen extends StatefulWidget {
  /// Start values, e.g. from a deep link or a test.
  final TripStop? initialFrom;
  final TripStop? initialTo;

  /// The search history of this app session. Tests pass their own.
  final RecentSearches? recentSearches;

  const SearchTripsScreen({super.key, this.initialFrom, this.initialTo, this.recentSearches});

  /// Shown when the start and the end are the same place.
  static const samePlaceMessage = 'Start and destination are the same place. Choose two different places.';

  @override
  State<SearchTripsScreen> createState() => _SearchTripsScreenState();
}

class _SearchTripsScreenState extends State<SearchTripsScreen> {
  late TripStop? _from = widget.initialFrom;
  late TripStop? _to = widget.initialTo;
  DateTime _date = _today().add(const Duration(days: 1));
  int _seats = 1;
  String? _mode; // null = any
  double _radiusKm = 5;

  /// 0: where and when. 1: seats and filters.
  int _step = 0;

  RecentSearches get _recent => widget.recentSearches ?? RecentSearches.instance;

  static DateTime _today() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  bool get _samePlace => _from != null && _to != null && isSamePlace(_from!, _to!);

  Future<void> _pick(bool isFrom) async {
    final other = isFrom ? _to : _from;
    final stop = await StopPickerScreen.open(
      context,
      title: isFrom ? 'Where from?' : 'Where to?',
      exclude: other == null ? const [] : [other.name],
    );
    if (stop == null || !mounted) return;
    setState(() {
      if (isFrom) {
        _from = stop;
      } else {
        _to = stop;
      }
    });
    if (_samePlace) showSnack(context, SearchTripsScreen.samePlaceMessage);
  }

  void _swap() => setState(() {
        final f = _from;
        _from = _to;
        _to = f;
      });

  Future<void> _pickDate() async {
    final today = _today();
    final d = await showDatePicker(
      context: context,
      initialDate: _date.isBefore(today) ? today : _date,
      firstDate: today,
      lastDate: today.add(const Duration(days: TripRules.maxDaysAhead)),
    );
    if (d != null) setState(() => _date = d);
  }

  /// Fills the form from a recent search. Its date is kept only if it is not in the past.
  void _useRecent(SearchQuery q) => setState(() {
        _from = q.from;
        _to = q.to;
        _seats = q.seats;
        _mode = q.pricingMode;
        _radiusKm = q.radiusKm ?? 5;
        if (!q.date.isBefore(_today())) _date = q.date;
      });

  /// Checks the places, then goes to the second step.
  bool _placesReady() {
    if (_from == null || _to == null) {
      showSnack(context, 'Choose where you start and where you are going');
      return false;
    }
    if (_samePlace) {
      showSnack(context, SearchTripsScreen.samePlaceMessage);
      return false;
    }
    return true;
  }

  void _next() {
    if (_placesReady()) setState(() => _step = 1);
  }

  void _search() {
    if (!_placesReady()) return;
    final query = SearchQuery(
      from: _from!,
      to: _to!,
      date: _date,
      seats: _seats,
      pricingMode: _mode,
      radiusKm: _radiusKm,
    );
    setState(() => _recent.add(query));
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => SearchResultsScreen(query: query)));
  }

  Widget _placeTile(String label, TripStop? stop, IconData icon, VoidCallback onTap) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return ListTile(
      leading: Icon(icon, color: colors.primary),
      title: Text(
        stop?.name ?? label,
        style: stop == null
            ? TextStyle(color: colors.onSurfaceVariant)
            : theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: colors.onPrimaryContainer),
      ),
      subtitle: stop == null ? null : Text(label),
      onTap: onTap,
    );
  }

  Widget _heading(String text) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xl, bottom: AppSpacing.sm),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
          color: theme.colorScheme.onPrimaryContainer,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _step = 0);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Find a ride')),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.sm),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                'Step ${_step + 1} of 2 · ${_step == 0 ? 'Where and when' : 'Seats and options'}',
                style: theme.textTheme.labelLarge?.copyWith(color: colors.primary, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: AppSpacing.sm),
              Semantics(
                label: 'Step ${_step + 1} of 2',
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: (_step + 1) / 2),
                    duration: const Duration(milliseconds: 250),
                    builder: (_, v, __) => LinearProgressIndicator(value: v, minHeight: 6),
                  ),
                ),
              ),
            ]),
          ),
          Expanded(child: _step == 0 ? _whereAndWhen() : _seatsAndOptions()),
        ]),
      ),
    );
  }

  Widget _whereAndWhen() {
    final theme = Theme.of(context);
    final today = _today();
    final tomorrow = today.add(const Duration(days: 1));
    bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
    final otherDay = !sameDay(_date, today) && !sameDay(_date, tomorrow);
    final recent = _recent.items;
    return ListView(padding: AppSpacing.screen, children: [
      Text(
        'Where are you going?',
        style: theme.textTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w800,
          color: theme.colorScheme.onPrimaryContainer,
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      AppCard(
        padding: EdgeInsets.zero,
        child: Column(children: [
          _placeTile('Where from?', _from, Icons.trip_origin, () => _pick(true)),
          Row(children: [
            const Expanded(child: Divider(indent: 56)),
            IconButton(tooltip: 'Swap start and destination', onPressed: _swap, icon: const Icon(Icons.swap_vert)),
          ]),
          _placeTile('Where to?', _to, Icons.flag, () => _pick(false)),
        ]),
      ),
      if (_samePlace)
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm),
          child: Text(
            SearchTripsScreen.samePlaceMessage,
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
          ),
        ),
      _heading('When'),
      Wrap(spacing: AppSpacing.sm, runSpacing: AppSpacing.sm, children: [
        ChoiceChip(
          label: const Text('Today'),
          selected: sameDay(_date, today),
          onSelected: (_) => setState(() => _date = today),
        ),
        ChoiceChip(
          label: const Text('Tomorrow'),
          selected: sameDay(_date, tomorrow),
          onSelected: (_) => setState(() => _date = tomorrow),
        ),
        ChoiceChip(
          avatar: const Icon(Icons.calendar_today, size: 18),
          label: Text(otherDay ? formatDate(_date) : 'Pick a date'),
          tooltip: 'Choose a date',
          selected: otherDay,
          showCheckmark: false,
          onSelected: (_) => _pickDate(),
        ),
      ]),
      const SizedBox(height: AppSpacing.xl),
      FilledButton.icon(
        onPressed: _next,
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), shape: const StadiumBorder()),
        icon: const Icon(Icons.arrow_forward),
        label: const Text('Next'),
      ),
      if (recent.isNotEmpty) ...[
        SectionTitle(
          'Recent searches',
          trailing: TextButton(
            onPressed: () => setState(_recent.clear),
            child: const Text('Clear'),
          ),
        ),
        for (final q in recent)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: AppCard(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
              onTap: () => _useRecent(q),
              child: Row(children: [
                Icon(Icons.history, color: theme.colorScheme.onSurfaceVariant),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${q.from.name} → ${q.to.name}', style: theme.textTheme.titleSmall),
                    Text(
                      '${formatDate(q.date)} · ${q.seats} seat${q.seats > 1 ? 's' : ''}',
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ]),
                ),
              ]),
            ),
          ),
      ],
      const SectionTitle('Popular routes'),
      Wrap(spacing: AppSpacing.sm, runSpacing: AppSpacing.sm, children: [
        for (final pair in const [
          ['Colombo Fort', 'Kandy'],
          ['Colombo Fort', 'Galle'],
          ['Kandy', 'Kurunegala'],
          ['Colombo Fort', 'Jaffna'],
        ])
          ActionChip(
            label: Text('${pair[0]} → ${pair[1]}'),
            onPressed: () => setState(() {
              _from = kTowns.firstWhere((t) => t.name == pair[0]);
              _to = kTowns.firstWhere((t) => t.name == pair[1]);
            }),
          ),
      ]),
    ]);
  }

  Widget _seatsAndOptions() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return ListView(padding: AppSpacing.screen, children: [
      AppCard(
        padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.sm, AppSpacing.md),
        child: Row(children: [
          Icon(Icons.route, color: colors.primary),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                '${_from!.name} → ${_to!.name}',
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              Text(formatDate(_date), style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
            ]),
          ),
          TextButton(onPressed: () => setState(() => _step = 0), child: const Text('Edit')),
        ]),
      ),
      _heading('Seats'),
      AppCard(
        padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.sm, AppSpacing.sm),
        child: Row(children: [
          const Expanded(child: Text('Passengers')),
          NumberStepper(value: _seats, max: 6, onChanged: (v) => setState(() => _seats = v)),
        ]),
      ),
      _heading('Price type'),
      SegmentedButton<String>(
        segments: const [
          ButtonSegment(value: 'ANY', label: Text('Any')),
          ButtonSegment(value: PricingMode.fixed, label: Text('Fixed')),
          ButtonSegment(value: PricingMode.auction, label: Text('Auction')),
        ],
        selected: {_mode ?? 'ANY'},
        showSelectedIcon: false,
        onSelectionChanged: (s) => setState(() => _mode = s.first == 'ANY' ? null : s.first),
      ),
      _heading('Pickup within ${_radiusKm.round()} km of me'),
      Slider(
        value: _radiusKm,
        min: 1,
        max: 30,
        divisions: 29,
        label: '${_radiusKm.round()} km',
        onChanged: (v) => setState(() => _radiusKm = v),
      ),
      const SizedBox(height: AppSpacing.lg),
      FilledButton.icon(
        onPressed: _search,
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), shape: const StadiumBorder()),
        icon: const Icon(Icons.search),
        label: const Text('Search rides'),
      ),
    ]);
  }
}
