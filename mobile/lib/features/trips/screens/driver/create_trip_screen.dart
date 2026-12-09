import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/api_client.dart';
import '../../../../core/app_services.dart';
import '../../../../core/formatters.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/common_widgets.dart';
import '../../data/towns.dart';
import '../../models/saved_route.dart';
import '../../models/trip.dart';
import '../../models/trip_draft.dart';
import '../shared/stop_picker_screen.dart';
import 'driver_trip_detail_screen.dart';
import 'saved_routes_screen.dart';

/// One page to offer a trip: route and stops, when it leaves, seats, how passengers pay, then
/// Save draft or Publish trip. Works as the driver's Create trip tab and as a page opened from
/// My trips or a saved route.
class CreateTripScreen extends StatefulWidget {
  /// Optional: start from a saved route.
  final SavedRoute? fromSavedRoute;
  const CreateTripScreen({super.key, this.fromSavedRoute});

  @override
  State<CreateTripScreen> createState() => _CreateTripScreenState();
}

class _CreateTripScreenState extends State<CreateTripScreen> {
  bool _saving = false;

  late List<TripStop> _stops;
  late DateTime _departure;
  DateTime? _arrival;

  String _mode = PricingMode.fixed;
  int _seats = 3;
  final _priceCtrl = TextEditingController();
  bool _cargo = false;
  final _cargoCtrl = TextEditingController(text: '50');
  final _notesCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    _reset();
  }

  /// The empty form: Colombo Fort to Kandy, or the saved route, leaving tomorrow at 06:00.
  void _reset() {
    _stops = widget.fromSavedRoute?.stops.toList() ?? [kTowns[0], kTowns[8]];
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    _departure = DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 6, 0);
    _arrival = null;
    _mode = PricingMode.fixed;
    final max = AppServices.of(context).maxSeatsToOffer;
    _seats = 3 > max ? max : 3;
    _priceCtrl.clear();
    _cargo = false;
    _notesCtrl.clear();
  }

  @override
  void dispose() {
    _priceCtrl.dispose();
    _cargoCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  /// The first problem that stops the trip from being saved, or null.
  String? _problem() =>
      TripRules.checkStops(_stops) ??
      TripRules.checkDeparture(_departure, DateTime.now()) ??
      TripRules.checkArrival(_arrival, _departure) ??
      (_formKey.currentState?.validate() == false ? 'Fix the highlighted fields' : null);

  TripDraft _buildDraft(String vehicleId) => TripDraft(
        vehicleId: vehicleId,
        pricingMode: _mode,
        departureTime: _departure,
        estArrivalTime: _arrival,
        seatsOffered: _seats,
        basePriceCents: parseLkrToCents(_priceCtrl.text) ?? 0,
        allowsCargo: _cargo,
        cargoCapacityKg: _cargo ? double.tryParse(_cargoCtrl.text) : null,
        notes: _notesCtrl.text,
        stops: _stops,
      );

  Future<void> _save({required bool publish}) async {
    final problem = _problem();
    if (problem != null) {
      showSnack(context, problem);
      return;
    }
    final services = AppServices.of(context);
    final vehicleId = services.driverVehicleId;
    if (vehicleId == null) return;
    setState(() => _saving = true);
    try {
      var trip = await services.trips.createTrip(_buildDraft(vehicleId));
      if (publish) trip = await services.trips.publish(trip.id);
      if (!mounted) return;
      showSnack(context, publish ? 'Trip published' : 'Saved as draft');
      final detail = MaterialPageRoute<void>(builder: (_) => DriverTripDetailScreen(tripId: trip.id));
      final navigator = Navigator.of(context);
      if (navigator.canPop()) {
        navigator.pushReplacement(detail);
      } else {
        // The Create trip tab stays, so empty it for the next trip.
        setState(_reset);
        navigator.push(detail);
      }
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _useSavedRoute() async {
    final route = await Navigator.of(context).push<SavedRoute>(
      MaterialPageRoute(builder: (_) => const SavedRoutesScreen(pickMode: true)),
    );
    if (route != null) setState(() => _stops = route.stops.toList());
  }

  /// Keeps the time and changes the day, or keeps the day and changes the time.
  Future<void> _pickDepartureDate() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _departure.isBefore(now) ? now : _departure,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: TripRules.maxDaysAhead)),
    );
    if (date == null || !mounted) return;
    setState(() => _departure = DateTime(date.year, date.month, date.day, _departure.hour, _departure.minute));
  }

  Future<void> _pickDepartureTime() async {
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_departure));
    if (time == null || !mounted) return;
    setState(() => _departure = DateTime(_departure.year, _departure.month, _departure.day, time.hour, time.minute));
  }

  /// The arrival is on the departure day unless the driver picks a time before it, then the day after.
  Future<void> _pickArrival() async {
    final initial = _arrival ?? _departure.add(const Duration(hours: 3));
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(initial));
    if (time == null || !mounted) return;
    var arrival = DateTime(_departure.year, _departure.month, _departure.day, time.hour, time.minute);
    if (!arrival.isAfter(_departure)) arrival = arrival.add(const Duration(days: 1));
    setState(() => _arrival = arrival);
  }

  Future<void> _changeEnd({required bool start}) async {
    final picked = await StopPickerScreen.open(context, title: start ? 'Leaving from' : 'Going to');
    if (picked == null || !mounted) return;
    setState(() {
      _stops = List.of(_stops);
      _stops[start ? 0 : _stops.length - 1] = picked;
    });
  }

  void _swap() => setState(() => _stops = _stops.reversed.toList());

  /// Adds a stop and keeps the stops on the way in order of distance from the start.
  Future<void> _addStop() async {
    final picked = await StopPickerScreen.open(
      context,
      title: 'Add a stop on the way',
      exclude: _stops.map((s) => s.name).toList(),
    );
    if (picked == null || !mounted) return;
    final start = _stops.first;
    double away(TripStop s) => math.pow(s.lat - start.lat, 2) + math.pow(s.lng - start.lng, 2).toDouble();
    final middle = [..._stops.sublist(1, _stops.length - 1), picked]..sort((a, b) => away(a).compareTo(away(b)));
    setState(() => _stops = [start, ...middle, _stops.last]);
  }

  void _removeStop(int i) => setState(() => _stops = List.of(_stops)..removeAt(i));

  Future<void> _openVehicles() async {
    await Navigator.of(context).pushNamed('/vehicles');
    if (mounted) await AppServices.of(context).checkDriverVehicle?.call();
  }

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    final hasVehicle = context.dependOnInheritedWidgetOfExactType<AppServices>()?.driverVehicleId != null;
    return Scaffold(
      appBar: canPop ? AppBar() : null,
      body: SafeArea(
        child: hasVehicle
            ? _form()
            : EmptyView(
                icon: Icons.directions_car_outlined,
                message: 'Add a vehicle and get it approved to start offering trips.',
                action: FilledButton(onPressed: _openVehicles, child: const Text('My vehicles')),
              ),
      ),
    );
  }

  Widget _form() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final maxSeats = AppServices.of(context).maxSeatsToOffer;
    final fixed = _mode == PricingMode.fixed;
    final stopsError = TripRules.checkStops(_stops);
    final middle = _stops.length > 2 ? _stops.sublist(1, _stops.length - 1) : const <TripStop>[];
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, AppSpacing.xl),
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Create trip',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Share your empty seats on a trip you are making anyway.',
                  style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
                ),
              ]),
            ),
            const SizedBox(width: AppSpacing.sm),
            IconButton.outlined(
              tooltip: 'Saved routes',
              onPressed: _useSavedRoute,
              icon: const Icon(Icons.bookmarks_outlined),
            ),
          ]),
          const SizedBox(height: AppSpacing.lg),
          _RouteCard(
            from: _stops.first.name,
            to: _stops.last.name,
            onFrom: () => _changeEnd(start: true),
            onTo: () => _changeEnd(start: false),
            onSwap: _swap,
          ),
          const SizedBox(height: AppSpacing.md),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: Text.rich(
              TextSpan(children: [
                const TextSpan(text: 'Stops on the way'),
                TextSpan(
                  text: ' · passengers can join here',
                  style: TextStyle(fontWeight: FontWeight.w500, color: colors.onSurfaceVariant),
                ),
              ]),
              style:
                  theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700, color: colors.onPrimaryContainer),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(spacing: AppSpacing.sm, runSpacing: AppSpacing.sm, children: [
            for (var i = 0; i < middle.length; i++) _StopChip(name: middle[i].name, onRemove: () => _removeStop(i + 1)),
            if (_stops.length < TripRules.maxStops)
              ActionChip(
                avatar: Icon(Icons.add, size: 18, color: colors.primary),
                label: const Text('Add stop'),
                labelStyle: TextStyle(color: colors.primary, fontWeight: FontWeight.w700),
                shape: StadiumBorder(side: BorderSide(color: colors.outline)),
                backgroundColor: colors.surface,
                onPressed: _addStop,
              ),
          ]),
          if (stopsError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.xs, AppSpacing.xs, AppSpacing.xs, 0),
              child: Text(stopsError, style: theme.textTheme.bodySmall?.copyWith(color: colors.error)),
            ),
          const SizedBox(height: AppSpacing.md),
          Row(children: [
            Expanded(
              child: _PickTile(
                label: 'DATE',
                icon: Icons.calendar_today_outlined,
                value: formatDate(_departure).replaceFirst(RegExp(r' \d{4}$'), ''),
                onTap: _pickDepartureDate,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _PickTile(
                label: 'LEAVES AT',
                icon: Icons.schedule,
                value: formatTime(_departure),
                onTap: _pickDepartureTime,
              ),
            ),
          ]),
          const SizedBox(height: AppSpacing.md),
          _Section(
            padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.md, AppSpacing.md),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    'Seats to share',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                  Text(
                    'Your vehicle takes up to $maxSeats',
                    style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
                  ),
                ]),
              ),
              _SeatStepper(value: _seats, max: maxSeats, onChanged: (v) => setState(() => _seats = v)),
            ]),
          ),
          const SizedBox(height: AppSpacing.lg),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: Text(
              'How passengers pay',
              style:
                  theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700, color: colors.onPrimaryContainer),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _PayToggle(value: _mode, onChanged: (m) => setState(() => _mode = m)),
          const SizedBox(height: AppSpacing.sm),
          TextFormField(
            controller: _priceCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: colors.onPrimaryContainer),
            decoration: InputDecoration(
              labelText: fixed ? 'Price a seat, full route' : 'Starting bid, full route',
              prefixText: 'LKR ',
              suffixText: fixed ? 'a seat' : 'to start',
              helperText: fixed
                  ? 'Passengers book at this price. Stops get a share of it by distance.'
                  : 'Passengers bid from this amount. The highest bids win.',
              helperMaxLines: 2,
              filled: true,
              fillColor: colors.surface,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: colors.outlineVariant),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: colors.primary, width: 2),
              ),
            ),
            validator: (v) {
              final cents = parseLkrToCents(v ?? '');
              if (cents == null) return 'Enter an amount';
              if (cents > 10000000) return 'Maximum is LKR 100,000';
              return null;
            },
          ),
          const SizedBox(height: AppSpacing.md),
          _Section(
            padding: EdgeInsets.zero,
            child: ExpansionTile(
              title: Text(
                'More options',
                style:
                    theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700, color: colors.onPrimaryContainer),
              ),
              subtitle: const Text('Arrival time, cargo and notes'),
              shape: const Border(),
              collapsedShape: const Border(),
              childrenPadding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.md),
              children: [
                _PickTile(
                  label: 'ARRIVES AT (OPTIONAL)',
                  icon: Icons.flag_outlined,
                  value: _arrival == null
                      ? 'Not set'
                      : _arrival!.day == _departure.day
                          ? formatTime(_arrival!)
                          : '${formatTime(_arrival!)}, next day',
                  onClear: _arrival == null ? null : () => setState(() => _arrival = null),
                  onTap: _pickArrival,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Carry cargo on this trip'),
                  subtitle: const Text('Customers can send parcels along your route'),
                  value: _cargo,
                  onChanged: (v) => setState(() => _cargo = v),
                ),
                if (_cargo)
                  TextFormField(
                    controller: _cargoCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Cargo space (kg)', suffixText: 'kg'),
                    validator: (v) {
                      final kg = double.tryParse(v ?? '');
                      if (kg == null || kg <= 0) return 'Enter the weight you can carry';
                      if (kg > TripRules.maxCargoKg) return 'Maximum is ${TripRules.maxCargoKg.round()} kg';
                      return null;
                    },
                  ),
                TextFormField(
                  controller: _notesCtrl,
                  maxLength: TripRules.maxNotes,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Notes for passengers (optional)',
                    hintText: 'e.g. AC car, no smoking',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          Row(children: [
            OutlinedButton(
              onPressed: _saving ? null : () => _save(publish: false),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 52),
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                shape: const StadiumBorder(),
                side: BorderSide(color: colors.outlineVariant),
                foregroundColor: colors.onPrimaryContainer,
                backgroundColor: colors.surface,
              ),
              child: const Text('Save draft'),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  boxShadow: _saving
                      ? null
                      : [
                          BoxShadow(
                            color: colors.primary.withValues(alpha: 0.35),
                            blurRadius: 14,
                            offset: const Offset(0, 6),
                          ),
                        ],
                ),
                child: FilledButton(
                  onPressed: _saving ? null : () => _save(publish: true),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 52),
                    shape: const StadiumBorder(),
                    textStyle: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Flexible(child: Text('Publish trip', overflow: TextOverflow.ellipsis)),
                    const SizedBox(width: AppSpacing.sm),
                    _saving
                        ? SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: colors.onPrimary),
                          )
                        : const Icon(Icons.arrow_forward, size: 20),
                  ]),
                ),
              ),
            ),
          ]),
        ],
      ),
    );
  }
}

/// A white card with a thin border.
class _Section extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const _Section({required this.child, this.padding = const EdgeInsets.all(AppSpacing.lg)});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: padding, child: child),
    );
  }
}

/// FROM and TO, each tappable to change, with a button that swaps them.
class _RouteCard extends StatelessWidget {
  final String from;
  final String to;
  final VoidCallback onFrom;
  final VoidCallback onTo;
  final VoidCallback onSwap;
  const _RouteCard({
    required this.from,
    required this.to,
    required this.onFrom,
    required this.onTo,
    required this.onSwap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return _Section(
      padding: EdgeInsets.zero,
      child: Row(children: [
        Expanded(
          child: Column(children: [
            _RoutePoint(
              label: 'FROM',
              name: from,
              onTap: onFrom,
              marker: Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: colors.primary, width: 3)),
              ),
            ),
            Divider(height: 1, indent: 42, color: colors.outlineVariant),
            _RoutePoint(
              label: 'TO',
              name: to,
              onTap: onTo,
              marker: Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(color: colors.onPrimaryContainer, borderRadius: BorderRadius.circular(3)),
              ),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.only(right: AppSpacing.md),
          child: IconButton.outlined(
            tooltip: 'Swap from and to',
            onPressed: onSwap,
            style: IconButton.styleFrom(side: BorderSide(color: colors.outlineVariant)),
            icon: Icon(Icons.swap_vert_rounded, color: colors.primary),
          ),
        ),
      ]),
    );
  }
}

class _RoutePoint extends StatelessWidget {
  final String label;
  final String name;
  final Widget marker;
  final VoidCallback onTap;
  const _RoutePoint({required this.label, required this.name, required this.marker, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      button: true,
      label: '${label == 'FROM' ? 'From' : 'To'} $name. Tap to change.',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm + 2, AppSpacing.sm, AppSpacing.sm + 2),
          child: Row(children: [
            SizedBox(width: 14, child: Center(child: marker)),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.onPrimaryContainer,
                  ),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// A stop on the way as a light blue pill with a remove button.
class _StopChip extends StatelessWidget {
  final String name;
  final VoidCallback onRemove;
  const _StopChip({required this.name, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return InputChip(
      label: Text(name),
      labelStyle: TextStyle(color: colors.onPrimaryContainer, fontWeight: FontWeight.w600),
      backgroundColor: colors.secondaryContainer,
      shape: const StadiumBorder(side: BorderSide(color: Colors.transparent)),
      deleteIcon: const Icon(Icons.close, size: 16),
      deleteIconColor: colors.onPrimaryContainer,
      deleteButtonTooltipMessage: 'Remove $name',
      onDeleted: onRemove,
    );
  }
}

/// The seat count between a light minus button and a filled plus button.
class _SeatStepper extends StatelessWidget {
  final int value;
  final int max;
  final ValueChanged<int> onChanged;
  const _SeatStepper({required this.value, required this.max, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton.outlined(
        tooltip: 'One seat fewer',
        onPressed: value > 1 ? () => onChanged(value - 1) : null,
        style: IconButton.styleFrom(side: BorderSide(color: colors.outlineVariant)),
        icon: const Icon(Icons.remove),
      ),
      SizedBox(
        width: 36,
        child: Semantics(
          liveRegion: true,
          label: '$value ${value == 1 ? 'seat' : 'seats'}',
          excludeSemantics: true,
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: colors.onPrimaryContainer),
          ),
        ),
      ),
      IconButton.filled(
        tooltip: 'One seat more',
        onPressed: value < max ? () => onChanged(value + 1) : null,
        icon: const Icon(Icons.add),
      ),
    ]);
  }
}

/// Fixed price or Auction, as two halves of a grey track with the chosen one raised in white.
class _PayToggle extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const _PayToggle({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: colors.surfaceContainerHighest, borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        for (final (mode, label) in const [(PricingMode.fixed, 'Fixed price'), (PricingMode.auction, 'Auction')])
          Expanded(child: _PayOption(label: label, selected: value == mode, onTap: () => onChanged(mode))),
      ]),
    );
  }
}

class _PayOption extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _PayOption({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      button: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          color: selected ? colors.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow: selected
              ? [
                  BoxShadow(
                      color: colors.onPrimaryContainer.withValues(alpha: 0.15),
                      blurRadius: 3,
                      offset: const Offset(0, 1))
                ]
              : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onTap,
            child: SizedBox(
              height: 40,
              child: Center(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected ? colors.onPrimaryContainer : colors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A tappable box with a small caps label and one short value that never wraps.
class _PickTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final String value;
  final VoidCallback onTap;
  final VoidCallback? onClear;
  const _PickTile({required this.label, required this.icon, required this.value, required this.onTap, this.onClear});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm + 2, AppSpacing.xs, AppSpacing.sm + 2),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      theme.textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Row(children: [
                  Icon(icon, size: 16, color: colors.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        value,
                        maxLines: 1,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: colors.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ),
                ]),
              ]),
            ),
            if (onClear != null)
              IconButton(tooltip: 'Clear arrival', onPressed: onClear, icon: const Icon(Icons.clear, size: 18))
            else
              const SizedBox(width: AppSpacing.sm),
          ]),
        ),
      ),
    );
  }
}
