import 'package:flutter/widgets.dart';

import '../../../design/design.dart';
import '../../../l10n/app_localizations.dart';
import '../data/task_store.dart';
import '../domain/models.dart';
import 'task_presentation.dart';

/// Opens the editor for a list's name, colour and icon.
///
/// Changes apply as they are made. [onDelete] runs after the editor closed,
/// in the caller's context, so the caller can navigate and show an undo.
Future<void> showListEditor(
  BuildContext context, {
  required TaskStore store,
  required String listId,
  required VoidCallback onDelete,
}) async {
  final l10n = AppLocalizations.of(context);
  var deleteRequested = false;
  await showAppModal<void>(
    context: context,
    dismissLabel: l10n.done,
    builder: (_) => _ListEditor(
      store: store,
      listId: listId,
      onDelete: () => deleteRequested = true,
    ),
  );
  if (deleteRequested) onDelete();
}

class _ListEditor extends StatefulWidget {
  const _ListEditor({
    required this.store,
    required this.listId,
    required this.onDelete,
  });

  final TaskStore store;
  final String listId;
  final VoidCallback onDelete;

  @override
  State<_ListEditor> createState() => _ListEditorState();
}

class _ListEditorState extends State<_ListEditor> {
  late final TextEditingController _name = TextEditingController(
    text: widget.store.listById(widget.listId)?.name ?? '',
  );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _close() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final l10n = AppLocalizations.of(context);
    final store = widget.store;

    return AppModalPanel(
      width: tokens.metrics.inspectorWidth,
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final list = store.listById(widget.listId);
          if (list == null) return const SizedBox.shrink();
          final accent = colors.hue(hueOf(list.color));
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  l10n.listInfoTitle,
                  style: tokens.typography.headline.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
              ),
              SizedBox(height: spacing.md),
              Row(
                children: [
                  AppIconBadge(
                    icon: iconOf(list.icon),
                    accent: accent,
                    size: AppBadgeSize.medium,
                  ),
                  SizedBox(width: spacing.md),
                  Expanded(
                    child: AppTextArea(
                      controller: _name,
                      placeholder: l10n.listName,
                      minLines: 1,
                      maxLines: 1,
                      // On a phone the keyboard would cover the colours
                      // and symbols below.
                      autofocus: !tokens.isTouchPlatform,
                      onChanged: (name) =>
                          store.updateList(list.id, name: name),
                      onSubmitted: (_) => _close(),
                    ),
                  ),
                ],
              ),
              AppSectionHeader(label: l10n.listColor),
              Wrap(
                spacing: spacing.sm,
                runSpacing: spacing.sm,
                children: [
                  for (final color in ListColor.values)
                    _ColorOption(
                      accent: colors.hue(hueOf(color)),
                      selected: color == list.color,
                      label: l10n.colorName(color.name),
                      onPressed: () => store.updateList(list.id, color: color),
                    ),
                ],
              ),
              AppSectionHeader(label: l10n.listIcon),
              Wrap(
                spacing: spacing.sm,
                runSpacing: spacing.sm,
                children: [
                  for (final icon in ListIcon.values)
                    _IconOption(
                      icon: iconOf(icon),
                      accent: accent,
                      selected: icon == list.icon,
                      label: l10n.iconName(icon.name),
                      onPressed: () => store.updateList(list.id, icon: icon),
                    ),
                ],
              ),
              SizedBox(height: spacing.xl),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: AppButton(
                      label: l10n.deleteList,
                      icon: AppIcons.delete,
                      variant: AppButtonVariant.destructive,
                      onPressed: () {
                        widget.onDelete();
                        _close();
                      },
                    ),
                  ),
                  SizedBox(width: spacing.md),
                  Flexible(
                    child: AppButton(
                      label: l10n.done,
                      variant: AppButtonVariant.filled,
                      onPressed: _close,
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Round colour swatch; the selected one carries a check mark so the choice
/// does not rely on colour alone.
class _ColorOption extends StatelessWidget {
  const _ColorOption({
    required this.accent,
    required this.selected,
    required this.label,
    required this.onPressed,
  });

  final AppAccent accent;
  final bool selected;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final size = tokens.metrics.controlHeight;
    return AppPressable(
      onPressed: onPressed,
      selected: selected,
      semanticLabel: label,
      focusRingRadius: BorderRadius.circular(size),
      builder: (context, state) => AnimatedScale(
        scale: state.pressed ? tokens.motion.pressScaleSmall : 1,
        duration: tokens.motion.quick,
        curve: tokens.motion.standardCurve,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(color: accent.fill, shape: BoxShape.circle),
          child: selected
              ? Icon(
                  AppIcons.check,
                  size: tokens.metrics.glyphMedium,
                  color: accent.onFill,
                )
              : null,
        ),
      ),
    );
  }
}

class _IconOption extends StatelessWidget {
  const _IconOption({
    required this.icon,
    required this.accent,
    required this.selected,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final AppAccent accent;
  final bool selected;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final size = tokens.metrics.controlHeight;
    return AppPressable(
      onPressed: onPressed,
      selected: selected,
      semanticLabel: label,
      focusRingRadius: BorderRadius.circular(size),
      builder: (context, state) => AnimatedContainer(
        duration: tokens.motion.quick,
        curve: tokens.motion.standardCurve,
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: selected
              ? accent.fill
              : state.hovered
              ? colors.fillSelected
              : colors.fillField,
        ),
        child: Icon(
          icon,
          size: tokens.metrics.glyphMedium,
          color: selected ? accent.onFill : colors.textSecondary,
        ),
      ),
    );
  }
}
