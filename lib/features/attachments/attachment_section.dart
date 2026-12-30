import 'dart:async';
import 'dart:io' show File;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/file_dialogs.dart';
import '../../platform/file_drag.dart';
import '../../platform/open_url.dart';
import '../tasks/domain/models.dart';
import 'attachment_service.dart';

/// The files of a task in its details: name, size and, for images, a
/// preview. Click to open; on Windows, drag one out into Explorer.
class AttachmentSection extends StatelessWidget {
  const AttachmentSection({
    super.key,
    required this.task,
    required this.service,
  });

  final Task task;
  final AttachmentService service;

  Future<void> _pick(BuildContext context) async {
    final paths = await FileDialogs.pickFiles();
    if (paths.isEmpty) return;
    try {
      await service.addFiles(task.id, paths);
    } on AttachmentsNotAdded catch (error) {
      if (!context.mounted) return;
      AppToastHost.show(
        context,
        message: AppLocalizations.of(
          context,
        ).attachmentAddFailed(error.names.join(', ')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final spacing = tokens.spacing;
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSectionHeader(label: l10n.attachments),
        for (final attachment in task.attachments)
          Padding(
            padding: EdgeInsets.only(bottom: spacing.sm),
            child: AttachmentTile(
              key: ValueKey(attachment.key),
              taskId: task.id,
              attachment: attachment,
              service: service,
            ),
          ),
        if (task.attachments.isEmpty && FileDrag.supported)
          Padding(
            padding: EdgeInsets.only(bottom: spacing.sm),
            child: Text(
              l10n.attachmentsDropHint,
              style: tokens.typography.caption.copyWith(
                color: tokens.colors.textSecondary,
              ),
            ),
          ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppButton(
            label: l10n.attachmentAdd,
            icon: AppIcons.attachment,
            onPressed: () => _pick(context),
          ),
        ),
      ],
    );
  }
}

/// One file of a task.
class AttachmentTile extends StatefulWidget {
  const AttachmentTile({
    super.key,
    required this.taskId,
    required this.attachment,
    required this.service,
  });

  final String taskId;
  final Attachment attachment;
  final AttachmentService service;

  @override
  State<AttachmentTile> createState() => _AttachmentTileState();
}

class _AttachmentTileState extends State<AttachmentTile> {
  /// The file on this device, checked readable by the service.
  String? _local;
  bool _loading = false;
  bool _failed = false;

  Attachment get _attachment => widget.attachment;

  /// Files up to this size are fetched as soon as they are shown, so an
  /// image previews and a drag out can start at once.
  static const _prefetchLimit = 25 * 1024 * 1024;

  @override
  void initState() {
    super.initState();
    _local = widget.service.localPathNow(_attachment);
    final small = (_attachment.size ?? 0) <= _prefetchLimit;
    if (_local == null && small && widget.service.canDownload(_attachment)) {
      unawaited(_fetch());
    }
  }

  Future<String?> _fetch() async {
    if (_local case final local?) return local;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final path = await widget.service.localPath(_attachment);
      if (mounted) setState(() => _local = path);
      return path;
    } on Object {
      if (mounted) setState(() => _failed = true);
      return null;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open() async {
    if (!widget.service.canDownload(_attachment)) {
      // A link to another server: the browser can sign in there.
      final url = _attachment.url;
      if (url != null) await openUrl(url);
      return;
    }
    final path = await _fetch();
    if (path != null) await openLocalFile(path, mimeType: _attachment.mimeType);
  }

  Future<void> _save() async {
    final path = await _fetch();
    if (path == null) return;
    try {
      await FileDialogs.saveFile(
        path,
        suggestedName: _attachment.name,
        mimeType: _attachment.mimeType ?? 'application/octet-stream',
      );
    } on SaveFailedException {
      if (!mounted) return;
      AppToastHost.show(
        context,
        message: AppLocalizations.of(context).saveFailed,
      );
    }
  }

  void _dragOut() {
    final local = _local;
    // The drag must start while the button is down; a file still being
    // downloaded cannot come along yet.
    if (local != null) unawaited(FileDrag.start([local]));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final typography = tokens.typography;
    final l10n = AppLocalizations.of(context);
    final local = _local;
    final status = _failed
        ? l10n.attachmentUnavailable
        : !_attachment.isUploaded
        ? l10n.attachmentPending
        : _loading
        ? l10n.attachmentLoading
        : null;
    final size = _attachment.size;
    final caption = [
      if (size != null) formatFileSize(size),
      ?status,
    ].join(' · ');

    final tile = AppPressable(
      onPressed: _open,
      focusRingRadius: BorderRadius.circular(tokens.radii.md),
      semanticLabel: l10n.attachmentOpen(_attachment.name),
      builder: (context, state) => DecoratedBox(
        decoration: BoxDecoration(
          color: state.hovered ? colors.fillHover : colors.fillField,
          borderRadius: BorderRadius.circular(tokens.radii.md),
        ),
        child: Padding(
          padding: EdgeInsets.all(spacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_attachment.isImage && local != null) ...[
                _Preview(path: local),
                SizedBox(height: spacing.sm),
              ],
              Row(
                children: [
                  Icon(
                    _attachment.isImage ? AppIcons.photo : AppIcons.document,
                    size: tokens.metrics.iconSize,
                    color: colors.textSecondary,
                  ),
                  SizedBox(width: spacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _attachment.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: typography.body.copyWith(
                            color: colors.textPrimary,
                          ),
                        ),
                        if (caption.isNotEmpty)
                          Text(
                            caption,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: typography.caption.copyWith(
                              color: _failed
                                  ? colors.textDanger
                                  : colors.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ),
                  AppIconButton(
                    icon: AppIcons.download,
                    semanticLabel: l10n.attachmentSave(_attachment.name),
                    onPressed: widget.service.canDownload(_attachment)
                        ? _save
                        : null,
                  ),
                  AppIconButton(
                    icon: AppIcons.close,
                    semanticLabel: l10n.attachmentRemove(_attachment.name),
                    onPressed: () =>
                        widget.service.remove(widget.taskId, _attachment),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (!FileDrag.supported) return tile;
    // A press that moves starts the system drag; a click still opens.
    return RawGestureDetector(
      gestures: {
        PanGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<PanGestureRecognizer>(
              PanGestureRecognizer.new,
              (recognizer) => recognizer.onStart = (_) => _dragOut(),
            ),
      },
      child: MouseRegion(
        cursor: local == null ? MouseCursor.defer : SystemMouseCursors.grab,
        child: tile,
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return LayoutBuilder(
      builder: (context, constraints) {
        final ratio = MediaQuery.devicePixelRatioOf(context);
        return ClipRRect(
          borderRadius: BorderRadius.circular(tokens.radii.sm),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: tokens.metrics.attachmentPreviewHeight,
            ),
            child: Image.file(
              // fsguard: allow(Image.file reads the file itself; the service checked the path)
              File(path),
              // Decoded at display size: a phone photo would otherwise take
              // around 50 MB of memory for a thumbnail.
              cacheWidth: (constraints.maxWidth * ratio).round(),
              fit: BoxFit.contain,
              errorBuilder: (context, _, _) => const SizedBox.shrink(),
            ),
          ),
        );
      },
    );
  }
}

/// "1,2 MB" style sizes, in the decimal units file managers use.
String formatFileSize(int bytes) {
  if (bytes < 1000) return '$bytes B';
  const units = ['kB', 'MB', 'GB'];
  var value = bytes / 1000;
  var unit = 0;
  while (value >= 1000 && unit < units.length - 1) {
    value /= 1000;
    unit++;
  }
  final digits = value < 10 ? 1 : 0;
  return '${value.toStringAsFixed(digits)} ${units[unit]}';
}
