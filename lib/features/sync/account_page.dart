import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../l10n/app_localizations.dart';
import '../shell/shell_page.dart';
import 'nextcloud_account.dart';
import 'nextcloud_login.dart';

/// Opens a page that signs in to a Nextcloud, in the browser or with an app
/// password, and stores the account in [controller]; or signs it out.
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

/// The two ways to sign in; an outcome shows below the one that was used.
enum _Way { browser, password }

class _AccountPageState extends State<_AccountPage> {
  late final NextcloudAccount? _stored = widget.controller.account;
  late final TextEditingController _server = TextEditingController(
    text: _stored?.server.toString() ?? '',
  );
  late final TextEditingController _user = TextEditingController(
    text: _stored?.user ?? '',
  );
  final TextEditingController _password = TextEditingController();

  /// The sign-in the browser is open for.
  NextcloudLogin? _login;

  /// What the browser granted, until it is saved: it is handed out only
  /// once, so a failed check must not lose it.
  NextcloudAccount? _granted;

  bool _checking = false;
  _Way _way = _Way.browser;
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
    _login?.cancel();
    _dropGranted();
    _server.dispose();
    _user.dispose();
    _password.dispose();
    super.dispose();
  }

  void _onServerChanged() => setState(() {});

  bool get _keepsPassword => (_stored?.password ?? '').isNotEmpty;

  Future<void> _signInWithBrowser() async {
    final l10n = AppLocalizations.of(context);
    final server = parseServerAddress(_server.text);
    if (server == null) {
      _fail(_Way.browser, l10n.accountErrorAddress);
      return;
    }
    final login = widget.controller.login(server);
    setState(() {
      _way = _Way.browser;
      _login = login;
      _dropGranted();
      _error = null;
      _canSaveAnyway = false;
    });
    final NextcloudAccount account;
    try {
      account = await login.signIn();
    } on LoginException catch (error) {
      if (!mounted) return;
      setState(() => _login = null);
      _fail(_Way.browser, switch (error.failure) {
        LoginFailure.cancelled => null,
        LoginFailure.timedOut => l10n.accountErrorTimeout,
        LoginFailure.notNextcloud => l10n.accountErrorNotNextcloud,
        LoginFailure.untrustedCertificate => l10n.accountErrorCertificate,
        LoginFailure.unreachable => l10n.accountErrorNoConnection,
        LoginFailure.noBrowser => l10n.accountErrorBrowser,
      });
      return;
    }
    if (!mounted) return;
    setState(() => _login = null);
    // Behind some proxies a Nextcloud names an address that only works
    // inside its own network; the one typed in has just worked.
    final addresses = {account.server, server};
    for (final address in addresses) {
      final granted = NextcloudAccount(
        server: address,
        user: account.user,
        password: account.password,
        fromBrowser: true,
      );
      _granted = granted;
      if (await _checkAndSave(granted, _Way.browser)) return;
      if (!mounted) return;
    }
  }

  /// Withdraws a password the browser granted that never got saved.
  void _dropGranted() {
    final granted = _granted;
    _granted = null;
    if (granted != null &&
        widget.controller.account?.password != granted.password) {
      unawaited(widget.controller.revoke(granted));
    }
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    final account = _typed();
    if (account == null) {
      _fail(
        _Way.password,
        parseServerAddress(_server.text) == null
            ? l10n.accountErrorAddress
            : l10n.accountErrorFields,
      );
      return;
    }
    await _checkAndSave(account, _Way.password);
  }

  /// The account in the fields, or null while something is missing.
  NextcloudAccount? _typed() {
    final server = parseServerAddress(_server.text);
    final user = _user.text.trim();
    final keeps = _password.text.isEmpty && _keepsPassword;
    final password = keeps ? _stored!.password : _password.text;
    if (server == null || user.isEmpty || password.isEmpty) return null;
    final sameUser = keeps && user == _stored!.user && server == _stored.server;
    return NextcloudAccount(
      server: server,
      user: user,
      password: password,
      userId: sameUser ? _stored.userId : null,
      fromBrowser: keeps && _stored!.fromBrowser,
    );
  }

  /// Saves [account] if it works, and closes the page; says why otherwise.
  Future<bool> _checkAndSave(NextcloudAccount account, _Way way) async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _way = way;
      _checking = true;
      _error = null;
      _canSaveAnyway = false;
    });
    final (:result, :userId) = await widget.controller.check(account);
    if (!mounted) return false;
    if (result == ConnectionResult.connected) {
      widget.controller.account = account.withUserId(userId);
      AppToastHost.show(context, message: l10n.accountConnected);
      Navigator.of(context).pop();
      return true;
    }
    setState(() {
      _checking = false;
      _canSaveAnyway = result == ConnectionResult.unreachable;
    });
    _fail(way, switch (result) {
      ConnectionResult.unauthorized => l10n.accountErrorUnauthorized,
      ConnectionResult.notNextcloud => l10n.accountErrorNotNextcloud,
      ConnectionResult.untrustedCertificate => l10n.accountErrorCertificate,
      _ => l10n.accountErrorUnreachable,
    });
    return false;
  }

  void _fail(_Way way, String? message) => setState(() {
    _way = way;
    _error = message;
  });

  void _saveAnyway() {
    final account = _way == _Way.browser ? _granted : _typed();
    if (account == null) return;
    widget.controller.account = account;
    Navigator.of(context).pop();
  }

  void _signOut() {
    widget.controller.account = null;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final login = _login;
    return ShellPage(
      title: l10n.syncSection,
      backLabel: l10n.settings,
      intro: l10n.accountPrivacy,
      children: login != null
          ? [
              AppFormSection(
                children: [
                  AppFormRow(title: l10n.accountWaiting),
                  AppFormRow(
                    title: l10n.cancel,
                    accent: true,
                    onPressed: login.cancel,
                  ),
                ],
              ),
            ]
          : _form(l10n),
    );
  }

  List<Widget> _form(AppLocalizations l10n) {
    final unencrypted =
        parseServerAddress(_server.text)?.isScheme('http') ?? false;

    // The outcome, announced since the focus stays put, else [hint].
    ({String text, bool alert}) footer(_Way way, String hint) {
      if (way == _way && _checking) {
        return (text: l10n.accountChecking, alert: false);
      }
      final error = way == _way ? _error : null;
      return (text: error ?? hint, alert: error != null);
    }

    final browser = footer(_Way.browser, l10n.accountBrowserHint);
    final warns = unencrypted && !_checking && !browser.alert;
    final password = footer(_Way.password, l10n.accountPasswordHint);
    Widget saveAnyway() => AppFormRow(
      title: l10n.accountSaveAnyway,
      accent: true,
      onPressed: _saveAnyway,
    );

    return [
      AppFormSection(
        header: l10n.accountSignInSection,
        footer: warns ? l10n.accountInsecure : browser.text,
        footerAlert: warns || browser.alert,
        children: [
          AppFormFieldRow(
            controller: _server,
            label: l10n.accountServer,
            placeholder: l10n.accountServerPlaceholder,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.go,
            autofillHints: const [AutofillHints.url],
            enabled: !_checking,
            autofocus: _stored == null,
            onSubmitted: (_) => _signInWithBrowser(),
          ),
          AppFormRow(
            title: l10n.accountSignInBrowser,
            accent: true,
            enabled: !_checking,
            onPressed: _signInWithBrowser,
          ),
          if (_canSaveAnyway && _way == _Way.browser) saveAnyway(),
        ],
      ),
      AutofillGroup(
        child: AppFormSection(
          header: l10n.accountPasswordSection,
          footer: password.text,
          footerAlert: password.alert,
          children: [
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
            AppFormRow(
              title: l10n.accountSave,
              accent: true,
              enabled: !_checking,
              onPressed: _submit,
            ),
            if (_canSaveAnyway && _way == _Way.password) saveAnyway(),
          ],
        ),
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
    ];
  }
}
