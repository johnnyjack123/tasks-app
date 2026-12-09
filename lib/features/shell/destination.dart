import 'package:flutter/foundation.dart';

import '../tasks/domain/models.dart';

/// What the content pane shows.
@immutable
sealed class Destination {
  const Destination();
}

final class SmartDestination extends Destination {
  const SmartDestination(this.kind);

  final SmartList kind;

  @override
  bool operator ==(Object other) =>
      other is SmartDestination && other.kind == kind;

  @override
  int get hashCode => kind.hashCode;
}

final class ListDestination extends Destination {
  const ListDestination(this.listId);

  final String listId;

  @override
  bool operator ==(Object other) =>
      other is ListDestination && other.listId == listId;

  @override
  int get hashCode => listId.hashCode;
}
