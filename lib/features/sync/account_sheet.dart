import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../l10n/app_localizations.dart';
import 'nextcloud_account.dart';

/// Asks for the Nextcloud address and credentials, checks them, and stores
/// them in [controller].
Future<void> showAccountSheet(
  BuildContext context, {
  required AccountController controller,
}) {
  return showAppModal<void>(
    context: context,
    dismissLabel: AppLocalizations.of(context).cancel,
    builder: (_) => _AccountSheet(controller: controller),
  );
}

class _AccountSheet extends StatefulWidget {
  const _AccountSheet({required this.controller});

  final AccountController controller;

  @override
  State<_AccountSheet> createState() => _AccountSheetState();
}

class _AccountSheetState extends State<_AccountSheet> {
  late final NextcloudAccount? _stored = widget.controller.account;
  late final TextEditingController _server = TextEditingController(
    text: _stored?.server.toString() ?? '',
  );
  late final TextEditingController _user = TextEditingController(
    text: _stored?.user ?? '',
  );
  final TextEditingController _password = TextEditingController();

  bool _checking = false;
  String? _error;

  /// Offered after the server could not be reached: the app works offline,
  /// so an account may be set up before the server is reachable.
  bool _canSaveAnyway = false;

  @override
  void initState() {
    super.initState();
    _server.addListener(_onServerChanged);
  }

  @override
  void dispose() {
    _server.dispose();
    _user.dispose();
    _password.dispose();
    super.dispose();
  }

  void _onServerChanged() => setState(() {});

  bool get _keepsPassword => (_stored?.password ?? '').isNotEmpty;

  Future<void> _submit({bool force = false}) async {
    final l10n = AppLocalizations.of(context);
    final server = parseServerAddress(_server.text);
    final user = _user.text.trim();
    final password = _password.text.isEmpty && _keepsPassword
        ? _stored!.password
        : _password.text;
    if (server == null) {
      setState(() => _error = l10n.accountErrorAddress);
      return;
    }
    if (user.isEmpty || password.isEmpty) {
      setState(() => _error = l10n.accountErrorFields);
      return;
    }
    final account = NextcloudAccount(
      server: server,
      user: user,
      password: password,
    );

    if (!force) {
      setState(() {
        _checking = true;
        _error = null;
        _canSaveAnyway = false;
      });
      final result = await widget.controller.check(account);
      if (!mounted) return;
      if (result != ConnectionResult.connected) {
        setState(() {
          _checking = false;
          _canSaveAnyway = result == ConnectionResult.unreachable;
          _error = switch (result) {
            ConnectionResult.unauthorized => l10n.accountErrorUnauthorized,
            ConnectionResult.notNextcloud => l10n.accountErrorNotNextcloud,
            ConnectionResult.untrustedCertificate =>
              l10n.accountErrorCertificate,
            _ => l10n.accountErrorUnreachable,
          };
        });
        return;
      }
    }

    widget.controller.account = account;
    if (!force) AppToastHost.show(context, message: l10n.accountConnected);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final typography = tokens.typography;
    final l10n = AppLocalizations.of(context);
    final unencrypted =
        parseServerAddress(_server.text)?.isScheme('http') ?? false;
    final error = _error;
    final caption = typography.caption.copyWith(color: colors.textSecondary);

    return AppModalPanel(
      width: tokens.metrics.inspectorWidth,
      child: AutofillGroup(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                l10n.accountTitle,
                style: typography.headline.copyWith(color: colors.textPrimary),
              ),
            ),
            SizedBox(height: spacing.xxs),
            Text(l10n.accountPrivacy, style: caption),
            SizedBox(height: spacing.lg),
            AppTextField(
              controller: _server,
              label: l10n.accountServer,
              placeholder: l10n.accountServerPlaceholder,
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.url],
              enabled: !_checking,
              autofocus: _stored == null,
            ),
            if (unencrypted) ...[
              SizedBox(height: spacing.xxs),
              Text(
                l10n.accountInsecure,
                style: typography.caption.copyWith(color: colors.textDanger),
              ),
            ],
            SizedBox(height: spacing.md),
            AppTextField(
              controller: _user,
              label: l10n.accountUser,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.username],
              enabled: !_checking,
            ),
            SizedBox(height: spacing.md),
            AppTextField(
              controller: _password,
              label: l10n.accountPassword,
              placeholder: _keepsPassword ? l10n.accountPasswordKept : null,
              obscureText: true,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              enabled: !_checking,
              onSubmitted: (_) => _submit(),
            ),
            SizedBox(height: spacing.xxs),
            Text(l10n.accountPasswordHint, style: caption),
            SizedBox(height: spacing.md),
            // Announced when it appears, since the focus stays in the form.
            Semantics(
              liveRegion: true,
              child: _checking
                  ? Text(l10n.accountChecking, style: caption)
                  : error != null
                  ? Text(
                      error,
                      style: typography.caption.copyWith(
                        color: colors.textDanger,
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            SizedBox(height: spacing.lg),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: spacing.sm,
              runSpacing: spacing.sm,
              children: [
                AppButton(
                  label: l10n.cancel,
                  onPressed: () => Navigator.of(context).pop(),
                ),
                if (_canSaveAnyway)
                  AppButton(
                    label: l10n.accountSaveAnyway,
                    onPressed: () => _submit(force: true),
                  ),
                AppButton(
                  label: l10n.accountSave,
                  variant: AppButtonVariant.filled,
                  onPressed: _checking ? null : _submit,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
