import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../../design/design.dart';
import '../../l10n/app_localizations.dart';

/// Shown when the app could not start, with what went wrong.
///
/// Without it, a failure before the first frame left a window that stayed
/// blank (Windows) or never showed (Linux shows it on the first frame),
/// while the process kept the data lock: every later start waited for it
/// and the background syncs skipped themselves.
class StartFailureApp extends StatelessWidget {
  const StartFailureApp({super.key, required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    return CupertinoApp(
      debugShowCheckedModeBanner: false,
      title: 'Tasks',
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => AppThemeHost(
        controller: ThemeController(),
        child: child ?? const SizedBox.shrink(),
      ),
      home: _StartFailurePage(error: error),
    );
  }
}

class _StartFailurePage extends StatelessWidget {
  const _StartFailurePage({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.tokens;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    return ColoredBox(
      color: colors.groupedBackground,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(spacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppEmptyState(
                  icon: AppIcons.warning,
                  title: l10n.startFailedTitle,
                  message: l10n.startFailedMessage,
                ),
                Text(
                  '$error',
                  textAlign: TextAlign.center,
                  style: tokens.typography.caption.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
                SizedBox(height: spacing.lg),
                AppButton(
                  label: l10n.startFailedQuit,
                  variant: AppButtonVariant.filled,
                  // Ends the process, which frees the data lock for the
                  // next start.
                  onPressed: () =>
                      Platform.isAndroid ? SystemNavigator.pop() : exit(1),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
