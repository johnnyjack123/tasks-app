import 'package:flutter/foundation.dart';

import 'google_sign_in.dart';

/// The user's Google OAuth client, remembered between imports.
class GoogleClientController extends ChangeNotifier {
  GoogleClientController([
    this._client = const GoogleClient(id: '', secret: ''),
  ]);

  GoogleClient _client;
  GoogleClient get client => _client;
  set client(GoogleClient value) {
    if (value.id == _client.id && value.secret == _client.secret) return;
    _client = value;
    notifyListeners();
  }
}
