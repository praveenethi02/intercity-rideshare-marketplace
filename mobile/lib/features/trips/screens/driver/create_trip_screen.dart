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
import '../../widgets/stop_list_editor.dart';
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

  Future<DateTime?> _pickDateTime(DateTime initial) async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(now) ? now : initial,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: TripRules.maxDaysAhead)),
    );
    if (date == null || !mounted) return null;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(initial));
    if (time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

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
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, AppSpacing.xl),
        children: [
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
          const SizedBox(height: AppSpacing.lg),
          _Section(
            title: 'Route',
            trailing: TextButton.icon(
              onPressed: _useSavedRoute,
              icon: const Icon(Icons.bookmarks_outlined, size: 18),
              label: const Text('Saved routes'),
            ),
            child: StopListEditor(stops: _stops, onChanged: (s) => setState(() => _stops = s)),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: _PickTile(
                label: 'LEAVES',
                value: formatDateTime(_departure),
                onTap: () async {
                  final picked = await _pickDateTime(_departure);
                  if (picked != null) setState(() => _departure = picked);
                },
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _PickTile(
                label: 'ARRIVES (OPTIONAL)',
                value: _arrival == null ? 'Not set' : formatDateTime(_arrival!),
                onClear: _arrival == null ? null : () => setState(() => _arrival = null),
                onTap: () async {
                  final picked = await _pickDateTime(_arrival ?? _departure.add(const Duration(hours: 3)));
                  if (picked != null) setState(() => _arrival = picked);
                },
              ),
            ),
          ]),
          const SizedBox(height: AppSpacing.md),
          _Section(
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Seats to share', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  Text(
                    'Your vehicle takes up to $maxSeats',
                    style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
                  ),
                ]),
              ),
              NumberStepper(value: _seats, max: maxSeats, onChanged: (v) => setState(() => _seats = v)),
            ]),
          ),
          const SizedBox(height: AppSpacing.md),
          _Section(
            title: 'How passengers pay',
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: PricingMode.fixed, label: Text('Fixed price')),
                  ButtonSegment(value: PricingMode.auction, label: Text('Auction')),
                ],
                selected: {_mode},
                showSelectedIcon: false,
                onSelectionChanged: (s) => setState(() => _mode = s.first),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                fixed ? 'Passengers book at the price you set.' : 'Passengers bid for seats; the highest bids win.',
                style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _priceCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: fixed ? 'Price a seat, full route' : 'Starting bid, full route',
                  helperText: 'Stops on the way get a share of this by distance.',
                  prefixText: 'LKR ',
                ),
                validator: (v) {
                  final cents = parseLkrToCents(v ?? '');
                  if (cents == null) return 'Enter an amount';
                  if (cents > 10000000) return 'Maximum is LKR 100,000';
                  return null;
                },
              ),
            ]),
          ),
          const SizedBox(height: AppSpacing.md),
          _Section(
            padding: EdgeInsets.zero,
            child: ExpansionTile(
              title: Text('More options', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              subtitle: const Text('Cargo and notes for passengers'),
              shape: const Border(),
              collapsedShape: const Border(),
              childrenPadding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.md),
              children: [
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
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52), shape: const StadiumBorder()),
              child: const Text('Save draft'),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: FilledButton.icon(
                onPressed: _saving ? null : () => _save(publish: true),
                style: FilledButton.styleFrom(minimumSize: const Size(0, 52), shape: const StadiumBorder()),
                icon: _saving
                    ? SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: colors.onPrimary),
                      )
                    : const Icon(Icons.arrow_forward),
                label: const Text('Publish trip'),
              ),
            ),
          ]),
        ],
      ),
    );
  }
}

/// A white card with a thin border, and an optional title row above its content.
class _Section extends StatelessWidget {
  final String? title;
  final Widget? trailing;
  final Widget child;
  final EdgeInsetsGeometry padding;
  const _Section({this.title, this.trailing, required this.child, this.padding = const EdgeInsets.all(AppSpacing.lg)});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: padding,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (title != null)
            Row(children: [
              Expanded(
                child: Text(
                  title!,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: colors.onPrimaryContainer,
                  ),
                ),
              ),
              if (trailing != null) trailing!,
            ]),
          child,
        ]),
      ),
    );
  }
}

/// A tappable box with a small caps label and the chosen date and time.
class _PickTile extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onTap;
  final VoidCallback? onClear;
  const _PickTile({required this.label, required this.value, required this.onTap, this.onClear});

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
          padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.xs, AppSpacing.sm),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: theme.textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant)),
                const SizedBox(height: 2),
                Text(value, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              ]),
            ),
            if (onClear != null)
              IconButton(tooltip: 'Clear arrival', onPressed: onClear, icon: const Icon(Icons.clear, size: 18)),
          ]),
        ),
      ),
    );
  }
}
