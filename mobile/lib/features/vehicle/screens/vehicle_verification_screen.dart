import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/common_widgets.dart';
import '../data/vehicle_api.dart';
import '../data/vehicle_models.dart';
import '../widgets/vehicle_widgets.dart';

/// The three steps a vehicle goes through: documents, submit, admin decision.
List<ProgressStep> verificationSteps(VerificationInfo v) {
  final submitted = v.status == 'PENDING' || v.status == 'APPROVED';
  final docsDone = submitted || v.missingDocuments.isEmpty;
  final missing = v.missingDocuments.length;
  return [
    ProgressStep(
      'Required documents',
      docsDone ? 'All required documents are uploaded' : '$missing still missing',
      docsDone ? ProgressStepState.done : ProgressStepState.current,
    ),
    ProgressStep(
      'Send for admin review',
      switch (v.status) {
        'PENDING' || 'APPROVED' => 'Sent to an admin',
        'REJECTED' => 'Fix the problem, then send it again',
        _ => 'Send the vehicle when the documents are ready',
      },
      submitted
          ? ProgressStepState.done
          : docsDone
              ? ProgressStepState.current
              : ProgressStepState.waiting,
    ),
    ProgressStep(
      'Admin decision',
      switch (v.status) {
        'PENDING' => 'An admin is checking your vehicle',
        'APPROVED' => 'Approved. You can use it for trips while it is active',
        'REJECTED' => 'Rejected. See the reason above',
        _ => 'Approved vehicles can be used for trips',
      },
      switch (v.status) {
        'PENDING' => ProgressStepState.current,
        'APPROVED' => ProgressStepState.done,
        'REJECTED' => ProgressStepState.failed,
        _ => ProgressStepState.waiting,
      },
    ),
  ];
}

/// SCRUM-54 / SCRUM-300: status card, progress steps, missing documents and the Submit button.
class VehicleVerificationScreen extends StatefulWidget {
  const VehicleVerificationScreen({super.key, required this.api, required this.vehicleId});
  final VehicleApi api;
  final String vehicleId;

  @override
  State<VehicleVerificationScreen> createState() => _VehicleVerificationScreenState();
}

class _VehicleVerificationScreenState extends State<VehicleVerificationScreen> {
  late Future<VerificationInfo> _future = widget.api.verification(widget.vehicleId);
  bool _submitting = false;

  Future<void> _reload() async {
    final future = widget.api.verification(widget.vehicleId);
    setState(() {
      _future = future;
    });
    await future.then<void>((_) {}, onError: (_) {});
  }

  Future<void> _submit() async {
    setState(() => _submitting = true);
    try {
      await widget.api.submit(widget.vehicleId);
      if (!mounted) return;
      showSnack(context, 'Submitted for review');
      await _reload();
    } catch (e) {
      if (mounted) showSnack(context, '$e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _openDocuments() async {
    await Navigator.of(context).pushNamed('/vehicles/${widget.vehicleId}/documents');
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Verification')),
      body: FutureBuilder<VerificationInfo>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const SkeletonDetail();
          }
          if (snap.hasError) return ErrorView(error: snap.error!, onRetry: _reload);
          final v = snap.data!;
          final canSend = v.status == 'NOT_SUBMITTED' || v.status == 'REJECTED';
          return RefreshIndicator(
            onRefresh: _reload,
            child: ListView(
              padding: AppSpacing.screen,
              children: [
                _StatusCard(status: v.status),
                if (v.status == 'REJECTED' && v.rejectionReason != null)
                  VehicleNotice(
                    tone: StatusTone.danger,
                    icon: Icons.error_outline,
                    text: 'Reason from admin: ${v.rejectionReason}',
                  ),
                const SectionTitle('Progress'),
                AppCard(child: ProgressSteps(steps: verificationSteps(v))),
                if (v.missingDocuments.isNotEmpty) ...[
                  const SectionTitle('Missing documents'),
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final t in v.missingDocuments)
                          Padding(
                            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.cancel_outlined,
                                  size: 20,
                                  color: AppStatusColors.of(context, StatusTone.danger).foreground,
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(child: Text(vehicleDocTypes[t] ?? t)),
                              ],
                            ),
                          ),
                        const SizedBox(height: AppSpacing.xs),
                        OutlinedButton.icon(
                          onPressed: _openDocuments,
                          icon: const Icon(Icons.upload_file),
                          label: const Text('Upload documents'),
                        ),
                      ],
                    ),
                  ),
                ],
                if (canSend) ...[
                  const SizedBox(height: AppSpacing.xl),
                  BusyButton(
                    busy: _submitting,
                    onPressed: v.canSubmit ? _submit : null,
                    icon: Icons.send,
                    label: 'Submit for review',
                  ),
                  if (!v.canSubmit) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'Upload the missing documents first.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

/// The big icon, title, badge and one line about what happens next.
class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (icon, tone, title, text) = switch (status) {
      'PENDING' => (
          Icons.hourglass_top,
          StatusTone.warning,
          'Under review',
          'An admin is reviewing your vehicle. You can use it once it is approved.',
        ),
      'APPROVED' => (
          Icons.verified_outlined,
          StatusTone.success,
          'Vehicle approved',
          'Your vehicle is approved. If it is active you can use it for trips.',
        ),
      'REJECTED' => (
          Icons.gpp_bad_outlined,
          StatusTone.danger,
          'Not approved',
          'Fix the problem below, upload new documents if needed and submit again.',
        ),
      _ => (
          Icons.assignment_outlined,
          StatusTone.info,
          'Not submitted yet',
          'Upload the required documents, then submit the vehicle for admin review.',
        ),
    };

    return AppCard(
      child: Column(
        children: [
          StateIcon(icon, tone: tone),
          const SizedBox(height: AppSpacing.md),
          Text(title, style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
          const SizedBox(height: AppSpacing.sm),
          StatusBadge(status),
          const SizedBox(height: AppSpacing.md),
          Text(
            text,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
