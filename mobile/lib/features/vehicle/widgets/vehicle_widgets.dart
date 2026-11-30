import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/app_components.dart';

/// Coloured chip for NOT_SUBMITTED / PENDING / APPROVED / REJECTED (and document statuses).
class StatusBadge extends StatelessWidget {
  const StatusBadge(this.status, {super.key});
  final String status;

  static const _labels = {
    'NOT_SUBMITTED': 'Not submitted',
    'PENDING': 'Pending review',
    'APPROVED': 'Approved',
    'REJECTED': 'Rejected',
    'UPLOADED': 'Uploaded',
    'ACCEPTED': 'Accepted',
    'MISSING': 'Not uploaded',
  };

  StatusTone get _tone => switch (status) {
        'APPROVED' || 'ACCEPTED' => StatusTone.success,
        'PENDING' || 'UPLOADED' => StatusTone.warning,
        'REJECTED' => StatusTone.danger,
        _ => StatusTone.neutral,
      };

  @override
  Widget build(BuildContext context) => AppBadge(_labels[status] ?? status, tone: _tone);
}

/// "-  4  +" stepper that never goes outside [min]..[max].
class SeatStepper extends StatelessWidget {
  const SeatStepper({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.helper,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;
  final String? helper;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: Theme.of(context).textTheme.titleSmall),
                if (helper != null) Text(helper!, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          IconButton.outlined(
            icon: const Icon(Icons.remove),
            onPressed: value > min ? () => onChanged(value - 1) : null,
          ),
          SizedBox(
            width: 40,
            child: Text('$value', textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
          ),
          IconButton.outlined(
            icon: const Icon(Icons.add),
            onPressed: value < max ? () => onChanged(value + 1) : null,
          ),
        ],
      ),
    );
  }
}

/// An icon for each vehicle type.
IconData vehicleTypeIcon(String type) => switch (type) {
      'MOTORBIKE' => Icons.two_wheeler,
      'THREE_WHEELER' => Icons.electric_rickshaw,
      'VAN' || 'MINIBUS' => Icons.airport_shuttle,
      'BUS' => Icons.directions_bus,
      'PICKUP' || 'LORRY' => Icons.local_shipping,
      _ => Icons.directions_car,
    };

/// A coloured box with an icon and a short message, such as a rejection reason.
class VehicleNotice extends StatelessWidget {
  const VehicleNotice({super.key, required this.tone, required this.icon, required this.text});
  final StatusTone tone;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = AppStatusColors.of(context, tone);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: AppSpacing.md),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(color: colors.background, borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: colors.foreground),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.foreground)),
          ),
        ],
      ),
    );
  }
}

/// "Step 2 of 3" with one bar per step. Earlier steps can be tapped to go back to them.
class FormSteps extends StatelessWidget {
  const FormSteps({super.key, required this.steps, required this.current, this.onTap});
  final List<String> steps;
  final int current;
  final ValueChanged<int>? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Step ${current + 1} of ${steps.length}',
          style: theme.textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            for (var i = 0; i < steps.length; i++)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: i == steps.length - 1 ? 0 : AppSpacing.xs),
                  child: InkWell(
                    onTap: i < current && onTap != null ? () => onTap!(i) : null,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          height: 4,
                          decoration: BoxDecoration(
                            color: i <= current ? scheme.primary : scheme.outlineVariant,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          steps[i],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: i == current ? scheme.primary : scheme.onSurfaceVariant,
                            fontWeight: i == current ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
