import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/file_dialogs.dart';
import '../../platform/open_url.dart';
import '../backup/backup.dart' show importMessage;
import '../tasks/data/task_store.dart';
import 'google_client_controller.dart';
import 'google_sign_in.dart';
import 'google_tasks.dart';

/// Imports Google Tasks, through the user's Google account or from a
/// Takeout file; only ever adds to [store].
Future<void> showGoogleImport(
  BuildContext context, {
  required TaskStore store,
  required GoogleClientController client,
  Future<void> Function(Uri url) openBrowser = openUrl,
  GoogleTasksClient Function(String accessToken)? api,
}) {
  return showAppModal<void>(
    context: context,
    dismissLabel: AppLocalizations.of(context).cancel,
    builder: (_) => _GoogleImportSheet(
      store: store,
      client: client,
      openBrowser: openBrowser,
      api: api ?? (token) => GoogleTasksClient(accessToken: token),
    ),
  );
}

enum _Step { choose, waiting, loading, review }

class _GoogleImportSheet extends StatefulWidget {
  const _GoogleImportSheet({
    required this.store,
    required this.client,
    required this.openBrowser,
    required this.api,
  });

  final TaskStore store;
  final GoogleClientController client;
  final Future<void> Function(Uri url) openBrowser;
  final GoogleTasksClient Function(String accessToken) api;

  @override
  State<_GoogleImportSheet> createState() => _GoogleImportSheetState();
}

class _GoogleImportSheetState extends State<_GoogleImportSheet> {
  late final _clientId = TextEditingController(text: widget.client.client.id)
    ..addListener(_onClientEdited);
  late final _clientSecret = TextEditingController(
    text: widget.client.client.secret,
  )..addListener(_onClientEdited);

  _Step _step = _Step.choose;
  String? _error;
  GoogleSignIn? _signIn;
  GoogleImportPlan? _plan;
  int _listCount = 0;
  bool _includeCompleted = true;

  @override
  void dispose() {
    _signIn?.cancel();
    _clientId.dispose();
    _clientSecret.dispose();
    super.dispose();
  }

  GoogleClient get _client => GoogleClient(
    id: _clientId.text.trim(),
    secret: _clientSecret.text.trim(),
  );

  void _onClientEdited() {
    widget.client.client = _client;
    setState(() {});
  }

  Future<void> _signInWithGoogle(AppLocalizations l10n) async {
    final signIn = _signIn = GoogleSignIn(
      client: _client,
      openBrowser: widget.openBrowser,
      donePage: _donePage(l10n),
    );
    setState(() {
      _step = _Step.waiting;
      _error = null;
    });
    try {
      final token = await signIn.accessToken();
      if (!mounted) return;
      setState(() => _step = _Step.loading);
      final api = widget.api(token);
      try {
        _review(await api.fetchAll());
      } finally {
        api.close();
      }
    } on Exception catch (error) {
      _fail(error, l10n);
    } finally {
      _signIn = null;
    }
  }

  Future<void> _fromTakeout(AppLocalizations l10n) async {
    final text = await FileDialogs.openText(jsonFiles);
    if (text == null || !mounted) return;
    try {
      _review(parseTakeout(text));
    } on FormatException {
      setState(() => _error = l10n.googleNotTakeout);
    }
  }

  void _review(List<GoogleTaskList> lists) {
    if (!mounted) return;
    setState(() {
      _listCount = lists.length;
      _plan = planGoogleImport(widget.store, lists, now: widget.store.now());
      _step = _Step.review;
      _error = null;
    });
  }

  void _fail(Exception error, AppLocalizations l10n) {
    if (!mounted) return;
    final message = switch (error) {
      GoogleSignInException(code: 'cancelled') => null,
      GoogleSignInException(code: 'access_denied') => l10n.googleDenied,
      GoogleSignInException(code: 'timeout') => l10n.googleTimeout,
      GoogleSignInException(:final code, :final detail) => l10n.googleRefused(
        detail ?? code,
      ),
      GoogleApiException(:final message) => l10n.googleRefused(message),
      SocketException() || HandshakeException() => l10n.googleOffline,
      _ => l10n.googleRefused('$error'),
    };
    setState(() {
      _step = _Step.choose;
      _error = message;
    });
  }

  void _import(AppLocalizations l10n) {
    final result = _plan!.apply(
      widget.store,
      includeCompleted: _includeCompleted,
    );
    final added = (lists: result.lists, tasks: result.tasks);
    final message = switch (result.removed) {
      0 => importMessage(l10n, added),
      final removed when added.lists == 0 && added.tasks == 0 =>
        l10n.googleRemoved(removed),
      final removed =>
        '${importMessage(l10n, added)} · ${l10n.googleRemoved(removed)}',
    };
    Navigator.of(context).pop();
    AppToastHost.show(context, message: message);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final typography = tokens.typography;
    final l10n = AppLocalizations.of(context);
    final caption = typography.caption.copyWith(color: colors.textSecondary);
    final error = _error;
    final plan = _plan;

    final body = switch (_step) {
      _Step.choose => <Widget>[
        AppSectionHeader(label: l10n.googleSignInSection),
        AppTextField(
          controller: _clientId,
          label: l10n.googleClientId,
          placeholder: '…apps.googleusercontent.com',
          keyboardType: TextInputType.url,
        ),
        SizedBox(height: spacing.sm),
        AppTextField(
          controller: _clientSecret,
          label: l10n.googleClientSecret,
          obscureText: true,
        ),
        SizedBox(height: spacing.xxs),
        Text(l10n.googleClientHint, style: caption),
        SizedBox(height: spacing.sm),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppButton(
            label: l10n.googleSignIn,
            variant: AppButtonVariant.filled,
            onPressed: _client.isComplete
                ? () => _signInWithGoogle(l10n)
                : null,
          ),
        ),
        AppSectionHeader(label: l10n.googleTakeoutSection),
        Text(l10n.googleTakeoutHint, style: caption),
        SizedBox(height: spacing.sm),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppButton(
            label: l10n.googleTakeoutPick,
            onPressed: () => _fromTakeout(l10n),
          ),
        ),
      ],
      _Step.waiting || _Step.loading => <Widget>[
        SizedBox(height: spacing.lg),
        Text(
          _step == _Step.waiting ? l10n.googleWaiting : l10n.googleLoading,
          style: typography.body.copyWith(color: colors.textPrimary),
        ),
      ],
      _Step.review => <Widget>[
        SizedBox(height: spacing.lg),
        Text(
          l10n.googleFound(_listCount, plan!.tasks.length, plan.completedCount),
          style: typography.body.copyWith(color: colors.textPrimary),
        ),
        if (plan.newLists.isNotEmpty) ...[
          SizedBox(height: spacing.xs),
          Text(
            l10n.googleNewLists(plan.newLists.map((l) => l.name).join(', ')),
            style: caption,
          ),
        ],
        if (plan.newLists.length < _listCount) ...[
          SizedBox(height: spacing.xs),
          Text(l10n.googleExistingLists, style: caption),
        ],
        if (plan.hiddenCount > 0) ...[
          SizedBox(height: spacing.xs),
          Text(
            [
              l10n.googleHiddenSkipped(plan.hiddenCount),
              if (plan.staleIds.isNotEmpty)
                l10n.googleStaleRemoved(plan.staleIds.length),
            ].join(' '),
            style: caption,
          ),
        ],
        SizedBox(height: spacing.md),
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.googleIncludeCompleted,
                style: typography.body.copyWith(color: colors.textPrimary),
              ),
            ),
            AppSwitch(
              value: _includeCompleted,
              semanticLabel: l10n.googleIncludeCompleted,
              onChanged: (value) => setState(() => _includeCompleted = value),
            ),
          ],
        ),
      ],
    };

    return AppModalPanel(
      width: tokens.metrics.inspectorWidth,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              l10n.googleImportTitle,
              style: typography.headline.copyWith(color: colors.textPrimary),
            ),
          ),
          SizedBox(height: spacing.xxs),
          Text(l10n.googleImportIntro, style: caption),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: body,
              ),
            ),
          ),
          SizedBox(height: spacing.md),
          Semantics(
            liveRegion: true,
            child: error == null
                ? const SizedBox.shrink()
                : Text(
                    error,
                    style: typography.caption.copyWith(
                      color: colors.textDanger,
                    ),
                  ),
          ),
          SizedBox(height: spacing.lg),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: spacing.sm,
            runSpacing: spacing.sm,
            children: [
              AppButton(
                label: l10n.cancel,
                onPressed: () {
                  if (_step == _Step.waiting) {
                    _signIn?.cancel();
                  } else {
                    Navigator.of(context).pop();
                  }
                },
              ),
              if (_step == _Step.review)
                AppButton(
                  label: l10n.googleImportNow,
                  variant: AppButtonVariant.filled,
                  onPressed: () => _import(l10n),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

String _donePage(AppLocalizations l10n) {
  const escape = HtmlEscape();
  return '<!doctype html><html><head><meta charset="utf-8">'
      '<title>Tasks</title></head>'
      '<body style="font-family: system-ui, sans-serif; margin: 15vh auto; '
      'max-width: 32em; text-align: center;">'
      '<h1>${escape.convert(l10n.googleDoneTitle)}</h1>'
      '<p>${escape.convert(l10n.googleDoneText)}</p></body></html>';
}
