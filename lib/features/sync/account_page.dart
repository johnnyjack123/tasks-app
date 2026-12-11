import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../l10n/app_localizations.dart';
import '../shell/shell_page.dart';
import 'nextcloud_account.dart';

/// Opens a page that asks for the Nextcloud address and credentials, checks
/// them, and stores them in [controller]; or signs the stored account out.
Future<void> showAccountPage(
  BuildContext context, {
  required AccountController controller,
}) {
  return pushAppPage<void>(
    context,
    (_) => _AccountPage(controller: controller),
  );
}

class _AccountPage extends StatefulWidget {
  const _AccountPage({required this.controller});

  final AccountController controller;

  @override
  State<_AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<_AccountPage> {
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

  void _signOut() {
    widget.controller.account = null;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final unencrypted =
        parseServerAddress(_server.text)?.isScheme('http') ?? false;
    final error = _error;

    return ShellPage(
      title: l10n.syncSection,
      backLabel: l10n.settings,
      intro: l10n.accountPrivacy,
      children: [
        AutofillGroup(
          child: AppFormSection(
            header: l10n.accountSignInSection,
            footer: unencrypted ? l10n.accountInsecure : null,
            footerAlert: unencrypted,
            children: [
              AppFormFieldRow(
                controller: _server,
                label: l10n.accountServer,
                placeholder: l10n.accountServerPlaceholder,
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.url],
                enabled: !_checking,
                autofocus: _stored == null,
              ),
              AppFormFieldRow(
                controller: _user,
                label: l10n.accountUser,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.username],
                enabled: !_checking,
              ),
              AppFormFieldRow(
                controller: _password,
                label: l10n.accountPassword,
                placeholder: _keepsPassword ? l10n.accountPasswordKept : null,
                obscureText: true,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.password],
                enabled: !_checking,
                onSubmitted: (_) => _submit(),
              ),
            ],
          ),
        ),
        AppFormSection(
          // The check's outcome, announced since the focus stays put.
          footer: _checking
              ? l10n.accountChecking
              : error ?? l10n.accountPasswordHint,
          footerAlert: !_checking && error != null,
          children: [
            AppFormRow(
              title: l10n.accountSave,
              accent: true,
              enabled: !_checking,
              onPressed: _submit,
            ),
            if (_canSaveAnyway)
              AppFormRow(
                title: l10n.accountSaveAnyway,
                accent: true,
                onPressed: () => _submit(force: true),
              ),
          ],
        ),
        if (_stored != null)
          AppFormSection(
            children: [
              AppFormRow(
                title: l10n.accountSignOut,
                destructive: true,
                onPressed: _signOut,
              ),
            ],
          ),
      ],
    );
  }
}
