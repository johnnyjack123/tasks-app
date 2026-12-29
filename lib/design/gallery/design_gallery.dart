/// Developer gallery showing every design-system component in every state.
///
/// This is the verification surface for visual changes: check a component
/// here across light/dark and every theme axis before calling it done.
/// Labels are developer-facing and therefore not localized.
library;

import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';

import '../design.dart';

enum _BrightnessChoice { light, dark, both }

/// Full-screen gallery with theme-axis controls.
class DesignGallery extends StatefulWidget {
  const DesignGallery({super.key});

  @override
  State<DesignGallery> createState() => _DesignGalleryState();
}

class _DesignGalleryState extends State<DesignGallery> {
  _BrightnessChoice _brightness = _BrightnessChoice.both;
  AppThemeConfig _config = const AppThemeConfig();
  bool _reduceMotion = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final spacing = tokens.spacing;

    Widget pane(Brightness brightness) => Expanded(
      child: DesignGalleryPane(
        brightness: brightness,
        config: _config,
        reduceMotion: _reduceMotion,
      ),
    );

    return ColoredBox(
      color: tokens.colors.sidebar,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.all(spacing.md),
              child: Wrap(
                spacing: spacing.lg,
                runSpacing: spacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  AppIconButton(
                    icon: AppIcons.back,
                    semanticLabel: 'Back',
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  _segmented<_BrightnessChoice>(
                    _brightness,
                    _BrightnessChoice.values,
                    (v) => setState(() => _brightness = v),
                  ),
                  _segmented<AppDensity>(
                    _config.density,
                    AppDensity.values,
                    (v) =>
                        setState(() => _config = _config.copyWith(density: v)),
                  ),
                  _segmented<AppSeparation>(
                    _config.separation,
                    AppSeparation.values,
                    (v) => setState(
                      () => _config = _config.copyWith(separation: v),
                    ),
                  ),
                  _segmented<AppShape>(
                    _config.shape,
                    AppShape.values,
                    (v) => setState(() => _config = _config.copyWith(shape: v)),
                  ),
                  _segmented<AppMaterial>(
                    _config.material,
                    AppMaterial.values,
                    (v) =>
                        setState(() => _config = _config.copyWith(material: v)),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CupertinoSwitch(
                        value: _reduceMotion,
                        onChanged: (v) => setState(() => _reduceMotion = v),
                      ),
                      SizedBox(width: spacing.xs),
                      const Text('Reduced motion'),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_brightness != _BrightnessChoice.dark)
                    pane(Brightness.light),
                  if (_brightness != _BrightnessChoice.light)
                    pane(Brightness.dark),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _segmented<T extends Enum>(
    T value,
    List<T> values,
    ValueChanged<T> onChanged,
  ) {
    return CupertinoSlidingSegmentedControl<T>(
      groupValue: value,
      children: {for (final v in values) v: Text(v.name)},
      onValueChanged: (v) {
        if (v != null) onChanged(v);
      },
    );
  }
}

/// One themed column of the gallery; also rendered by the golden tests.
class DesignGalleryPane extends StatefulWidget {
  const DesignGalleryPane({
    super.key,
    required this.brightness,
    this.config = const AppThemeConfig(),
    this.reduceMotion = false,
  });

  final Brightness brightness;
  final AppThemeConfig config;
  final bool reduceMotion;

  @override
  State<DesignGalleryPane> createState() => _DesignGalleryPaneState();
}

class _DesignGalleryPaneState extends State<DesignGalleryPane> {
  final _empty = TextEditingController();
  final _filled = TextEditingController(text: 'Steuererklärung abschließen');
  final _notes = TextEditingController(
    text: 'Belege liegen im blauen Ordner.\nFrist: 31. Juli',
  );
  final _searchEmpty = TextEditingController();
  final _searchFilled = TextEditingController(text: 'Porto');
  final _server = TextEditingController(text: 'https://cloud.example.com');
  final _secret = TextEditingController(text: 'app-password');
  bool _checked = false;

  @override
  void dispose() {
    _empty.dispose();
    _filled.dispose();
    _notes.dispose();
    _searchEmpty.dispose();
    _searchFilled.dispose();
    _server.dispose();
    _secret.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = AppThemeData.resolve(
      brightness: widget.brightness,
      platform: defaultTargetPlatform,
      config: widget.config,
      reduceMotion:
          widget.reduceMotion || MediaQuery.disableAnimationsOf(context),
    );

    return AppThemeScope(
      data: data,
      child: Builder(
        builder: (context) {
          final content = Padding(
            padding: EdgeInsets.all(data.spacing.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: _sections(context),
            ),
          );
          return ColoredBox(
            color: data.colors.canvas,
            child: SingleChildScrollView(child: content),
          );
        },
      ),
    );
  }

  List<Widget> _sections(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final blue = colors.hue(AppHue.blue);

    return [
      Text(
        widget.brightness == Brightness.light ? 'Light' : 'Dark',
        style: tokens.typography.largeTitle.copyWith(color: colors.textPrimary),
      ),
      _Section('Surfaces', [
        _Swatch('canvas', colors.canvas),
        _Swatch('sidebar', colors.sidebar),
        _Swatch('surfaceRaised', colors.surfaceRaised),
        _Swatch('fillHover', colors.fillHover, over: colors.sidebar),
        _Swatch('fillSelected', colors.fillSelected, over: colors.sidebar),
        _Swatch('fillPressed', colors.fillPressed, over: colors.sidebar),
        _Swatch('borderStrong', colors.borderStrong),
        _Swatch('focusRing', colors.focusRing),
      ]),
      _Section('Text', [
        _TextSample('textPrimary', colors.textPrimary),
        _TextSample('textSecondary', colors.textSecondary),
        _TextSample('textPlaceholder', colors.textPlaceholder),
        _TextSample('textDanger', colors.textDanger),
        _TextSample('accentText', colors.accentText),
        _State(
          'cut after two lines, end fading',
          SizedBox(
            width: 220,
            child: AppStrikethroughText(
              'Fahrrad zur Inspektion bringen, vorher Luft aufpumpen und die '
              'Kette ölen',
              struck: false,
              maxLines: 2,
              style: tokens.typography.body.copyWith(color: colors.textPrimary),
              struckColor: colors.textSecondary,
            ),
          ),
        ),
      ]),
      _Section('Hues: badge · text · check', [
        for (final hue in AppHue.values)
          _State(
            hue.name,
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppIconBadge(
                  icon: AppIcons.listGeneric,
                  accent: colors.hue(hue),
                ),
                SizedBox(width: spacing.xs),
                Text(
                  'Aa',
                  style: tokens.typography.bodyEmphasis.copyWith(
                    color: colors.hue(hue).text,
                  ),
                ),
                SizedBox(width: spacing.xs),
                AppCheckCircle(
                  checked: true,
                  accent: colors.hue(hue),
                  onChanged: (_) {},
                  semanticLabel: hue.name,
                ),
              ],
            ),
          ),
      ]),
      _Section('Typography', [
        for (final (name, style) in [
          ('largeTitle', tokens.typography.largeTitle),
          ('title', tokens.typography.title),
          ('headline', tokens.typography.headline),
          ('body', tokens.typography.body),
          ('bodyEmphasis', tokens.typography.bodyEmphasis),
          ('callout', tokens.typography.callout),
          ('caption', tokens.typography.caption),
          ('captionEmphasis', tokens.typography.captionEmphasis),
          ('metric 0123456789', tokens.typography.metric),
        ])
          _State(
            name,
            Text(
              'Grüße · Überfällig 12',
              style: style.copyWith(color: colors.textPrimary),
            ),
          ),
      ], vertical: true),
      _Section('Check circle', [
        _State(
          'interactive',
          AppCheckCircle(
            checked: _checked,
            accent: blue,
            onChanged: (v) => setState(() => _checked = v),
            semanticLabel: 'Interactive',
          ),
        ),
        for (final (label, checked) in [('default', false), ('checked', true)])
          ..._forcedStates(
            label,
            (enabled) => AppCheckCircle(
              checked: checked,
              accent: blue,
              onChanged: enabled ? (_) {} : null,
              semanticLabel: label,
            ),
          ),
      ]),
      _Section('Smart tile', [
        for (final (label, selected) in [
          ('default', false),
          ('selected', true),
        ])
          ..._forcedStates(
            label,
            (enabled) => SizedBox(
              width: 150,
              child: AppSmartTile(
                icon: AppIcons.today,
                label: 'Heute',
                count: 12,
                accent: blue,
                selected: selected,
                onPressed: enabled ? () {} : null,
              ),
            ),
            background: colors.sidebar,
          ),
        for (final hue in [AppHue.red, AppHue.graphite, AppHue.orange])
          _State(
            '${hue.name} selected',
            SizedBox(
              width: 150,
              child: AppSmartTile(
                icon: AppIcons.flagFilled,
                label: 'Markiert',
                count: 3,
                accent: colors.hue(hue),
                selected: true,
                onPressed: () {},
              ),
            ),
            background: colors.sidebar,
          ),
      ]),
      _Section('Sidebar item', [
        for (final (label, selected) in [
          ('default', false),
          ('selected', true),
        ])
          ..._forcedStates(
            label,
            (enabled) => SizedBox(
              width: 230,
              child: AppSidebarItem(
                leading: AppIconBadge(
                  icon: AppIcons.listHome,
                  accent: colors.hue(AppHue.purple),
                ),
                label: 'Privat',
                trailing: '5',
                selected: selected,
                onPressed: enabled ? () {} : null,
              ),
            ),
            background: colors.sidebar,
          ),
        _State(
          'long German label',
          SizedBox(
            width: 230,
            child: AppSidebarItem(
              leading: AppIconBadge(
                icon: AppIcons.listTravel,
                accent: colors.hue(AppHue.teal),
              ),
              label:
                  'Wohnungsrenovierung und Umzugsvorbereitungen Süddeutschland',
              trailing: '128',
              onPressed: () {},
            ),
          ),
          background: colors.sidebar,
        ),
      ]),
      _Section('Icon button', [
        ..._forcedStates(
          'default',
          (enabled) => AppIconButton(
            icon: AppIcons.more,
            semanticLabel: 'More',
            onPressed: enabled ? () {} : null,
          ),
        ),
        _State(
          'active (accent)',
          AppIconButton(
            icon: AppIcons.info,
            semanticLabel: 'Info',
            active: true,
            onPressed: () {},
          ),
        ),
        _State(
          'active (orange)',
          AppIconButton(
            icon: AppIcons.flagFilled,
            semanticLabel: 'Flag',
            active: true,
            activeAccent: colors.hue(AppHue.orange),
            onPressed: () {},
          ),
        ),
        const _State('pops (press it)', _PoppingFlag()),
        _State(
          'busy (turning stopped here)',
          // The turn loops; stopped so the gallery can settle for goldens.
          TickerMode(
            enabled: false,
            child: AppIconButton(
              icon: AppIcons.sync,
              semanticLabel: 'Sync',
              busy: true,
              onPressed: () {},
            ),
          ),
        ),
        _State(
          'danger',
          AppIconButton(
            icon: AppIcons.warning,
            semanticLabel: 'Sync failed',
            danger: true,
            onPressed: () {},
          ),
        ),
      ]),
      _Section('Label button', [
        ..._forcedStates(
          'default',
          (enabled) => AppLabelButton(
            icon: AppIcons.add,
            label: 'Liste hinzufügen',
            onPressed: enabled ? () {} : null,
          ),
          background: colors.sidebar,
        ),
      ]),
      _Section('Button', [
        for (final variant in AppButtonVariant.values)
          ..._forcedStates(
            variant.name,
            (enabled) => AppButton(
              label: variant == AppButtonVariant.destructive
                  ? 'Aufgabe löschen'
                  : 'Rückgängig',
              icon: variant == AppButtonVariant.destructive
                  ? AppIcons.delete
                  : null,
              variant: variant,
              onPressed: enabled ? () {} : null,
            ),
          ),
      ]),
      _Section('Chip, switch, disclosure', [
        for (final (label, selected) in [
          ('chip', false),
          ('chip selected', true),
        ])
          ..._forcedStates(
            label,
            (enabled) => AppChip(
              label: 'Morgen',
              selected: selected,
              onPressed: enabled ? () {} : null,
            ),
          ),
        for (final value in [false, true])
          _State(
            'switch ${value ? 'on' : 'off'}',
            AppSwitch(
              value: value,
              onChanged: (_) {},
              semanticLabel: 'Markiert',
            ),
          ),
        for (final expanded in [false, true])
          ..._forcedStates(
            'disclosure ${expanded ? 'expanded' : 'collapsed'}',
            (enabled) => AppDisclosure(
              expanded: expanded,
              onPressed: () {},
              semanticLabel: 'Unteraufgaben',
            ),
          ),
      ]),
      _Section('Segmented control, window caption', [
        ..._forcedStates(
          'segmented',
          (enabled) => SizedBox(
            width: 240,
            child: AppSegmentedControl<AppThemeMode>(
              value: AppThemeMode.light,
              options: const {
                AppThemeMode.system: 'System',
                AppThemeMode.light: 'Hell',
                AppThemeMode.dark: 'Dunkel',
              },
              onChanged: enabled ? (_) {} : null,
            ),
          ),
        ),
        for (final maximized in [false, true])
          ..._forcedStates(
            maximized ? 'caption maximized' : 'caption',
            (enabled) => AppWindowCaptionButtons(
              maximized: maximized,
              onMinimize: () {},
              onToggleMaximize: () {},
              onClose: () {},
              minimizeLabel: 'Minimieren',
              maximizeLabel: 'Maximieren',
              restoreLabel: 'Verkleinern',
              closeLabel: 'Schließen',
            ),
            // Caption buttons are never disabled; skip that last state.
          ).take(4),
      ]),
      _Section('Calendar', [
        _State(
          'selected · today marked',
          SizedBox(
            width: 280,
            child: AppCalendar(
              selected: DateTime(2026, 12, 11),
              today: DateTime(2026, 12, 8),
              onSelected: (_) {},
              previousMonthLabel: 'Vorheriger Monat',
              nextMonthLabel: 'Nächster Monat',
            ),
          ),
        ),
      ]),
      _Section('Liquid Glass (forced, over a busy backdrop)', [
        for (final (label, size) in [
          ('panel', const Size(220, 96)),
          ('pill', const Size(140, 44)),
        ])
          _State(label, _GlassSample(panelSize: size)),
      ]),
      _Section('Mica backdrop (over a sample wallpaper)', [
        for (final active in [true, false])
          _State(
            active ? 'window active' : 'window inactive',
            _MicaSample(active: active),
          ),
      ]),
      _Section('Pages: grouped rows, choices, floating button', [
        _State(
          'form section',
          SizedBox(
            width: 360,
            child: AppFormSection(
              header: 'Darstellung',
              footer: 'Eine Erklärung unter der Karte.',
              children: [
                AppFormRow(
                  leading: AppIconBadge(
                    icon: AppIcons.language,
                    accent: colors.hue(AppHue.blue),
                    square: true,
                  ),
                  title: 'Sprache',
                  value: 'Deutsch',
                  trailing: Icon(
                    AppIcons.choose,
                    size: tokens.metrics.disclosureSize,
                    color: colors.textPlaceholder,
                  ),
                  onPressed: () {},
                ),
                AppFormRow(
                  leading: AppIconBadge(
                    icon: AppIcons.glass,
                    accent: colors.hue(AppHue.cyan),
                    square: true,
                  ),
                  title: 'Liquid Glass',
                  subtitle: 'Menüs, Panels und Leisten aus Glas',
                  trailing: AppSwitch(
                    value: true,
                    onChanged: (_) {},
                    semanticLabel: 'Liquid Glass',
                  ),
                ),
                AppFormRow(
                  leading: AppIconBadge(
                    icon: AppIcons.cloud,
                    accent: colors.hue(AppHue.blue),
                    square: true,
                  ),
                  title: 'anna auf cloud.example.com',
                  subtitle: 'Synchronisierung fehlgeschlagen',
                  alert: true,
                  chevron: true,
                  onPressed: () {},
                ),
                AppFormRow(title: 'Verbinden', accent: true, onPressed: () {}),
                AppFormRow(
                  title: 'Verbinden (gesperrt)',
                  accent: true,
                  enabled: false,
                  onPressed: () {},
                ),
                AppFormRow(
                  title: 'Abmelden',
                  destructive: true,
                  onPressed: () {},
                ),
              ],
            ),
          ),
          background: colors.groupedBackground,
        ),
        _State(
          'form row · hover',
          SizedBox(
            width: 280,
            child: AppInteractionOverride(
              hovered: true,
              child: AppFormSection(
                children: [
                  AppFormRow(title: 'Backup exportieren', onPressed: () {}),
                ],
              ),
            ),
          ),
          background: colors.groupedBackground,
        ),
        _State(
          'form field rows',
          SizedBox(
            width: 280,
            child: AppFormSection(
              footer: 'Fehler unter der Karte',
              footerAlert: true,
              children: [
                AppFormFieldRow(
                  label: 'Server-Adresse',
                  placeholder: 'cloud.example.com',
                  controller: _server,
                ),
              ],
            ),
          ),
          background: colors.groupedBackground,
        ),
        _State(
          'menu of choices',
          AppMenuPanel(
            autofocus: false,
            onClose: () {},
            entries: [
              AppMenuItem(
                label: 'Komfortabel',
                checked: true,
                onSelected: () {},
              ),
              AppMenuItem(label: 'Kompakt', onSelected: () {}),
            ],
          ),
          background: colors.canvas,
        ),
        _State(
          'floating button',
          AppFloatingButton(
            icon: AppIcons.addPlain,
            semanticLabel: 'Neue Aufgabe',
            onPressed: () {},
          ),
          background: colors.canvas,
        ),
        _State(
          'floating button · pressed',
          AppInteractionOverride(
            pressed: true,
            child: AppFloatingButton(
              icon: AppIcons.addPlain,
              semanticLabel: 'Neue Aufgabe',
              onPressed: () {},
            ),
          ),
          background: colors.canvas,
        ),
      ]),
      _Section('Menu, toast, surfaces', [
        _State(
          'menu',
          AppMenuPanel(
            autofocus: false,
            onClose: () {},
            entries: [
              AppMenuItem(
                label: 'Details anzeigen',
                icon: AppIcons.info,
                shortcut: 'Strg+I',
                onSelected: () {},
              ),
              AppMenuItem(
                label: 'Markieren',
                icon: AppIcons.flagFilled,
                onSelected: () {},
              ),
              AppMenuItem(
                label: 'Zur Unteraufgabe machen',
                icon: AppIcons.indent,
                enabled: false,
                onSelected: () {},
              ),
              const AppMenuSeparator(),
              const AppMenuSectionLabel('Verschieben nach'),
              AppMenuItem(
                label: 'Arbeit',
                leading: AppIconBadge(
                  icon: AppIcons.listWork,
                  accent: colors.hue(AppHue.orange),
                ),
                onSelected: () {},
              ),
              const AppMenuSeparator(),
              AppMenuItem(
                label: 'Aufgabe löschen',
                icon: AppIcons.delete,
                destructive: true,
                shortcut: 'Entf',
                onSelected: () {},
              ),
            ],
          ),
          background: colors.canvas,
        ),
        _State(
          'menu item · hover',
          AppInteractionOverride(
            hovered: true,
            child: AppMenuPanel(
              autofocus: false,
              onClose: () {},
              entries: [
                AppMenuItem(
                  label: 'Details anzeigen',
                  icon: AppIcons.info,
                  shortcut: 'Strg+I',
                  onSelected: () {},
                ),
              ],
            ),
          ),
        ),
        _State(
          'toast',
          AppToastView(
            message: '„Wäsche waschen“ gelöscht',
            actionLabel: 'Rückgängig',
            onAction: () {},
          ),
          background: colors.canvas,
        ),
        for (final level in AppSurfaceLevel.values)
          _State(
            'surface ${level.name}',
            AppSurface(
              level: level,
              padding: EdgeInsets.all(tokens.spacing.lg),
              child: Text(
                level.name,
                style: tokens.typography.body.copyWith(
                  color: colors.textPrimary,
                ),
              ),
            ),
            background: colors.sidebar,
          ),
      ]),
      _Section('Page turn, swipe off', [
        _State('page turn · settled', const _PageTurnDemo()),
        _State('page turn · held half way', const _PageTurnDemo(held: 0.5)),
        _State('swipe off (touch) · toward the end', const _SwipeDismissDemo()),
      ]),
      _Section('Drag and drop', [
        _State(
          'drag feedback',
          AppDragFeedback(
            width: 260,
            child: Row(
              children: [
                AppCheckCircle(
                  checked: false,
                  accent: blue,
                  onChanged: (_) {},
                  semanticLabel: 'Tomaten',
                ),
                SizedBox(width: tokens.spacing.md),
                Text(
                  'Tomaten',
                  style: tokens.typography.body.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
        for (final (label, progress) in [
          ('drag flight · dropped', 0.0),
          ('drag flight · on its way', 0.3),
          ('drag flight · fading into the row', 0.8),
        ])
          _State(
            label,
            _DragFlightFrame(
              progress: progress,
              child: Text(
                'Tomaten',
                style: tokens.typography.body.copyWith(
                  color: colors.textPrimary,
                ),
              ),
            ),
          ),
        _State(
          'drop indicator',
          const SizedBox(width: 220, child: AppDropIndicator(indent: 24)),
        ),
        _State(
          'drop gap · between rows',
          SizedBox(
            width: 260,
            child: AppDropGap(
              open: true,
              height: tokens.metrics.taskRowMinHeight,
              accent: blue,
            ),
          ),
        ),
        _State(
          'drop gap · as subtask',
          SizedBox(
            width: 260,
            child: AppDropGap(
              open: true,
              height: tokens.metrics.taskRowMinHeight,
              indent: tokens.metrics.checkSize + tokens.spacing.md,
              accent: blue,
            ),
          ),
        ),
        _State(
          'sidebar item · drop target',
          SizedBox(
            width: 230,
            child: AppSidebarItem(
              leading: AppIconBadge(
                icon: AppIcons.listWork,
                accent: colors.hue(AppHue.orange),
              ),
              label: 'Arbeit',
              trailing: '4',
              dropHighlighted: true,
              onPressed: () {},
            ),
          ),
          background: colors.sidebar,
        ),
        _State(
          'smart tile · drop target',
          SizedBox(
            width: 150,
            child: AppSmartTile(
              icon: AppIcons.flagFilled,
              label: 'Markiert',
              count: 3,
              accent: colors.hue(AppHue.orange),
              dropHighlighted: true,
              onPressed: () {},
            ),
          ),
          background: colors.sidebar,
        ),
      ]),
      _Section('Inputs', [
        _State(
          'inline · placeholder',
          SizedBox(
            width: 220,
            child: AppInlineTextField(
              controller: _empty,
              placeholder: 'Neue Aufgabe',
            ),
          ),
        ),
        _State(
          'inline · filled',
          SizedBox(width: 220, child: AppInlineTextField(controller: _filled)),
        ),
        _State(
          'search · empty',
          SizedBox(
            width: 220,
            child: AppSearchField(
              controller: _searchEmpty,
              placeholder: 'Suchen',
            ),
          ),
          background: colors.sidebar,
        ),
        _State(
          'search · focused',
          AppInteractionOverride(
            focused: true,
            child: SizedBox(
              width: 220,
              child: AppSearchField(
                controller: _searchFilled,
                placeholder: 'Suchen',
              ),
            ),
          ),
          background: colors.sidebar,
        ),
        _State(
          'text area',
          SizedBox(
            width: 260,
            child: AppTextArea(controller: _notes, placeholder: 'Notizen'),
          ),
        ),
        _State(
          'text area · focused',
          AppInteractionOverride(
            focused: true,
            child: SizedBox(
              width: 260,
              child: AppTextArea(controller: _empty, placeholder: 'Notizen'),
            ),
          ),
        ),
        for (final (label, controller, focused, obscure, enabled) in [
          ('field · placeholder', _empty, false, false, true),
          ('field · filled', _server, false, false, true),
          ('field · focused', _server, true, false, true),
          ('field · password', _secret, false, true, true),
          ('field · disabled', _server, false, false, false),
        ])
          _State(
            label,
            AppInteractionOverride(
              focused: focused,
              child: SizedBox(
                width: 260,
                child: AppTextField(
                  controller: controller,
                  label: obscure ? 'App-Passwort' : 'Server-Adresse',
                  placeholder: 'cloud.example.com',
                  obscureText: obscure,
                  enabled: enabled,
                ),
              ),
            ),
          ),
        for (final (label, focused, enabled) in [
          ('time · default', false, true),
          ('time · focused', true, true),
          ('time · disabled', false, false),
        ])
          _State(
            label,
            AppInteractionOverride(
              focused: focused,
              child: AppTimeField(
                value: const Duration(hours: 9, minutes: 30),
                semanticLabel: 'Uhrzeit',
                enabled: enabled,
                onChanged: (_) {},
              ),
            ),
          ),
      ]),
      _Section('Structure', [
        _State(
          'section header',
          const SizedBox(
            width: 200,
            child: AppSectionHeader(label: 'Meine Listen'),
          ),
          background: colors.sidebar,
        ),
        const _State('divider', SizedBox(width: 200, child: AppDivider())),
        ..._forcedStates(
          'collapsible header',
          (_) => SizedBox(
            width: 240,
            child: AppCollapsibleHeader(
              label: 'Erledigt',
              count: 12,
              expanded: false,
              semanticLabel: '12 erledigte Aufgaben',
              onToggle: () {},
            ),
          ),
        ).take(4),
        _State(
          'collapsible header · expanded',
          SizedBox(
            width: 240,
            child: AppCollapsibleHeader(
              label: 'Erledigt',
              count: 12,
              expanded: true,
              semanticLabel: '12 erledigte Aufgaben',
              onToggle: () {},
            ),
          ),
        ),
        for (final struck in [false, true])
          _State(
            struck ? 'strike-through · struck' : 'strike-through · open',
            SizedBox(
              width: 220,
              child: AppStrikethroughText(
                'Mehrzeiliger Titel, der umbricht und ganz durchgestrichen '
                'wird',
                struck: struck,
                style: tokens.typography.body.copyWith(
                  color: colors.textPrimary,
                ),
                struckColor: colors.textSecondary,
              ),
            ),
          ),
        const _State(
          'empty state',
          SizedBox(
            width: 260,
            child: AppEmptyState(
              icon: AppIcons.allDone,
              title: 'Keine Aufgaben',
              message: 'Alles erledigt. Genieß die freie Zeit.',
            ),
          ),
        ),
      ]),
    ];
  }

  /// The same component in default, hover, pressed, focus and disabled state.
  List<Widget> _forcedStates(
    String label,
    Widget Function(bool enabled) build, {
    Color? background,
  }) {
    return [
      _State(label, build(true), background: background),
      _State(
        '$label · hover',
        AppInteractionOverride(hovered: true, child: build(true)),
        background: background,
      ),
      _State(
        '$label · pressed',
        AppInteractionOverride(pressed: true, child: build(true)),
        background: background,
      ),
      _State(
        '$label · focus',
        AppInteractionOverride(focused: true, child: build(true)),
        background: background,
      ),
      _State('$label · disabled', build(false), background: background),
    ];
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.children, {this.vertical = false});

  final String title;
  final List<Widget> children;
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final spacing = tokens.spacing;
    return Padding(
      padding: EdgeInsets.only(top: spacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: tokens.typography.title.copyWith(
              color: tokens.colors.textPrimary,
            ),
          ),
          SizedBox(height: spacing.md),
          if (vertical)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final child in children)
                  Padding(
                    padding: EdgeInsets.only(bottom: spacing.sm),
                    child: child,
                  ),
              ],
            )
          else
            Wrap(
              spacing: spacing.md,
              runSpacing: spacing.md,
              children: children,
            ),
        ],
      ),
    );
  }
}

/// A flag that turns on and off as it is pressed, to show
/// [AppIconButton.pops], which a still picture cannot.
class _PoppingFlag extends StatefulWidget {
  const _PoppingFlag();

  @override
  State<_PoppingFlag> createState() => _PoppingFlagState();
}

class _PoppingFlagState extends State<_PoppingFlag> {
  bool _on = false;

  @override
  Widget build(BuildContext context) => AppIconButton(
    icon: _on ? AppIcons.flagFilled : AppIcons.flagOutline,
    semanticLabel: 'Flag',
    active: _on,
    activeAccent: context.tokens.colors.hue(AppHue.orange),
    pops: true,
    onPressed: () => setState(() => _on = !_on),
  );
}

/// One frame of [AppDragFlight], from where the card was dropped to the
/// outlined place of its row.
class _DragFlightFrame extends StatelessWidget {
  const _DragFlightFrame({required this.progress, required this.child});

  final double progress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final row = tokens.metrics.taskRowMinHeight;
    const width = 260.0;
    final place = Rect.fromLTWH(0, 0, width, row);
    return SizedBox(
      width: width,
      height: 3 * row,
      child: Stack(
        children: [
          Positioned.fromRect(
            rect: place,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(
                  color: tokens.colors.separator,
                  width: tokens.metrics.hairline,
                ),
                borderRadius: BorderRadius.circular(tokens.radii.md),
              ),
            ),
          ),
          AppDragFlight(
            animation: AlwaysStoppedAnimation(progress),
            from: Rect.fromLTWH(width / 3, 2 * row, width / 2, row),
            to: () => place,
            child: child,
          ),
        ],
      ),
    );
  }
}

/// [AppPageTurn] between a list and its details, turned by its buttons or a
/// sideways swipe; [held] keeps it part of the way, as under a finger.
class _PageTurnDemo extends StatefulWidget {
  const _PageTurnDemo({this.held});

  final double? held;

  @override
  State<_PageTurnDemo> createState() => _PageTurnDemoState();
}

class _PageTurnDemoState extends State<_PageTurnDemo> {
  static const _width = 260.0;

  final _backKey = GlobalKey();
  bool _front = false;

  @override
  void initState() {
    super.initState();
    final held = widget.held;
    if (held == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final page = _backKey.currentContext;
      if (page == null) return;
      final toStart = Directionality.of(page) == TextDirection.rtl ? 1 : -1;
      final delta = toStart * held * _width;
      AppPageTurn.maybeOf(page)
        ?..startForward()
        ..update(
          DragUpdateDetails(
            globalPosition: Offset.zero,
            delta: Offset(delta, 0),
            primaryDelta: delta,
          ),
        );
    });
  }

  Widget _page(String title, String button, {required bool turnTo}) {
    final tokens = context.tokens;
    return Padding(
      padding: EdgeInsets.all(tokens.spacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: tokens.typography.headline.copyWith(
              color: tokens.colors.textPrimary,
            ),
          ),
          SizedBox(height: tokens.spacing.sm),
          AppButton(
            label: button,
            onPressed: () => setState(() => _front = turnTo),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return SizedBox(
      width: _width,
      height: 120,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(tokens.radii.md),
        child: AppPageTurn(
          showFront: _front,
          onShowFrontChanged: (front) => setState(() => _front = front),
          back: ColoredBox(
            key: _backKey,
            color: tokens.colors.sidebar,
            child: _page('Liste', 'Öffnen', turnTo: true),
          ),
          front: _page('Details', 'Zurück', turnTo: false),
        ),
      ),
    );
  }
}

/// A panel to push off with [AppSwipeDismiss]; it comes back with a button.
class _SwipeDismissDemo extends StatefulWidget {
  const _SwipeDismissDemo();

  @override
  State<_SwipeDismissDemo> createState() => _SwipeDismissDemoState();
}

class _SwipeDismissDemoState extends State<_SwipeDismissDemo> {
  bool _open = true;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return SizedBox(
      width: 260,
      height: 120,
      child: ClipRect(
        child: _open
            ? AppSwipeDismiss(
                onDismissed: () => setState(() => _open = false),
                child: Padding(
                  padding: EdgeInsets.all(tokens.spacing.sm),
                  child: AppSurface(
                    level: AppSurfaceLevel.overlay,
                    padding: EdgeInsets.all(tokens.spacing.lg),
                    child: Text(
                      'Details',
                      style: tokens.typography.headline.copyWith(
                        color: tokens.colors.textPrimary,
                      ),
                    ),
                  ),
                ),
              )
            : Center(
                child: AppButton(
                  label: 'Wieder zeigen',
                  onPressed: () => setState(() => _open = true),
                ),
              ),
      ),
    );
  }
}

class _State extends StatelessWidget {
  const _State(this.label, this.child, {this.background});

  final String label;
  final Widget child;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final spacing = tokens.spacing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: tokens.typography.caption.copyWith(
            color: tokens.colors.textSecondary,
          ),
        ),
        SizedBox(height: spacing.xs),
        DecoratedBox(
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(tokens.radii.md),
          ),
          child: Padding(padding: EdgeInsets.all(spacing.sm), child: child),
        ),
      ],
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch(this.name, this.color, {this.over});

  final String name;
  final Color color;

  /// Background for translucent colours, so they are shown as composited.
  final Color? over;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final size = tokens.metrics.badgeMedium * 2;
    return _State(
      name,
      Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: over,
          borderRadius: BorderRadius.circular(tokens.radii.md),
          border: Border.all(color: tokens.colors.separator),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(tokens.radii.md),
          ),
        ),
      ),
    );
  }
}

class _TextSample extends StatelessWidget {
  const _TextSample(this.name, this.color);

  final String name;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return _State(
      name,
      Text(
        'Überfällig · 3 Unteraufgaben',
        style: tokens.typography.body.copyWith(color: color),
      ),
    );
  }
}

/// A glass surface over coloured stripes and text, so blur, saturation and
/// the refracting rim are visible whatever material the gallery shows.
class _GlassSample extends StatelessWidget {
  const _GlassSample({required this.panelSize});

  final Size panelSize;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final glassTokens = AppThemeData.resolve(
      brightness: tokens.brightness,
      platform: tokens.platform,
      config: tokens.config.copyWith(material: AppMaterial.glass),
      reduceMotion: tokens.reduceMotion,
    );
    return SizedBox(
      width: 300,
      height: 140,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final hue in AppHue.values)
                  Expanded(child: ColoredBox(color: colors.hue(hue).fill)),
              ],
            ),
          ),
          Text(
            'Glas · Glass',
            style: tokens.typography.largeTitle.copyWith(
              color: colors.textPrimary,
            ),
          ),
          AppThemeScope(
            data: glassTokens,
            child: SizedBox.fromSize(
              size: panelSize,
              child: AppSurface(
                level: AppSurfaceLevel.overlay,
                child: Center(
                  child: Text(
                    'Liquid Glass',
                    style: tokens.typography.bodyEmphasis.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A sidebar item on the Mica backdrop over a generated wallpaper.
class _MicaSample extends StatefulWidget {
  const _MicaSample({required this.active});

  final bool active;

  @override
  State<_MicaSample> createState() => _MicaSampleState();
}

class _MicaSampleState extends State<_MicaSample> {
  static const _size = Size(240, 135);
  late final ui.Image _wallpaper = _paint();

  ui.Image _paint() {
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawRect(
      Offset.zero & _size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          _size.bottomRight(Offset.zero),
          const [
            Color(0xFFE0457B),
            Color(0xFF6A5ACD),
            Color(0xFF1E90FF),
            Color(0xFF20B2AA),
          ],
          const [0, 0.35, 0.7, 1],
        ),
    );
    return recorder.endRecording().toImageSync(
      _size.width.toInt(),
      _size.height.toInt(),
    );
  }

  @override
  void dispose() {
    _wallpaper.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    return SizedBox.fromSize(
      size: _size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          AppWallpaperBackdrop(
            image: _wallpaper,
            region: Offset.zero & _size,
            active: widget.active,
          ),
          ColoredBox(color: colors.sidebarOverBackdrop),
          Padding(
            padding: EdgeInsets.all(tokens.spacing.sm),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppSidebarItem(
                  leading: AppIconBadge(
                    icon: AppIcons.listWork,
                    accent: colors.hue(AppHue.orange),
                  ),
                  label: 'Arbeit',
                  trailing: '6',
                  selected: true,
                  onPressed: () {},
                ),
                AppSidebarItem(
                  leading: AppIconBadge(
                    icon: AppIcons.listWork,
                    accent: colors.hue(AppHue.blue),
                  ),
                  label: 'Privat',
                  trailing: '4',
                  onPressed: () {},
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
