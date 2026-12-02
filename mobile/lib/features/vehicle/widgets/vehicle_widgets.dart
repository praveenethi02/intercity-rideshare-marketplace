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

/// Where a step in [ProgressSteps] is.
enum ProgressStepState { done, current, failed, waiting }

/// One row in [ProgressSteps], such as "Required documents".
class ProgressStep {
  const ProgressStep(this.title, this.subtitle, this.state);
  final String title;
  final String subtitle;
  final ProgressStepState state;
}

/// A vertical list of steps joined by a line: done steps get a tick, the current one is highlighted.
class ProgressSteps extends StatelessWidget {
  const ProgressSteps({super.key, required this.steps});
  final List<ProgressStep> steps;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < steps.length; i++) _row(context, i, steps[i], last: i == steps.length - 1),
      ],
    );
  }

  Widget _row(BuildContext context, int index, ProgressStep step, {required bool last}) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final waiting = step.state == ProgressStepState.waiting;
    final tone = switch (step.state) {
      ProgressStepState.done => StatusTone.success,
      ProgressStepState.current => StatusTone.info,
      ProgressStepState.failed => StatusTone.danger,
      ProgressStepState.waiting => StatusTone.neutral,
    };
    final colors = AppStatusColors.of(context, tone);
    final mark = switch (step.state) {
      ProgressStepState.done => Icon(Icons.check, size: 16, color: colors.foreground),
      ProgressStepState.failed => Icon(Icons.close, size: 16, color: colors.foreground),
      _ => Text('${index + 1}', style: theme.textTheme.labelMedium?.copyWith(color: colors.foreground)),
    };

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 28,
            child: Column(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colors.background,
                    shape: BoxShape.circle,
                    border:
                        step.state == ProgressStepState.current ? Border.all(color: colors.foreground, width: 2) : null,
                  ),
                  child: mark,
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                      color: step.state == ProgressStepState.done ? colors.foreground : scheme.outlineVariant,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: AppSpacing.xs, bottom: last ? 0 : AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    step.title,
                    style: theme.textTheme.titleSmall?.copyWith(color: waiting ? scheme.onSurfaceVariant : null),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    step.subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
