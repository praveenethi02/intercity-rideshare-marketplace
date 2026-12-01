import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../core/formatters.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/common_widgets.dart';
import '../data/vehicle_api.dart';
import '../data/vehicle_models.dart';
import '../widgets/vehicle_widgets.dart';

const _maxBytes = 5 * 1024 * 1024; // API limit: 5 MB

/// A file chosen for upload.
class PickedVehicleFile {
  final List<int> bytes;
  final String name;
  const PickedVehicleFile(this.bytes, this.name);

  bool get isPdf => name.toLowerCase().endsWith('.pdf');
}

Future<PickedVehicleFile?> pickVehicleFile() async {
  final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['jpg', 'jpeg', 'png', 'pdf']);
  if (file == null) return null;
  return PickedVehicleFile(await file.readAsBytes(), file.name);
}

/// "850 KB" or "1.2 MB".
String fileSizeLabel(int bytes) {
  if (bytes < 1024 * 1024) return '${(bytes / 1024).ceil()} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

/// SCRUM-53 / SCRUM-300: one card per document type, with a preview before each upload.
class VehicleDocumentsScreen extends StatefulWidget {
  const VehicleDocumentsScreen({
    super.key,
    required this.api,
    required this.vehicleId,
    this.pickFile = pickVehicleFile,
  });

  final VehicleApi api;
  final String vehicleId;

  /// Lets tests supply a file without opening the system picker.
  final Future<PickedVehicleFile?> Function() pickFile;

  @override
  State<VehicleDocumentsScreen> createState() => _VehicleDocumentsScreenState();
}

class _VehicleDocumentsScreenState extends State<VehicleDocumentsScreen> {
  late Future<List<VehicleDocument>> _future = widget.api.documents(widget.vehicleId);

  void _reload() {
    setState(() {
      _future = widget.api.documents(widget.vehicleId);
    });
  }

  Widget _card(String docType, Map<String, VehicleDocument> byType) => _DocCard(
        api: widget.api,
        vehicleId: widget.vehicleId,
        docType: docType,
        label: vehicleDocTypes[docType]!,
        doc: byType[docType],
        pickFile: widget.pickFile,
        onUploaded: _reload,
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Vehicle documents')),
      body: FutureBuilder<List<VehicleDocument>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const SkeletonList(count: 4);
          }
          if (snap.hasError) return ErrorView(error: snap.error!, onRetry: _reload);

          final byType = {for (final d in snap.data!) d.docType: d};
          // A rejected file does not count: the driver has to upload a new one.
          final done =
              requiredVehicleDocTypes.where((t) => byType[t] != null && byType[t]!.status != 'REJECTED').length;
          final optional = vehicleDocTypes.keys.where((t) => !requiredVehicleDocTypes.contains(t));
          return ListView(
            padding: AppSpacing.screen,
            children: [
              _ProgressCard(done: done, total: requiredVehicleDocTypes.length),
              const SectionTitle('Required'),
              for (final type in vehicleDocTypes.keys)
                if (requiredVehicleDocTypes.contains(type)) _card(type, byType),
              const SectionTitle('Optional photos'),
              for (final type in optional) _card(type, byType),
              const SizedBox(height: AppSpacing.lg),
              FilledButton.icon(
                onPressed: () async {
                  await Navigator.of(context).pushNamed('/vehicles/${widget.vehicleId}/verification');
                  if (mounted) _reload();
                },
                icon: const Icon(Icons.verified_outlined),
                label: const Text('Continue to verification'),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// "3 of 4 required documents" with a progress bar.
class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.done, required this.total});
  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final complete = done == total;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                complete ? Icons.check_circle : Icons.description_outlined,
                color:
                    complete ? AppStatusColors.of(context, StatusTone.success).foreground : theme.colorScheme.primary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: Text('$done of $total required documents', style: theme.textTheme.titleMedium)),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: LinearProgressIndicator(value: done / total, minHeight: 6),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            complete
                ? 'All required documents are in. You can submit the vehicle for verification.'
                : 'Upload the rest, then submit the vehicle for verification.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'JPG, PNG or PDF, up to 5 MB each.',
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _DocCard extends StatefulWidget {
  const _DocCard({
    required this.api,
    required this.vehicleId,
    required this.docType,
    required this.label,
    required this.pickFile,
    required this.onUploaded,
    this.doc,
  });

  final VehicleApi api;
  final String vehicleId;
  final String docType;
  final String label;
  final Future<PickedVehicleFile?> Function() pickFile;
  final VoidCallback onUploaded;
  final VehicleDocument? doc;

  @override
  State<_DocCard> createState() => _DocCardState();
}

class _DocCardState extends State<_DocCard> {
  bool _uploading = false;

  Future<void> _upload() async {
    final PickedVehicleFile? file;
    try {
      file = await widget.pickFile();
    } catch (e) {
      if (mounted) showSnack(context, 'Could not open the file: $e');
      return;
    }
    if (file == null || !mounted) return; // user cancelled
    if (file.bytes.length > _maxBytes) {
      showSnack(context, 'File is larger than 5 MB.');
      return;
    }

    // Show the file first, so the driver can check it is the right one.
    final go = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _UploadPreview(label: widget.label, file: file!),
    );
    if (go != true || !mounted) return;

    setState(() => _uploading = true);
    try {
      await widget.api.uploadDocument(widget.vehicleId, widget.docType, file.bytes, file.name);
      if (!mounted) return;
      showSnack(context, '${widget.label} uploaded');
      widget.onUploaded();
    } catch (e) {
      if (mounted) showSnack(context, '$e');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  /// Opens an uploaded photo full screen. Pinch to zoom.
  void _view(VehicleDocument doc) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: InteractiveViewer(
                child: Image.network(
                  doc.fileUrl,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) =>
                      const Padding(padding: EdgeInsets.all(AppSpacing.xl), child: Text('Could not load the photo.')),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Row(
                children: [
                  Expanded(child: Text(widget.label, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final doc = widget.doc;
    final uploadedAt = doc?.uploadedAt;
    final canView = doc != null && !doc.isPdf;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Tooltip(
                  message: canView ? 'View photo' : widget.label,
                  child: InkWell(
                    onTap: canView ? () => _view(doc) : null,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    child: _Thumbnail(doc: doc),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.label, style: theme.textTheme.titleSmall),
                      const SizedBox(height: AppSpacing.xs),
                      FittedBox(fit: BoxFit.scaleDown, child: StatusBadge(doc?.status ?? 'MISSING')),
                      if (uploadedAt != null) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'Uploaded ${formatDate(uploadedAt.toLocal())}',
                          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                if (_uploading)
                  const Padding(
                    padding: EdgeInsets.all(AppSpacing.md),
                    child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                else if (doc == null)
                  FilledButton.tonal(onPressed: _upload, child: const Text('Upload'))
                else
                  OutlinedButton(onPressed: _upload, child: const Text('Replace')),
              ],
            ),
            if (doc?.status == 'REJECTED')
              const VehicleNotice(
                tone: StatusTone.danger,
                icon: Icons.error_outline,
                text: 'The admin rejected this file. Upload a clear, new copy.',
              ),
          ],
        ),
      ),
    );
  }
}

/// A small square: the photo, a PDF icon, or an upload icon when nothing is uploaded.
class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.doc});
  final VehicleDocument? doc;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final doc = this.doc;
    Widget icon(IconData data) => Icon(data, color: colors.outline);
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Container(
        width: 56,
        height: 56,
        color: colors.surfaceContainerHigh,
        child: doc == null
            ? icon(Icons.upload_file)
            : doc.isPdf
                ? icon(Icons.picture_as_pdf_outlined)
                : Image.network(doc.fileUrl, fit: BoxFit.cover, errorBuilder: (_, __, ___) => icon(Icons.broken_image)),
      ),
    );
  }
}

/// Bottom sheet that shows the chosen file before it is uploaded.
class _UploadPreview extends StatelessWidget {
  const _UploadPreview({required this.label, required this.file});
  final String label;
  final PickedVehicleFile file;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    Widget placeholder(IconData data, String text) => Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(data, size: 48, color: colors.outline),
            const SizedBox(height: AppSpacing.sm),
            Text(text, style: theme.textTheme.bodySmall),
          ],
        );

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Upload $label?', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Check that the file is clear and easy to read.',
              style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: AppSpacing.md),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: Container(
                height: 220,
                color: colors.surfaceContainerHigh,
                child: file.isPdf
                    ? placeholder(Icons.picture_as_pdf_outlined, 'PDF document')
                    : Image.memory(
                        Uint8List.fromList(file.bytes),
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => placeholder(Icons.image_not_supported_outlined, 'No preview'),
                      ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Icon(
                  file.isPdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined,
                  size: 18,
                  color: colors.outline,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    file.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                Text(fileSizeLabel(file.bytes.length), style: theme.textTheme.bodySmall),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed: () => Navigator.pop(context, true),
                    icon: const Icon(Icons.cloud_upload_outlined),
                    label: const Text('Upload'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
