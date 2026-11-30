import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/common_widgets.dart';
import '../data/vehicle_api.dart';
import '../data/vehicle_models.dart';
import '../widgets/vehicle_widgets.dart';

/// SCRUM-48..52, SCRUM-300: add / edit a vehicle in three steps. [vehicleId] == null -> add mode.
class VehicleFormScreen extends StatefulWidget {
  const VehicleFormScreen({super.key, required this.api, this.vehicleId});
  final VehicleApi api;
  final String? vehicleId;

  @override
  State<VehicleFormScreen> createState() => _VehicleFormScreenState();
}

class _VehicleFormScreenState extends State<VehicleFormScreen> {
  // Wait for the type list (and the vehicle when editing).
  late Future<(List<VehicleTypeConfig>, Vehicle?)> _future = _load();

  Future<(List<VehicleTypeConfig>, Vehicle?)> _load() async {
    final id = widget.vehicleId;
    final types = await widget.api.getTypes();
    return (types, id == null ? null : await widget.api.getVehicle(id));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.vehicleId == null ? 'Add vehicle' : 'Edit vehicle')),
      body: FutureBuilder<(List<VehicleTypeConfig>, Vehicle?)>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const SkeletonDetail(cards: 1, rowsPerCard: 5);
          }
          if (snap.hasError) {
            return ErrorView(
              error: snap.error!,
              onRetry: () => setState(() {
                _future = _load();
              }),
            );
          }
          final (types, vehicle) = snap.data!;
          return _VehicleForm(api: widget.api, types: types, existing: vehicle);
        },
      ),
    );
  }
}

class _VehicleForm extends StatefulWidget {
  const _VehicleForm({required this.api, required this.types, this.existing});
  final VehicleApi api;
  final List<VehicleTypeConfig> types;
  final Vehicle? existing;

  @override
  State<_VehicleForm> createState() => _VehicleFormState();
}

/// Dropdown value for "my brand or model is not in the list".
const otherChoice = '__other__';

/// "2-5 seats", or "2 seats" when a type allows only one number.
String seatRange(int min, int max) => min == max ? '$min seats' : '$min-$max seats';

class _VehicleFormState extends State<_VehicleForm> {
  // One form per input step, so "Next" checks only the fields on the screen.
  final _formKeys = [GlobalKey<FormState>(), GlobalKey<FormState>()];
  static const _stepNames = ['Vehicle', 'Capacity', 'Review'];
  int _step = 0;
  // _make and _model hold the typed name when the driver picks "Other".
  late final TextEditingController _make, _model, _year, _color, _plate, _cargoKg, _cargoL;
  late String _type;
  late int _totalSeats;
  late int _passengerSeats;
  String? _brand; // A brand name from the list, otherChoice, or null before choosing.
  String? _modelChoice; // A model name from the list, otherChoice, or null before choosing.
  bool _saving = false;

  Vehicle? get _existing => widget.existing;
  bool get _isEdit => _existing != null;
  VehicleTypeConfig get _cfg => widget.types.firstWhere((t) => t.type == _type, orElse: () => widget.types.first);

  bool get _otherBrand => _brand == otherChoice;
  bool get _otherModel => _otherBrand || _modelChoice == otherChoice;
  String get _makeValue => _otherBrand ? _make.text.trim() : (_brand ?? '');
  String get _modelValue => _otherModel ? _model.text.trim() : (_modelChoice ?? '');

  @override
  void initState() {
    super.initState();
    final v = _existing;
    _type = v?.vehicleType ?? widget.types.first.type;
    _totalSeats = v?.totalSeats ?? _cfg.maxSeats;
    _passengerSeats = v?.passengerSeats ?? _totalSeats - 1;
    _make = TextEditingController();
    _model = TextEditingController();
    if (v != null) _selectSaved(v.make, v.model);
    _year = TextEditingController(text: v?.year.toString() ?? '');
    _color = TextEditingController(text: v?.color ?? '');
    _plate = TextEditingController(text: v?.plateNumber ?? '');
    _cargoKg = TextEditingController(text: (v?.cargoCapacityKg ?? 0).toString());
    _cargoL = TextEditingController(text: (v?.cargoVolumeL ?? 0).toString());
  }

  @override
  void dispose() {
    for (final c in [_make, _model, _year, _color, _plate, _cargoKg, _cargoL]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Picks the saved make and model in the dropdowns, or "Other" with the name typed in.
  void _selectSaved(String make, String model) {
    final brand = _cfg.brandNamed(make);
    if (brand == null) {
      _brand = otherChoice;
      _make.text = make;
      _model.text = model;
      return;
    }
    _brand = brand.name;
    if (brand.models.contains(model)) {
      _modelChoice = model;
    } else {
      _modelChoice = otherChoice;
      _model.text = model;
    }
  }

  // Keep seats inside the new type's limits when the type changes.
  void _onTypeChanged(String? type) {
    if (type == null) return;
    setState(() {
      _type = type;
      // A brand from the old type's list may not exist for the new type.
      if (!_otherBrand && _brand != null && _cfg.brandNamed(_brand!) == null) {
        _brand = null;
        _modelChoice = null;
      }
      _totalSeats = _totalSeats.clamp(_cfg.minSeats, _cfg.maxSeats);
      _passengerSeats = _passengerSeats.clamp(1, _totalSeats - 1);
      if (!_cfg.allowsCargo) {
        _cargoKg.text = '0';
        _cargoL.text = '0';
      }
    });
  }

  Map<String, dynamic> _body() => {
        'vehicleType': _type,
        'make': _makeValue,
        'model': _modelValue,
        'year': int.parse(_year.text.trim()),
        'color': _color.text.trim(),
        'plateNumber': _plate.text.trim(),
        'totalSeats': _totalSeats,
        'passengerSeats': _passengerSeats,
        'cargoCapacityKg': _cfg.allowsCargo ? int.tryParse(_cargoKg.text) ?? 0 : 0,
        'cargoVolumeL': _cfg.allowsCargo ? int.tryParse(_cargoL.text) ?? 0 : 0,
      };

  /// For edit: send only changed fields.
  Map<String, dynamic> _changes(Map<String, dynamic> body) {
    final v = _existing!;
    final old = {
      'vehicleType': v.vehicleType,
      'make': v.make,
      'model': v.model,
      'year': v.year,
      'color': v.color,
      'plateNumber': v.plateNumber,
      'totalSeats': v.totalSeats,
      'passengerSeats': v.passengerSeats,
      'cargoCapacityKg': v.cargoCapacityKg,
      'cargoVolumeL': v.cargoVolumeL,
    };
    return {
      for (final e in body.entries)
        if (old[e.key] != e.value) e.key: e.value,
    };
  }

  Future<void> _save() async {
    final api = widget.api;
    final body = _body();

    if (_isEdit) {
      final changes = _changes(body);
      if (changes.isEmpty) {
        Navigator.of(context).pop();
        return;
      }
      // Warn: these edits send an APPROVED vehicle back to admin review.
      if (_existing!.verificationStatus == 'APPROVED' && changes.keys.any(reverifyFields.contains)) {
        final go = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Re-verification needed'),
            content: const Text('Changing plate, type, seats or cargo sends this vehicle back to admin review. '
                'You cannot use it for new trips until it is approved again.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Continue')),
            ],
          ),
        );
        if (go != true) return;
      }
      await _run(() => api.update(_existing!.id, changes), (v) {
        showSnack(context, 'Vehicle updated');
        Navigator.of(context).pop();
      });
    } else {
      await _run(() => api.create(body), (v) {
        showSnack(context, 'Vehicle added. Now upload its documents.');
        Navigator.of(context).pushReplacementNamed('/vehicles/${v.id}/documents');
      });
    }
  }

  Future<void> _run(Future<Vehicle> Function() call, void Function(Vehicle) onDone) async {
    setState(() => _saving = true);
    try {
      final v = await call();
      if (mounted) onDone(v);
    } catch (e) {
      if (mounted) showSnack(context, '$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _required(String? v) => (v == null || v.trim().isEmpty) ? 'Required' : null;

  String? _yearValidator(String? v) {
    final y = int.tryParse(v ?? '');
    final max = DateTime.now().year + 1;
    if (y == null || y < 1990 || y > max) return 'Enter a year between 1990 and $max';
    return null;
  }

  // Same rule as the API (accepts e.g. WP CAB-1234, CAB-1234, 65-1234).
  String? _plateValidator(String? v) {
    final p = (v ?? '').toUpperCase().replaceAll(RegExp(r'\s+'), ' ').trim();
    final ok = RegExp(r'^((WP|CP|SP|NP|EP|NW|NC|UP|SG) )?([A-Z]{2,3}|\d{2,3}) ?-? ?\d{4}$').hasMatch(p);
    return ok ? null : 'e.g. WP CAB-1234, CAB-1234 or 65-1234';
  }

  String? _cargoValidator(String? v, int max) {
    final n = int.tryParse(v ?? '');
    if (n == null || n < 0 || n > max) return 'Enter 0 - $max';
    return null;
  }

  /// Brand dropdown, then model dropdown. "Other" swaps a dropdown for a text field.
  List<Widget> _brandAndModelFields(VehicleTypeConfig cfg) {
    final brand = _otherBrand || _brand == null ? null : cfg.brandNamed(_brand!);
    final nameLimit = [LengthLimitingTextInputFormatter(50)];
    const other = DropdownMenuItem(value: otherChoice, child: Text('Other (type the name)'));
    return [
      DropdownButtonFormField<String>(
        // A new key resets the field when the type changes and the old brand is cleared.
        key: ValueKey('brand-$_type'),
        initialValue: _brand,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Brand'),
        hint: const Text('Choose a brand'),
        items: [
          for (final b in cfg.brands) DropdownMenuItem(value: b.name, child: Text(b.name)),
          other,
        ],
        onChanged: (value) => setState(() {
          _brand = value;
          _modelChoice = null;
        }),
        validator: (value) => value == null ? 'Choose a brand' : null,
      ),
      if (_otherBrand) ...[
        const SizedBox(height: 12),
        TextFormField(
          controller: _make,
          textCapitalization: TextCapitalization.words,
          inputFormatters: nameLimit,
          decoration: const InputDecoration(labelText: 'Brand name', hintText: 'e.g. Mahindra'),
          validator: _required,
        ),
      ],
      const SizedBox(height: 12),
      if (!_otherBrand)
        DropdownButtonFormField<String>(
          key: ValueKey('model-$_type-$_brand'),
          initialValue: _modelChoice,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Model'),
          hint: Text(brand == null ? 'Choose a brand first' : 'Choose a model'),
          items: brand == null
              ? const []
              : [
                  for (final m in brand.models) DropdownMenuItem(value: m, child: Text(m)),
                  other,
                ],
          onChanged: brand == null ? null : (value) => setState(() => _modelChoice = value),
          validator: (value) => value == null ? 'Choose a model' : null,
        ),
      if (_otherModel) ...[
        if (!_otherBrand) const SizedBox(height: 12),
        TextFormField(
          controller: _model,
          textCapitalization: TextCapitalization.words,
          inputFormatters: nameLimit,
          decoration: const InputDecoration(labelText: 'Model name', hintText: 'e.g. Alfa'),
          validator: _required,
        ),
      ],
    ];
  }

  /// Checks the fields on this step, then shows the next one.
  void _next() {
    if (!_formKeys[_step].currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _step++);
  }

  void _goTo(int step) => setState(() => _step = step);

  @override
  Widget build(BuildContext context) {
    final last = _step == _stepNames.length - 1;
    return PopScope(
      // Back (the app bar arrow or the phone's back button) goes to the step before.
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) _goTo(_step - 1);
      },
      child: AbsorbPointer(
        absorbing: _saving,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.lg, 0),
              child: FormSteps(steps: _stepNames, current: _step, onTap: _goTo),
            ),
            Expanded(
              child: ListView(
                key: ValueKey('step-$_step'),
                padding: AppSpacing.screen,
                children: switch (_step) {
                  0 => [_vehicleStep()],
                  1 => [_capacityStep()],
                  _ => _reviewStep(),
                },
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.lg),
                child: Row(
                  children: [
                    if (_step > 0) ...[
                      Expanded(
                        child: OutlinedButton(onPressed: () => _goTo(_step - 1), child: const Text('Back')),
                      ),
                      const SizedBox(width: AppSpacing.md),
                    ],
                    Expanded(
                      flex: 2,
                      child: last
                          ? BusyButton(
                              busy: _saving,
                              onPressed: _save,
                              icon: Icons.check,
                              label: _isEdit ? 'Save changes' : 'Add vehicle',
                            )
                          : FilledButton(onPressed: _next, child: const Text('Next')),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Step 1: what the vehicle is.
  Widget _vehicleStep() {
    final cfg = _cfg;
    final theme = Theme.of(context);
    return Form(
      key: _formKeys[0],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_isEdit && _existing!.verificationStatus == 'PENDING')
            const Padding(
              padding: EdgeInsets.only(bottom: AppSpacing.md),
              child: VehicleNotice(
                tone: StatusTone.warning,
                icon: Icons.hourglass_top,
                text: 'This vehicle is waiting for admin review.',
              ),
            ),
          Text('Vehicle type', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final t in widget.types)
                ChoiceChip(
                  avatar: Icon(vehicleTypeIcon(t.type), size: 18),
                  showCheckmark: false,
                  label: Text(t.label),
                  selected: t.type == _type,
                  onSelected: (_) => _onTypeChanged(t.type),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '${cfg.label}: ${seatRange(cfg.minSeats, cfg.maxSeats)}, including the driver',
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.xl),
          TextFormField(
            controller: _plate,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(labelText: 'Plate number', hintText: 'WP CAB-1234'),
            validator: _plateValidator,
          ),
          const SizedBox(height: AppSpacing.md),
          ..._brandAndModelFields(cfg),
          const SizedBox(height: AppSpacing.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextFormField(
                  controller: _year,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(labelText: 'Year'),
                  validator: _yearValidator,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: TextFormField(
                  controller: _color,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Colour'),
                  validator: _required,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Step 2: seats and cargo.
  Widget _capacityStep() {
    final cfg = _cfg;
    final theme = Theme.of(context);
    final digits = [FilteringTextInputFormatter.digitsOnly];
    final seats = _passengerSeats == 1 ? 'seat' : 'seats';
    return Form(
      key: _formKeys[1],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Seats', style: theme.textTheme.titleMedium),
          SeatStepper(
            label: 'Total seats',
            helper: 'Including the driver (${seatRange(cfg.minSeats, cfg.maxSeats)} for ${cfg.label})',
            value: _totalSeats,
            min: cfg.minSeats,
            max: cfg.maxSeats,
            onChanged: (n) => setState(() {
              _totalSeats = n;
              _passengerSeats = _passengerSeats.clamp(1, n - 1);
            }),
          ),
          SeatStepper(
            label: 'Seats you can sell',
            helper: 'The most seats a trip can offer',
            value: _passengerSeats,
            min: 1,
            max: _totalSeats - 1,
            onChanged: (n) => setState(() => _passengerSeats = n),
          ),
          VehicleNotice(
            tone: StatusTone.info,
            icon: Icons.info_outline,
            text: 'Passengers can book up to $_passengerSeats $seats on each trip with this vehicle.',
          ),
          if (cfg.allowsCargo) ...[
            const SizedBox(height: AppSpacing.xl),
            Text('Cargo space', style: theme.textTheme.titleMedium),
            Text(
              'Enter 0 if you do not carry parcels.',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _cargoKg,
                    keyboardType: TextInputType.number,
                    inputFormatters: digits,
                    decoration: InputDecoration(labelText: 'Weight (kg)', helperText: 'max ${cfg.maxCargoKg}'),
                    validator: (v) => _cargoValidator(v, cfg.maxCargoKg),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: TextFormField(
                    controller: _cargoL,
                    keyboardType: TextInputType.number,
                    inputFormatters: digits,
                    decoration: InputDecoration(labelText: 'Volume (L)', helperText: 'max ${cfg.maxCargoVolumeL}'),
                    validator: (v) => _cargoValidator(v, cfg.maxCargoVolumeL),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// Step 3: everything on one card before saving.
  List<Widget> _reviewStep() {
    final cfg = _cfg;
    final theme = Theme.of(context);
    final brand = AppStatusColors.of(context, StatusTone.info);
    final cargoKg = int.tryParse(_cargoKg.text) ?? 0;
    final cargoL = int.tryParse(_cargoL.text) ?? 0;
    final needsReview =
        _isEdit && _existing!.verificationStatus == 'APPROVED' && _changes(_body()).keys.any(reverifyFields.contains);

    return [
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: brand.background, borderRadius: BorderRadius.circular(AppRadius.md)),
                  child: Icon(vehicleTypeIcon(_type), color: brand.foreground),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('$_makeValue $_modelValue (${_year.text.trim()})', style: theme.textTheme.titleMedium),
                      Text(
                        '${cfg.label} · ${_color.text.trim()}',
                        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: AppSpacing.xl),
            InfoRow(icon: Icons.pin_outlined, label: 'Plate number', value: _plate.text.trim().toUpperCase()),
            InfoRow(icon: Icons.event_seat_outlined, label: 'Total seats', value: '$_totalSeats'),
            InfoRow(icon: Icons.people_outline, label: 'Seats you can sell', value: '$_passengerSeats'),
            if (cfg.allowsCargo)
              InfoRow(
                icon: Icons.luggage_outlined,
                label: 'Cargo',
                value: cargoKg == 0 && cargoL == 0 ? 'None' : '$cargoKg kg · $cargoL L',
              ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.sm),
      Wrap(
        spacing: AppSpacing.sm,
        children: [
          TextButton.icon(
            onPressed: () => _goTo(0),
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Edit details'),
          ),
          TextButton.icon(
            onPressed: () => _goTo(1),
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Edit capacity'),
          ),
        ],
      ),
      if (needsReview)
        const VehicleNotice(
          tone: StatusTone.warning,
          icon: Icons.warning_amber_rounded,
          text: 'These changes send the vehicle back to admin review.',
        )
      else if (!_isEdit)
        const VehicleNotice(
          tone: StatusTone.info,
          icon: Icons.upload_file_outlined,
          text: 'Next, upload the vehicle documents and submit them for admin review.',
        ),
    ];
  }
}
