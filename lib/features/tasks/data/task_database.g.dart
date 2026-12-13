// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'task_database.dart';

// ignore_for_file: type=lint
class $ListRecordsTable extends ListRecords
    with TableInfo<$ListRecordsTable, ListRecord> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ListRecordsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _colorMeta = const VerificationMeta('color');
  @override
  late final GeneratedColumn<String> color = GeneratedColumn<String>(
    'color',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _iconMeta = const VerificationMeta('icon');
  @override
  late final GeneratedColumn<String> icon = GeneratedColumn<String>(
    'icon',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _remoteHrefMeta = const VerificationMeta(
    'remoteHref',
  );
  @override
  late final GeneratedColumn<String> remoteHref = GeneratedColumn<String>(
    'remote_href',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _syncTokenMeta = const VerificationMeta(
    'syncToken',
  );
  @override
  late final GeneratedColumn<String> syncToken = GeneratedColumn<String>(
    'sync_token',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _dirtyFieldsMeta = const VerificationMeta(
    'dirtyFields',
  );
  @override
  late final GeneratedColumn<int> dirtyFields = GeneratedColumn<int>(
    'dirty_fields',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta(
    'deleted',
  );
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    color,
    icon,
    sortOrder,
    remoteHref,
    syncToken,
    dirtyFields,
    deleted,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'lists';
  @override
  VerificationContext validateIntegrity(
    Insertable<ListRecord> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('color')) {
      context.handle(
        _colorMeta,
        color.isAcceptableOrUnknown(data['color']!, _colorMeta),
      );
    } else if (isInserting) {
      context.missing(_colorMeta);
    }
    if (data.containsKey('icon')) {
      context.handle(
        _iconMeta,
        icon.isAcceptableOrUnknown(data['icon']!, _iconMeta),
      );
    } else if (isInserting) {
      context.missing(_iconMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    if (data.containsKey('remote_href')) {
      context.handle(
        _remoteHrefMeta,
        remoteHref.isAcceptableOrUnknown(data['remote_href']!, _remoteHrefMeta),
      );
    }
    if (data.containsKey('sync_token')) {
      context.handle(
        _syncTokenMeta,
        syncToken.isAcceptableOrUnknown(data['sync_token']!, _syncTokenMeta),
      );
    }
    if (data.containsKey('dirty_fields')) {
      context.handle(
        _dirtyFieldsMeta,
        dirtyFields.isAcceptableOrUnknown(
          data['dirty_fields']!,
          _dirtyFieldsMeta,
        ),
      );
    }
    if (data.containsKey('deleted')) {
      context.handle(
        _deletedMeta,
        deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ListRecord map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ListRecord(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      color: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}color'],
      )!,
      icon: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}icon'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      remoteHref: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}remote_href'],
      ),
      syncToken: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_token'],
      ),
      dirtyFields: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}dirty_fields'],
      )!,
      deleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}deleted'],
      )!,
    );
  }

  @override
  $ListRecordsTable createAlias(String alias) {
    return $ListRecordsTable(attachedDatabase, alias);
  }
}

class ListRecord extends DataClass implements Insertable<ListRecord> {
  final String id;
  final String name;

  /// [ListColor] name.
  final String color;

  /// [ListIcon] name.
  final String icon;
  final int sortOrder;

  /// Collection URL on the server; null for lists that were never synced.
  final String? remoteHref;

  /// RFC 6578 sync token of the last successful pull.
  final String? syncToken;

  /// Bitmask of [SyncField]s edited since the last sync.
  final int dirtyFields;

  /// Tombstone: deleted locally, delete on the server at the next sync.
  final bool deleted;
  const ListRecord({
    required this.id,
    required this.name,
    required this.color,
    required this.icon,
    required this.sortOrder,
    this.remoteHref,
    this.syncToken,
    required this.dirtyFields,
    required this.deleted,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['color'] = Variable<String>(color);
    map['icon'] = Variable<String>(icon);
    map['sort_order'] = Variable<int>(sortOrder);
    if (!nullToAbsent || remoteHref != null) {
      map['remote_href'] = Variable<String>(remoteHref);
    }
    if (!nullToAbsent || syncToken != null) {
      map['sync_token'] = Variable<String>(syncToken);
    }
    map['dirty_fields'] = Variable<int>(dirtyFields);
    map['deleted'] = Variable<bool>(deleted);
    return map;
  }

  ListRecordsCompanion toCompanion(bool nullToAbsent) {
    return ListRecordsCompanion(
      id: Value(id),
      name: Value(name),
      color: Value(color),
      icon: Value(icon),
      sortOrder: Value(sortOrder),
      remoteHref: remoteHref == null && nullToAbsent
          ? const Value.absent()
          : Value(remoteHref),
      syncToken: syncToken == null && nullToAbsent
          ? const Value.absent()
          : Value(syncToken),
      dirtyFields: Value(dirtyFields),
      deleted: Value(deleted),
    );
  }

  factory ListRecord.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ListRecord(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      color: serializer.fromJson<String>(json['color']),
      icon: serializer.fromJson<String>(json['icon']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      remoteHref: serializer.fromJson<String?>(json['remoteHref']),
      syncToken: serializer.fromJson<String?>(json['syncToken']),
      dirtyFields: serializer.fromJson<int>(json['dirtyFields']),
      deleted: serializer.fromJson<bool>(json['deleted']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'color': serializer.toJson<String>(color),
      'icon': serializer.toJson<String>(icon),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'remoteHref': serializer.toJson<String?>(remoteHref),
      'syncToken': serializer.toJson<String?>(syncToken),
      'dirtyFields': serializer.toJson<int>(dirtyFields),
      'deleted': serializer.toJson<bool>(deleted),
    };
  }

  ListRecord copyWith({
    String? id,
    String? name,
    String? color,
    String? icon,
    int? sortOrder,
    Value<String?> remoteHref = const Value.absent(),
    Value<String?> syncToken = const Value.absent(),
    int? dirtyFields,
    bool? deleted,
  }) => ListRecord(
    id: id ?? this.id,
    name: name ?? this.name,
    color: color ?? this.color,
    icon: icon ?? this.icon,
    sortOrder: sortOrder ?? this.sortOrder,
    remoteHref: remoteHref.present ? remoteHref.value : this.remoteHref,
    syncToken: syncToken.present ? syncToken.value : this.syncToken,
    dirtyFields: dirtyFields ?? this.dirtyFields,
    deleted: deleted ?? this.deleted,
  );
  ListRecord copyWithCompanion(ListRecordsCompanion data) {
    return ListRecord(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      color: data.color.present ? data.color.value : this.color,
      icon: data.icon.present ? data.icon.value : this.icon,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      remoteHref: data.remoteHref.present
          ? data.remoteHref.value
          : this.remoteHref,
      syncToken: data.syncToken.present ? data.syncToken.value : this.syncToken,
      dirtyFields: data.dirtyFields.present
          ? data.dirtyFields.value
          : this.dirtyFields,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ListRecord(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('color: $color, ')
          ..write('icon: $icon, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('remoteHref: $remoteHref, ')
          ..write('syncToken: $syncToken, ')
          ..write('dirtyFields: $dirtyFields, ')
          ..write('deleted: $deleted')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    color,
    icon,
    sortOrder,
    remoteHref,
    syncToken,
    dirtyFields,
    deleted,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ListRecord &&
          other.id == this.id &&
          other.name == this.name &&
          other.color == this.color &&
          other.icon == this.icon &&
          other.sortOrder == this.sortOrder &&
          other.remoteHref == this.remoteHref &&
          other.syncToken == this.syncToken &&
          other.dirtyFields == this.dirtyFields &&
          other.deleted == this.deleted);
}

class ListRecordsCompanion extends UpdateCompanion<ListRecord> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> color;
  final Value<String> icon;
  final Value<int> sortOrder;
  final Value<String?> remoteHref;
  final Value<String?> syncToken;
  final Value<int> dirtyFields;
  final Value<bool> deleted;
  final Value<int> rowid;
  const ListRecordsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.color = const Value.absent(),
    this.icon = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.remoteHref = const Value.absent(),
    this.syncToken = const Value.absent(),
    this.dirtyFields = const Value.absent(),
    this.deleted = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ListRecordsCompanion.insert({
    required String id,
    required String name,
    required String color,
    required String icon,
    required int sortOrder,
    this.remoteHref = const Value.absent(),
    this.syncToken = const Value.absent(),
    this.dirtyFields = const Value.absent(),
    this.deleted = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       color = Value(color),
       icon = Value(icon),
       sortOrder = Value(sortOrder);
  static Insertable<ListRecord> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? color,
    Expression<String>? icon,
    Expression<int>? sortOrder,
    Expression<String>? remoteHref,
    Expression<String>? syncToken,
    Expression<int>? dirtyFields,
    Expression<bool>? deleted,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (color != null) 'color': color,
      if (icon != null) 'icon': icon,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (remoteHref != null) 'remote_href': remoteHref,
      if (syncToken != null) 'sync_token': syncToken,
      if (dirtyFields != null) 'dirty_fields': dirtyFields,
      if (deleted != null) 'deleted': deleted,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ListRecordsCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String>? color,
    Value<String>? icon,
    Value<int>? sortOrder,
    Value<String?>? remoteHref,
    Value<String?>? syncToken,
    Value<int>? dirtyFields,
    Value<bool>? deleted,
    Value<int>? rowid,
  }) {
    return ListRecordsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      color: color ?? this.color,
      icon: icon ?? this.icon,
      sortOrder: sortOrder ?? this.sortOrder,
      remoteHref: remoteHref ?? this.remoteHref,
      syncToken: syncToken ?? this.syncToken,
      dirtyFields: dirtyFields ?? this.dirtyFields,
      deleted: deleted ?? this.deleted,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (color.present) {
      map['color'] = Variable<String>(color.value);
    }
    if (icon.present) {
      map['icon'] = Variable<String>(icon.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (remoteHref.present) {
      map['remote_href'] = Variable<String>(remoteHref.value);
    }
    if (syncToken.present) {
      map['sync_token'] = Variable<String>(syncToken.value);
    }
    if (dirtyFields.present) {
      map['dirty_fields'] = Variable<int>(dirtyFields.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ListRecordsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('color: $color, ')
          ..write('icon: $icon, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('remoteHref: $remoteHref, ')
          ..write('syncToken: $syncToken, ')
          ..write('dirtyFields: $dirtyFields, ')
          ..write('deleted: $deleted, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $TaskRecordsTable extends TaskRecords
    with TableInfo<$TaskRecordsTable, TaskRecord> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TaskRecordsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _listIdMeta = const VerificationMeta('listId');
  @override
  late final GeneratedColumn<String> listId = GeneratedColumn<String>(
    'list_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _parentIdMeta = const VerificationMeta(
    'parentId',
  );
  @override
  late final GeneratedColumn<String> parentId = GeneratedColumn<String>(
    'parent_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _notesMeta = const VerificationMeta('notes');
  @override
  late final GeneratedColumn<String> notes = GeneratedColumn<String>(
    'notes',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _dueDateMeta = const VerificationMeta(
    'dueDate',
  );
  @override
  late final GeneratedColumn<String> dueDate = GeneratedColumn<String>(
    'due_date',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _dueTimeMeta = const VerificationMeta(
    'dueTime',
  );
  @override
  late final GeneratedColumn<int> dueTime = GeneratedColumn<int>(
    'due_time',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _priorityMeta = const VerificationMeta(
    'priority',
  );
  @override
  late final GeneratedColumn<int> priority = GeneratedColumn<int>(
    'priority',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _completedAtMeta = const VerificationMeta(
    'completedAt',
  );
  @override
  late final GeneratedColumn<int> completedAt = GeneratedColumn<int>(
    'completed_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _modifiedAtMeta = const VerificationMeta(
    'modifiedAt',
  );
  @override
  late final GeneratedColumn<int> modifiedAt = GeneratedColumn<int>(
    'modified_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hrefMeta = const VerificationMeta('href');
  @override
  late final GeneratedColumn<String> href = GeneratedColumn<String>(
    'href',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _etagMeta = const VerificationMeta('etag');
  @override
  late final GeneratedColumn<String> etag = GeneratedColumn<String>(
    'etag',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _baseIcsMeta = const VerificationMeta(
    'baseIcs',
  );
  @override
  late final GeneratedColumn<String> baseIcs = GeneratedColumn<String>(
    'base_ics',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _dirtyFieldsMeta = const VerificationMeta(
    'dirtyFields',
  );
  @override
  late final GeneratedColumn<int> dirtyFields = GeneratedColumn<int>(
    'dirty_fields',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta(
    'deleted',
  );
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _attachmentsMeta = const VerificationMeta(
    'attachments',
  );
  @override
  late final GeneratedColumn<String> attachments = GeneratedColumn<String>(
    'attachments',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _locationMeta = const VerificationMeta(
    'location',
  );
  @override
  late final GeneratedColumn<String> location = GeneratedColumn<String>(
    'location',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _recurrenceMeta = const VerificationMeta(
    'recurrence',
  );
  @override
  late final GeneratedColumn<String> recurrence = GeneratedColumn<String>(
    'recurrence',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _hiddenUntilDueMeta = const VerificationMeta(
    'hiddenUntilDue',
  );
  @override
  late final GeneratedColumn<bool> hiddenUntilDue = GeneratedColumn<bool>(
    'hidden_until_due',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("hidden_until_due" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    listId,
    parentId,
    title,
    notes,
    dueDate,
    dueTime,
    priority,
    completedAt,
    sortOrder,
    createdAt,
    modifiedAt,
    href,
    etag,
    baseIcs,
    dirtyFields,
    deleted,
    attachments,
    location,
    recurrence,
    hiddenUntilDue,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'tasks';
  @override
  VerificationContext validateIntegrity(
    Insertable<TaskRecord> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('list_id')) {
      context.handle(
        _listIdMeta,
        listId.isAcceptableOrUnknown(data['list_id']!, _listIdMeta),
      );
    } else if (isInserting) {
      context.missing(_listIdMeta);
    }
    if (data.containsKey('parent_id')) {
      context.handle(
        _parentIdMeta,
        parentId.isAcceptableOrUnknown(data['parent_id']!, _parentIdMeta),
      );
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('notes')) {
      context.handle(
        _notesMeta,
        notes.isAcceptableOrUnknown(data['notes']!, _notesMeta),
      );
    }
    if (data.containsKey('due_date')) {
      context.handle(
        _dueDateMeta,
        dueDate.isAcceptableOrUnknown(data['due_date']!, _dueDateMeta),
      );
    }
    if (data.containsKey('due_time')) {
      context.handle(
        _dueTimeMeta,
        dueTime.isAcceptableOrUnknown(data['due_time']!, _dueTimeMeta),
      );
    }
    if (data.containsKey('priority')) {
      context.handle(
        _priorityMeta,
        priority.isAcceptableOrUnknown(data['priority']!, _priorityMeta),
      );
    }
    if (data.containsKey('completed_at')) {
      context.handle(
        _completedAtMeta,
        completedAt.isAcceptableOrUnknown(
          data['completed_at']!,
          _completedAtMeta,
        ),
      );
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('modified_at')) {
      context.handle(
        _modifiedAtMeta,
        modifiedAt.isAcceptableOrUnknown(data['modified_at']!, _modifiedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_modifiedAtMeta);
    }
    if (data.containsKey('href')) {
      context.handle(
        _hrefMeta,
        href.isAcceptableOrUnknown(data['href']!, _hrefMeta),
      );
    }
    if (data.containsKey('etag')) {
      context.handle(
        _etagMeta,
        etag.isAcceptableOrUnknown(data['etag']!, _etagMeta),
      );
    }
    if (data.containsKey('base_ics')) {
      context.handle(
        _baseIcsMeta,
        baseIcs.isAcceptableOrUnknown(data['base_ics']!, _baseIcsMeta),
      );
    }
    if (data.containsKey('dirty_fields')) {
      context.handle(
        _dirtyFieldsMeta,
        dirtyFields.isAcceptableOrUnknown(
          data['dirty_fields']!,
          _dirtyFieldsMeta,
        ),
      );
    }
    if (data.containsKey('deleted')) {
      context.handle(
        _deletedMeta,
        deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta),
      );
    }
    if (data.containsKey('attachments')) {
      context.handle(
        _attachmentsMeta,
        attachments.isAcceptableOrUnknown(
          data['attachments']!,
          _attachmentsMeta,
        ),
      );
    }
    if (data.containsKey('location')) {
      context.handle(
        _locationMeta,
        location.isAcceptableOrUnknown(data['location']!, _locationMeta),
      );
    }
    if (data.containsKey('recurrence')) {
      context.handle(
        _recurrenceMeta,
        recurrence.isAcceptableOrUnknown(data['recurrence']!, _recurrenceMeta),
      );
    }
    if (data.containsKey('hidden_until_due')) {
      context.handle(
        _hiddenUntilDueMeta,
        hiddenUntilDue.isAcceptableOrUnknown(
          data['hidden_until_due']!,
          _hiddenUntilDueMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  TaskRecord map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TaskRecord(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      listId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}list_id'],
      )!,
      parentId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}parent_id'],
      ),
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      notes: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}notes'],
      )!,
      dueDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}due_date'],
      ),
      dueTime: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}due_time'],
      ),
      priority: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}priority'],
      )!,
      completedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}completed_at'],
      ),
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      modifiedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}modified_at'],
      )!,
      href: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}href'],
      ),
      etag: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}etag'],
      ),
      baseIcs: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}base_ics'],
      ),
      dirtyFields: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}dirty_fields'],
      )!,
      deleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}deleted'],
      )!,
      attachments: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}attachments'],
      ),
      location: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}location'],
      ),
      recurrence: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}recurrence'],
      ),
      hiddenUntilDue: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}hidden_until_due'],
      )!,
    );
  }

  @override
  $TaskRecordsTable createAlias(String alias) {
    return $TaskRecordsTable(attachedDatabase, alias);
  }
}

class TaskRecord extends DataClass implements Insertable<TaskRecord> {
  /// iCalendar UID.
  final String id;
  final String listId;
  final String? parentId;
  final String title;
  final String notes;

  /// Date only, `YYYY-MM-DD`; maps to `DUE;VALUE=DATE`.
  final String? dueDate;

  /// Minutes after local midnight on [dueDate], for tasks due at a set
  /// time; then `DUE` is a date-time.
  final int? dueTime;

  /// iCalendar PRIORITY, 0 (undefined) to 9.
  final int priority;

  /// Milliseconds since the epoch, UTC.
  final int? completedAt;
  final int sortOrder;

  /// Milliseconds since the epoch, UTC; for CREATED and LAST-MODIFIED.
  final int createdAt;
  final int modifiedAt;

  /// Resource URL on the server; null until the task was first uploaded.
  final String? href;
  final String? etag;

  /// The iCalendar text last agreed with the server: the common ancestor
  /// for three-way merges, and the source of properties this app does not
  /// edit (alarms, categories, …) so they survive a round trip.
  final String? baseIcs;

  /// Bitmask of [SyncField]s edited since the last sync.
  final int dirtyFields;

  /// Tombstone: deleted locally, delete on the server at the next sync.
  final bool deleted;

  /// JSON list of `Attachment`s; null for none.
  final String? attachments;

  /// JSON `TaskLocation` of a location reminder.
  final String? location;

  /// RRULE value of a repeating task.
  final String? recurrence;

  /// A repeating task that a tick moved on, out of sight until it is due.
  final bool hiddenUntilDue;
  const TaskRecord({
    required this.id,
    required this.listId,
    this.parentId,
    required this.title,
    required this.notes,
    this.dueDate,
    this.dueTime,
    required this.priority,
    this.completedAt,
    required this.sortOrder,
    required this.createdAt,
    required this.modifiedAt,
    this.href,
    this.etag,
    this.baseIcs,
    required this.dirtyFields,
    required this.deleted,
    this.attachments,
    this.location,
    this.recurrence,
    required this.hiddenUntilDue,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['list_id'] = Variable<String>(listId);
    if (!nullToAbsent || parentId != null) {
      map['parent_id'] = Variable<String>(parentId);
    }
    map['title'] = Variable<String>(title);
    map['notes'] = Variable<String>(notes);
    if (!nullToAbsent || dueDate != null) {
      map['due_date'] = Variable<String>(dueDate);
    }
    if (!nullToAbsent || dueTime != null) {
      map['due_time'] = Variable<int>(dueTime);
    }
    map['priority'] = Variable<int>(priority);
    if (!nullToAbsent || completedAt != null) {
      map['completed_at'] = Variable<int>(completedAt);
    }
    map['sort_order'] = Variable<int>(sortOrder);
    map['created_at'] = Variable<int>(createdAt);
    map['modified_at'] = Variable<int>(modifiedAt);
    if (!nullToAbsent || href != null) {
      map['href'] = Variable<String>(href);
    }
    if (!nullToAbsent || etag != null) {
      map['etag'] = Variable<String>(etag);
    }
    if (!nullToAbsent || baseIcs != null) {
      map['base_ics'] = Variable<String>(baseIcs);
    }
    map['dirty_fields'] = Variable<int>(dirtyFields);
    map['deleted'] = Variable<bool>(deleted);
    if (!nullToAbsent || attachments != null) {
      map['attachments'] = Variable<String>(attachments);
    }
    if (!nullToAbsent || location != null) {
      map['location'] = Variable<String>(location);
    }
    if (!nullToAbsent || recurrence != null) {
      map['recurrence'] = Variable<String>(recurrence);
    }
    map['hidden_until_due'] = Variable<bool>(hiddenUntilDue);
    return map;
  }

  TaskRecordsCompanion toCompanion(bool nullToAbsent) {
    return TaskRecordsCompanion(
      id: Value(id),
      listId: Value(listId),
      parentId: parentId == null && nullToAbsent
          ? const Value.absent()
          : Value(parentId),
      title: Value(title),
      notes: Value(notes),
      dueDate: dueDate == null && nullToAbsent
          ? const Value.absent()
          : Value(dueDate),
      dueTime: dueTime == null && nullToAbsent
          ? const Value.absent()
          : Value(dueTime),
      priority: Value(priority),
      completedAt: completedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(completedAt),
      sortOrder: Value(sortOrder),
      createdAt: Value(createdAt),
      modifiedAt: Value(modifiedAt),
      href: href == null && nullToAbsent ? const Value.absent() : Value(href),
      etag: etag == null && nullToAbsent ? const Value.absent() : Value(etag),
      baseIcs: baseIcs == null && nullToAbsent
          ? const Value.absent()
          : Value(baseIcs),
      dirtyFields: Value(dirtyFields),
      deleted: Value(deleted),
      attachments: attachments == null && nullToAbsent
          ? const Value.absent()
          : Value(attachments),
      location: location == null && nullToAbsent
          ? const Value.absent()
          : Value(location),
      recurrence: recurrence == null && nullToAbsent
          ? const Value.absent()
          : Value(recurrence),
      hiddenUntilDue: Value(hiddenUntilDue),
    );
  }

  factory TaskRecord.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TaskRecord(
      id: serializer.fromJson<String>(json['id']),
      listId: serializer.fromJson<String>(json['listId']),
      parentId: serializer.fromJson<String?>(json['parentId']),
      title: serializer.fromJson<String>(json['title']),
      notes: serializer.fromJson<String>(json['notes']),
      dueDate: serializer.fromJson<String?>(json['dueDate']),
      dueTime: serializer.fromJson<int?>(json['dueTime']),
      priority: serializer.fromJson<int>(json['priority']),
      completedAt: serializer.fromJson<int?>(json['completedAt']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      modifiedAt: serializer.fromJson<int>(json['modifiedAt']),
      href: serializer.fromJson<String?>(json['href']),
      etag: serializer.fromJson<String?>(json['etag']),
      baseIcs: serializer.fromJson<String?>(json['baseIcs']),
      dirtyFields: serializer.fromJson<int>(json['dirtyFields']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      attachments: serializer.fromJson<String?>(json['attachments']),
      location: serializer.fromJson<String?>(json['location']),
      recurrence: serializer.fromJson<String?>(json['recurrence']),
      hiddenUntilDue: serializer.fromJson<bool>(json['hiddenUntilDue']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'listId': serializer.toJson<String>(listId),
      'parentId': serializer.toJson<String?>(parentId),
      'title': serializer.toJson<String>(title),
      'notes': serializer.toJson<String>(notes),
      'dueDate': serializer.toJson<String?>(dueDate),
      'dueTime': serializer.toJson<int?>(dueTime),
      'priority': serializer.toJson<int>(priority),
      'completedAt': serializer.toJson<int?>(completedAt),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'createdAt': serializer.toJson<int>(createdAt),
      'modifiedAt': serializer.toJson<int>(modifiedAt),
      'href': serializer.toJson<String?>(href),
      'etag': serializer.toJson<String?>(etag),
      'baseIcs': serializer.toJson<String?>(baseIcs),
      'dirtyFields': serializer.toJson<int>(dirtyFields),
      'deleted': serializer.toJson<bool>(deleted),
      'attachments': serializer.toJson<String?>(attachments),
      'location': serializer.toJson<String?>(location),
      'recurrence': serializer.toJson<String?>(recurrence),
      'hiddenUntilDue': serializer.toJson<bool>(hiddenUntilDue),
    };
  }

  TaskRecord copyWith({
    String? id,
    String? listId,
    Value<String?> parentId = const Value.absent(),
    String? title,
    String? notes,
    Value<String?> dueDate = const Value.absent(),
    Value<int?> dueTime = const Value.absent(),
    int? priority,
    Value<int?> completedAt = const Value.absent(),
    int? sortOrder,
    int? createdAt,
    int? modifiedAt,
    Value<String?> href = const Value.absent(),
    Value<String?> etag = const Value.absent(),
    Value<String?> baseIcs = const Value.absent(),
    int? dirtyFields,
    bool? deleted,
    Value<String?> attachments = const Value.absent(),
    Value<String?> location = const Value.absent(),
    Value<String?> recurrence = const Value.absent(),
    bool? hiddenUntilDue,
  }) => TaskRecord(
    id: id ?? this.id,
    listId: listId ?? this.listId,
    parentId: parentId.present ? parentId.value : this.parentId,
    title: title ?? this.title,
    notes: notes ?? this.notes,
    dueDate: dueDate.present ? dueDate.value : this.dueDate,
    dueTime: dueTime.present ? dueTime.value : this.dueTime,
    priority: priority ?? this.priority,
    completedAt: completedAt.present ? completedAt.value : this.completedAt,
    sortOrder: sortOrder ?? this.sortOrder,
    createdAt: createdAt ?? this.createdAt,
    modifiedAt: modifiedAt ?? this.modifiedAt,
    href: href.present ? href.value : this.href,
    etag: etag.present ? etag.value : this.etag,
    baseIcs: baseIcs.present ? baseIcs.value : this.baseIcs,
    dirtyFields: dirtyFields ?? this.dirtyFields,
    deleted: deleted ?? this.deleted,
    attachments: attachments.present ? attachments.value : this.attachments,
    location: location.present ? location.value : this.location,
    recurrence: recurrence.present ? recurrence.value : this.recurrence,
    hiddenUntilDue: hiddenUntilDue ?? this.hiddenUntilDue,
  );
  TaskRecord copyWithCompanion(TaskRecordsCompanion data) {
    return TaskRecord(
      id: data.id.present ? data.id.value : this.id,
      listId: data.listId.present ? data.listId.value : this.listId,
      parentId: data.parentId.present ? data.parentId.value : this.parentId,
      title: data.title.present ? data.title.value : this.title,
      notes: data.notes.present ? data.notes.value : this.notes,
      dueDate: data.dueDate.present ? data.dueDate.value : this.dueDate,
      dueTime: data.dueTime.present ? data.dueTime.value : this.dueTime,
      priority: data.priority.present ? data.priority.value : this.priority,
      completedAt: data.completedAt.present
          ? data.completedAt.value
          : this.completedAt,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      modifiedAt: data.modifiedAt.present
          ? data.modifiedAt.value
          : this.modifiedAt,
      href: data.href.present ? data.href.value : this.href,
      etag: data.etag.present ? data.etag.value : this.etag,
      baseIcs: data.baseIcs.present ? data.baseIcs.value : this.baseIcs,
      dirtyFields: data.dirtyFields.present
          ? data.dirtyFields.value
          : this.dirtyFields,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      attachments: data.attachments.present
          ? data.attachments.value
          : this.attachments,
      location: data.location.present ? data.location.value : this.location,
      recurrence: data.recurrence.present
          ? data.recurrence.value
          : this.recurrence,
      hiddenUntilDue: data.hiddenUntilDue.present
          ? data.hiddenUntilDue.value
          : this.hiddenUntilDue,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TaskRecord(')
          ..write('id: $id, ')
          ..write('listId: $listId, ')
          ..write('parentId: $parentId, ')
          ..write('title: $title, ')
          ..write('notes: $notes, ')
          ..write('dueDate: $dueDate, ')
          ..write('dueTime: $dueTime, ')
          ..write('priority: $priority, ')
          ..write('completedAt: $completedAt, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAt: $createdAt, ')
          ..write('modifiedAt: $modifiedAt, ')
          ..write('href: $href, ')
          ..write('etag: $etag, ')
          ..write('baseIcs: $baseIcs, ')
          ..write('dirtyFields: $dirtyFields, ')
          ..write('deleted: $deleted, ')
          ..write('attachments: $attachments, ')
          ..write('location: $location, ')
          ..write('recurrence: $recurrence, ')
          ..write('hiddenUntilDue: $hiddenUntilDue')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    id,
    listId,
    parentId,
    title,
    notes,
    dueDate,
    dueTime,
    priority,
    completedAt,
    sortOrder,
    createdAt,
    modifiedAt,
    href,
    etag,
    baseIcs,
    dirtyFields,
    deleted,
    attachments,
    location,
    recurrence,
    hiddenUntilDue,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TaskRecord &&
          other.id == this.id &&
          other.listId == this.listId &&
          other.parentId == this.parentId &&
          other.title == this.title &&
          other.notes == this.notes &&
          other.dueDate == this.dueDate &&
          other.dueTime == this.dueTime &&
          other.priority == this.priority &&
          other.completedAt == this.completedAt &&
          other.sortOrder == this.sortOrder &&
          other.createdAt == this.createdAt &&
          other.modifiedAt == this.modifiedAt &&
          other.href == this.href &&
          other.etag == this.etag &&
          other.baseIcs == this.baseIcs &&
          other.dirtyFields == this.dirtyFields &&
          other.deleted == this.deleted &&
          other.attachments == this.attachments &&
          other.location == this.location &&
          other.recurrence == this.recurrence &&
          other.hiddenUntilDue == this.hiddenUntilDue);
}

class TaskRecordsCompanion extends UpdateCompanion<TaskRecord> {
  final Value<String> id;
  final Value<String> listId;
  final Value<String?> parentId;
  final Value<String> title;
  final Value<String> notes;
  final Value<String?> dueDate;
  final Value<int?> dueTime;
  final Value<int> priority;
  final Value<int?> completedAt;
  final Value<int> sortOrder;
  final Value<int> createdAt;
  final Value<int> modifiedAt;
  final Value<String?> href;
  final Value<String?> etag;
  final Value<String?> baseIcs;
  final Value<int> dirtyFields;
  final Value<bool> deleted;
  final Value<String?> attachments;
  final Value<String?> location;
  final Value<String?> recurrence;
  final Value<bool> hiddenUntilDue;
  final Value<int> rowid;
  const TaskRecordsCompanion({
    this.id = const Value.absent(),
    this.listId = const Value.absent(),
    this.parentId = const Value.absent(),
    this.title = const Value.absent(),
    this.notes = const Value.absent(),
    this.dueDate = const Value.absent(),
    this.dueTime = const Value.absent(),
    this.priority = const Value.absent(),
    this.completedAt = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.modifiedAt = const Value.absent(),
    this.href = const Value.absent(),
    this.etag = const Value.absent(),
    this.baseIcs = const Value.absent(),
    this.dirtyFields = const Value.absent(),
    this.deleted = const Value.absent(),
    this.attachments = const Value.absent(),
    this.location = const Value.absent(),
    this.recurrence = const Value.absent(),
    this.hiddenUntilDue = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TaskRecordsCompanion.insert({
    required String id,
    required String listId,
    this.parentId = const Value.absent(),
    required String title,
    this.notes = const Value.absent(),
    this.dueDate = const Value.absent(),
    this.dueTime = const Value.absent(),
    this.priority = const Value.absent(),
    this.completedAt = const Value.absent(),
    required int sortOrder,
    required int createdAt,
    required int modifiedAt,
    this.href = const Value.absent(),
    this.etag = const Value.absent(),
    this.baseIcs = const Value.absent(),
    this.dirtyFields = const Value.absent(),
    this.deleted = const Value.absent(),
    this.attachments = const Value.absent(),
    this.location = const Value.absent(),
    this.recurrence = const Value.absent(),
    this.hiddenUntilDue = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       listId = Value(listId),
       title = Value(title),
       sortOrder = Value(sortOrder),
       createdAt = Value(createdAt),
       modifiedAt = Value(modifiedAt);
  static Insertable<TaskRecord> custom({
    Expression<String>? id,
    Expression<String>? listId,
    Expression<String>? parentId,
    Expression<String>? title,
    Expression<String>? notes,
    Expression<String>? dueDate,
    Expression<int>? dueTime,
    Expression<int>? priority,
    Expression<int>? completedAt,
    Expression<int>? sortOrder,
    Expression<int>? createdAt,
    Expression<int>? modifiedAt,
    Expression<String>? href,
    Expression<String>? etag,
    Expression<String>? baseIcs,
    Expression<int>? dirtyFields,
    Expression<bool>? deleted,
    Expression<String>? attachments,
    Expression<String>? location,
    Expression<String>? recurrence,
    Expression<bool>? hiddenUntilDue,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (listId != null) 'list_id': listId,
      if (parentId != null) 'parent_id': parentId,
      if (title != null) 'title': title,
      if (notes != null) 'notes': notes,
      if (dueDate != null) 'due_date': dueDate,
      if (dueTime != null) 'due_time': dueTime,
      if (priority != null) 'priority': priority,
      if (completedAt != null) 'completed_at': completedAt,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (createdAt != null) 'created_at': createdAt,
      if (modifiedAt != null) 'modified_at': modifiedAt,
      if (href != null) 'href': href,
      if (etag != null) 'etag': etag,
      if (baseIcs != null) 'base_ics': baseIcs,
      if (dirtyFields != null) 'dirty_fields': dirtyFields,
      if (deleted != null) 'deleted': deleted,
      if (attachments != null) 'attachments': attachments,
      if (location != null) 'location': location,
      if (recurrence != null) 'recurrence': recurrence,
      if (hiddenUntilDue != null) 'hidden_until_due': hiddenUntilDue,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TaskRecordsCompanion copyWith({
    Value<String>? id,
    Value<String>? listId,
    Value<String?>? parentId,
    Value<String>? title,
    Value<String>? notes,
    Value<String?>? dueDate,
    Value<int?>? dueTime,
    Value<int>? priority,
    Value<int?>? completedAt,
    Value<int>? sortOrder,
    Value<int>? createdAt,
    Value<int>? modifiedAt,
    Value<String?>? href,
    Value<String?>? etag,
    Value<String?>? baseIcs,
    Value<int>? dirtyFields,
    Value<bool>? deleted,
    Value<String?>? attachments,
    Value<String?>? location,
    Value<String?>? recurrence,
    Value<bool>? hiddenUntilDue,
    Value<int>? rowid,
  }) {
    return TaskRecordsCompanion(
      id: id ?? this.id,
      listId: listId ?? this.listId,
      parentId: parentId ?? this.parentId,
      title: title ?? this.title,
      notes: notes ?? this.notes,
      dueDate: dueDate ?? this.dueDate,
      dueTime: dueTime ?? this.dueTime,
      priority: priority ?? this.priority,
      completedAt: completedAt ?? this.completedAt,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
      modifiedAt: modifiedAt ?? this.modifiedAt,
      href: href ?? this.href,
      etag: etag ?? this.etag,
      baseIcs: baseIcs ?? this.baseIcs,
      dirtyFields: dirtyFields ?? this.dirtyFields,
      deleted: deleted ?? this.deleted,
      attachments: attachments ?? this.attachments,
      location: location ?? this.location,
      recurrence: recurrence ?? this.recurrence,
      hiddenUntilDue: hiddenUntilDue ?? this.hiddenUntilDue,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (listId.present) {
      map['list_id'] = Variable<String>(listId.value);
    }
    if (parentId.present) {
      map['parent_id'] = Variable<String>(parentId.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (notes.present) {
      map['notes'] = Variable<String>(notes.value);
    }
    if (dueDate.present) {
      map['due_date'] = Variable<String>(dueDate.value);
    }
    if (dueTime.present) {
      map['due_time'] = Variable<int>(dueTime.value);
    }
    if (priority.present) {
      map['priority'] = Variable<int>(priority.value);
    }
    if (completedAt.present) {
      map['completed_at'] = Variable<int>(completedAt.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (modifiedAt.present) {
      map['modified_at'] = Variable<int>(modifiedAt.value);
    }
    if (href.present) {
      map['href'] = Variable<String>(href.value);
    }
    if (etag.present) {
      map['etag'] = Variable<String>(etag.value);
    }
    if (baseIcs.present) {
      map['base_ics'] = Variable<String>(baseIcs.value);
    }
    if (dirtyFields.present) {
      map['dirty_fields'] = Variable<int>(dirtyFields.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (attachments.present) {
      map['attachments'] = Variable<String>(attachments.value);
    }
    if (location.present) {
      map['location'] = Variable<String>(location.value);
    }
    if (recurrence.present) {
      map['recurrence'] = Variable<String>(recurrence.value);
    }
    if (hiddenUntilDue.present) {
      map['hidden_until_due'] = Variable<bool>(hiddenUntilDue.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TaskRecordsCompanion(')
          ..write('id: $id, ')
          ..write('listId: $listId, ')
          ..write('parentId: $parentId, ')
          ..write('title: $title, ')
          ..write('notes: $notes, ')
          ..write('dueDate: $dueDate, ')
          ..write('dueTime: $dueTime, ')
          ..write('priority: $priority, ')
          ..write('completedAt: $completedAt, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAt: $createdAt, ')
          ..write('modifiedAt: $modifiedAt, ')
          ..write('href: $href, ')
          ..write('etag: $etag, ')
          ..write('baseIcs: $baseIcs, ')
          ..write('dirtyFields: $dirtyFields, ')
          ..write('deleted: $deleted, ')
          ..write('attachments: $attachments, ')
          ..write('location: $location, ')
          ..write('recurrence: $recurrence, ')
          ..write('hiddenUntilDue: $hiddenUntilDue, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SettingRecordsTable extends SettingRecords
    with TableInfo<$SettingRecordsTable, SettingRecord> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SettingRecordsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'settings';
  @override
  VerificationContext validateIntegrity(
    Insertable<SettingRecord> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  SettingRecord map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SettingRecord(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $SettingRecordsTable createAlias(String alias) {
    return $SettingRecordsTable(attachedDatabase, alias);
  }
}

class SettingRecord extends DataClass implements Insertable<SettingRecord> {
  final String key;
  final String value;
  const SettingRecord({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  SettingRecordsCompanion toCompanion(bool nullToAbsent) {
    return SettingRecordsCompanion(key: Value(key), value: Value(value));
  }

  factory SettingRecord.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SettingRecord(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
    };
  }

  SettingRecord copyWith({String? key, String? value}) =>
      SettingRecord(key: key ?? this.key, value: value ?? this.value);
  SettingRecord copyWithCompanion(SettingRecordsCompanion data) {
    return SettingRecord(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SettingRecord(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SettingRecord &&
          other.key == this.key &&
          other.value == this.value);
}

class SettingRecordsCompanion extends UpdateCompanion<SettingRecord> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const SettingRecordsCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SettingRecordsCompanion.insert({
    required String key,
    required String value,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value);
  static Insertable<SettingRecord> custom({
    Expression<String>? key,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SettingRecordsCompanion copyWith({
    Value<String>? key,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return SettingRecordsCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SettingRecordsCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$TaskDatabase extends GeneratedDatabase {
  _$TaskDatabase(QueryExecutor e) : super(e);
  $TaskDatabaseManager get managers => $TaskDatabaseManager(this);
  late final $ListRecordsTable listRecords = $ListRecordsTable(this);
  late final $TaskRecordsTable taskRecords = $TaskRecordsTable(this);
  late final $SettingRecordsTable settingRecords = $SettingRecordsTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    listRecords,
    taskRecords,
    settingRecords,
  ];
}

typedef $$ListRecordsTableCreateCompanionBuilder =
    ListRecordsCompanion Function({
      required String id,
      required String name,
      required String color,
      required String icon,
      required int sortOrder,
      Value<String?> remoteHref,
      Value<String?> syncToken,
      Value<int> dirtyFields,
      Value<bool> deleted,
      Value<int> rowid,
    });
typedef $$ListRecordsTableUpdateCompanionBuilder =
    ListRecordsCompanion Function({
      Value<String> id,
      Value<String> name,
      Value<String> color,
      Value<String> icon,
      Value<int> sortOrder,
      Value<String?> remoteHref,
      Value<String?> syncToken,
      Value<int> dirtyFields,
      Value<bool> deleted,
      Value<int> rowid,
    });

class $$ListRecordsTableFilterComposer
    extends Composer<_$TaskDatabase, $ListRecordsTable> {
  $$ListRecordsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get color => $composableBuilder(
    column: $table.color,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get icon => $composableBuilder(
    column: $table.icon,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get remoteHref => $composableBuilder(
    column: $table.remoteHref,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncToken => $composableBuilder(
    column: $table.syncToken,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get dirtyFields => $composableBuilder(
    column: $table.dirtyFields,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get deleted => $composableBuilder(
    column: $table.deleted,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ListRecordsTableOrderingComposer
    extends Composer<_$TaskDatabase, $ListRecordsTable> {
  $$ListRecordsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get color => $composableBuilder(
    column: $table.color,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get icon => $composableBuilder(
    column: $table.icon,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get remoteHref => $composableBuilder(
    column: $table.remoteHref,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncToken => $composableBuilder(
    column: $table.syncToken,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get dirtyFields => $composableBuilder(
    column: $table.dirtyFields,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get deleted => $composableBuilder(
    column: $table.deleted,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ListRecordsTableAnnotationComposer
    extends Composer<_$TaskDatabase, $ListRecordsTable> {
  $$ListRecordsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get color =>
      $composableBuilder(column: $table.color, builder: (column) => column);

  GeneratedColumn<String> get icon =>
      $composableBuilder(column: $table.icon, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<String> get remoteHref => $composableBuilder(
    column: $table.remoteHref,
    builder: (column) => column,
  );

  GeneratedColumn<String> get syncToken =>
      $composableBuilder(column: $table.syncToken, builder: (column) => column);

  GeneratedColumn<int> get dirtyFields => $composableBuilder(
    column: $table.dirtyFields,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);
}

class $$ListRecordsTableTableManager
    extends
        RootTableManager<
          _$TaskDatabase,
          $ListRecordsTable,
          ListRecord,
          $$ListRecordsTableFilterComposer,
          $$ListRecordsTableOrderingComposer,
          $$ListRecordsTableAnnotationComposer,
          $$ListRecordsTableCreateCompanionBuilder,
          $$ListRecordsTableUpdateCompanionBuilder,
          (
            ListRecord,
            BaseReferences<_$TaskDatabase, $ListRecordsTable, ListRecord>,
          ),
          ListRecord,
          PrefetchHooks Function()
        > {
  $$ListRecordsTableTableManager(_$TaskDatabase db, $ListRecordsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ListRecordsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ListRecordsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ListRecordsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> color = const Value.absent(),
                Value<String> icon = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<String?> remoteHref = const Value.absent(),
                Value<String?> syncToken = const Value.absent(),
                Value<int> dirtyFields = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ListRecordsCompanion(
                id: id,
                name: name,
                color: color,
                icon: icon,
                sortOrder: sortOrder,
                remoteHref: remoteHref,
                syncToken: syncToken,
                dirtyFields: dirtyFields,
                deleted: deleted,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                required String color,
                required String icon,
                required int sortOrder,
                Value<String?> remoteHref = const Value.absent(),
                Value<String?> syncToken = const Value.absent(),
                Value<int> dirtyFields = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ListRecordsCompanion.insert(
                id: id,
                name: name,
                color: color,
                icon: icon,
                sortOrder: sortOrder,
                remoteHref: remoteHref,
                syncToken: syncToken,
                dirtyFields: dirtyFields,
                deleted: deleted,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ListRecordsTable, ListRecord>(table),
                  BaseReferences<_$TaskDatabase, $ListRecordsTable, ListRecord>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ListRecordsTableProcessedTableManager =
    ProcessedTableManager<
      _$TaskDatabase,
      $ListRecordsTable,
      ListRecord,
      $$ListRecordsTableFilterComposer,
      $$ListRecordsTableOrderingComposer,
      $$ListRecordsTableAnnotationComposer,
      $$ListRecordsTableCreateCompanionBuilder,
      $$ListRecordsTableUpdateCompanionBuilder,
      (
        ListRecord,
        BaseReferences<_$TaskDatabase, $ListRecordsTable, ListRecord>,
      ),
      ListRecord,
      PrefetchHooks Function()
    >;
typedef $$TaskRecordsTableCreateCompanionBuilder =
    TaskRecordsCompanion Function({
      required String id,
      required String listId,
      Value<String?> parentId,
      required String title,
      Value<String> notes,
      Value<String?> dueDate,
      Value<int?> dueTime,
      Value<int> priority,
      Value<int?> completedAt,
      required int sortOrder,
      required int createdAt,
      required int modifiedAt,
      Value<String?> href,
      Value<String?> etag,
      Value<String?> baseIcs,
      Value<int> dirtyFields,
      Value<bool> deleted,
      Value<String?> attachments,
      Value<String?> location,
      Value<String?> recurrence,
      Value<bool> hiddenUntilDue,
      Value<int> rowid,
    });
typedef $$TaskRecordsTableUpdateCompanionBuilder =
    TaskRecordsCompanion Function({
      Value<String> id,
      Value<String> listId,
      Value<String?> parentId,
      Value<String> title,
      Value<String> notes,
      Value<String?> dueDate,
      Value<int?> dueTime,
      Value<int> priority,
      Value<int?> completedAt,
      Value<int> sortOrder,
      Value<int> createdAt,
      Value<int> modifiedAt,
      Value<String?> href,
      Value<String?> etag,
      Value<String?> baseIcs,
      Value<int> dirtyFields,
      Value<bool> deleted,
      Value<String?> attachments,
      Value<String?> location,
      Value<String?> recurrence,
      Value<bool> hiddenUntilDue,
      Value<int> rowid,
    });

class $$TaskRecordsTableFilterComposer
    extends Composer<_$TaskDatabase, $TaskRecordsTable> {
  $$TaskRecordsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get listId => $composableBuilder(
    column: $table.listId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get parentId => $composableBuilder(
    column: $table.parentId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dueDate => $composableBuilder(
    column: $table.dueDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get dueTime => $composableBuilder(
    column: $table.dueTime,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get priority => $composableBuilder(
    column: $table.priority,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get modifiedAt => $composableBuilder(
    column: $table.modifiedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get href => $composableBuilder(
    column: $table.href,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get etag => $composableBuilder(
    column: $table.etag,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get baseIcs => $composableBuilder(
    column: $table.baseIcs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get dirtyFields => $composableBuilder(
    column: $table.dirtyFields,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get deleted => $composableBuilder(
    column: $table.deleted,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get attachments => $composableBuilder(
    column: $table.attachments,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get location => $composableBuilder(
    column: $table.location,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get recurrence => $composableBuilder(
    column: $table.recurrence,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get hiddenUntilDue => $composableBuilder(
    column: $table.hiddenUntilDue,
    builder: (column) => ColumnFilters(column),
  );
}

class $$TaskRecordsTableOrderingComposer
    extends Composer<_$TaskDatabase, $TaskRecordsTable> {
  $$TaskRecordsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get listId => $composableBuilder(
    column: $table.listId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get parentId => $composableBuilder(
    column: $table.parentId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dueDate => $composableBuilder(
    column: $table.dueDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get dueTime => $composableBuilder(
    column: $table.dueTime,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get priority => $composableBuilder(
    column: $table.priority,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get modifiedAt => $composableBuilder(
    column: $table.modifiedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get href => $composableBuilder(
    column: $table.href,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get etag => $composableBuilder(
    column: $table.etag,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get baseIcs => $composableBuilder(
    column: $table.baseIcs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get dirtyFields => $composableBuilder(
    column: $table.dirtyFields,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get deleted => $composableBuilder(
    column: $table.deleted,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get attachments => $composableBuilder(
    column: $table.attachments,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get location => $composableBuilder(
    column: $table.location,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get recurrence => $composableBuilder(
    column: $table.recurrence,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get hiddenUntilDue => $composableBuilder(
    column: $table.hiddenUntilDue,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$TaskRecordsTableAnnotationComposer
    extends Composer<_$TaskDatabase, $TaskRecordsTable> {
  $$TaskRecordsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get listId =>
      $composableBuilder(column: $table.listId, builder: (column) => column);

  GeneratedColumn<String> get parentId =>
      $composableBuilder(column: $table.parentId, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get notes =>
      $composableBuilder(column: $table.notes, builder: (column) => column);

  GeneratedColumn<String> get dueDate =>
      $composableBuilder(column: $table.dueDate, builder: (column) => column);

  GeneratedColumn<int> get dueTime =>
      $composableBuilder(column: $table.dueTime, builder: (column) => column);

  GeneratedColumn<int> get priority =>
      $composableBuilder(column: $table.priority, builder: (column) => column);

  GeneratedColumn<int> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get modifiedAt => $composableBuilder(
    column: $table.modifiedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get href =>
      $composableBuilder(column: $table.href, builder: (column) => column);

  GeneratedColumn<String> get etag =>
      $composableBuilder(column: $table.etag, builder: (column) => column);

  GeneratedColumn<String> get baseIcs =>
      $composableBuilder(column: $table.baseIcs, builder: (column) => column);

  GeneratedColumn<int> get dirtyFields => $composableBuilder(
    column: $table.dirtyFields,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<String> get attachments => $composableBuilder(
    column: $table.attachments,
    builder: (column) => column,
  );

  GeneratedColumn<String> get location =>
      $composableBuilder(column: $table.location, builder: (column) => column);

  GeneratedColumn<String> get recurrence => $composableBuilder(
    column: $table.recurrence,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get hiddenUntilDue => $composableBuilder(
    column: $table.hiddenUntilDue,
    builder: (column) => column,
  );
}

class $$TaskRecordsTableTableManager
    extends
        RootTableManager<
          _$TaskDatabase,
          $TaskRecordsTable,
          TaskRecord,
          $$TaskRecordsTableFilterComposer,
          $$TaskRecordsTableOrderingComposer,
          $$TaskRecordsTableAnnotationComposer,
          $$TaskRecordsTableCreateCompanionBuilder,
          $$TaskRecordsTableUpdateCompanionBuilder,
          (
            TaskRecord,
            BaseReferences<_$TaskDatabase, $TaskRecordsTable, TaskRecord>,
          ),
          TaskRecord,
          PrefetchHooks Function()
        > {
  $$TaskRecordsTableTableManager(_$TaskDatabase db, $TaskRecordsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TaskRecordsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TaskRecordsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TaskRecordsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> listId = const Value.absent(),
                Value<String?> parentId = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> notes = const Value.absent(),
                Value<String?> dueDate = const Value.absent(),
                Value<int?> dueTime = const Value.absent(),
                Value<int> priority = const Value.absent(),
                Value<int?> completedAt = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> modifiedAt = const Value.absent(),
                Value<String?> href = const Value.absent(),
                Value<String?> etag = const Value.absent(),
                Value<String?> baseIcs = const Value.absent(),
                Value<int> dirtyFields = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String?> attachments = const Value.absent(),
                Value<String?> location = const Value.absent(),
                Value<String?> recurrence = const Value.absent(),
                Value<bool> hiddenUntilDue = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TaskRecordsCompanion(
                id: id,
                listId: listId,
                parentId: parentId,
                title: title,
                notes: notes,
                dueDate: dueDate,
                dueTime: dueTime,
                priority: priority,
                completedAt: completedAt,
                sortOrder: sortOrder,
                createdAt: createdAt,
                modifiedAt: modifiedAt,
                href: href,
                etag: etag,
                baseIcs: baseIcs,
                dirtyFields: dirtyFields,
                deleted: deleted,
                attachments: attachments,
                location: location,
                recurrence: recurrence,
                hiddenUntilDue: hiddenUntilDue,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String listId,
                Value<String?> parentId = const Value.absent(),
                required String title,
                Value<String> notes = const Value.absent(),
                Value<String?> dueDate = const Value.absent(),
                Value<int?> dueTime = const Value.absent(),
                Value<int> priority = const Value.absent(),
                Value<int?> completedAt = const Value.absent(),
                required int sortOrder,
                required int createdAt,
                required int modifiedAt,
                Value<String?> href = const Value.absent(),
                Value<String?> etag = const Value.absent(),
                Value<String?> baseIcs = const Value.absent(),
                Value<int> dirtyFields = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String?> attachments = const Value.absent(),
                Value<String?> location = const Value.absent(),
                Value<String?> recurrence = const Value.absent(),
                Value<bool> hiddenUntilDue = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TaskRecordsCompanion.insert(
                id: id,
                listId: listId,
                parentId: parentId,
                title: title,
                notes: notes,
                dueDate: dueDate,
                dueTime: dueTime,
                priority: priority,
                completedAt: completedAt,
                sortOrder: sortOrder,
                createdAt: createdAt,
                modifiedAt: modifiedAt,
                href: href,
                etag: etag,
                baseIcs: baseIcs,
                dirtyFields: dirtyFields,
                deleted: deleted,
                attachments: attachments,
                location: location,
                recurrence: recurrence,
                hiddenUntilDue: hiddenUntilDue,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TaskRecordsTable, TaskRecord>(table),
                  BaseReferences<_$TaskDatabase, $TaskRecordsTable, TaskRecord>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$TaskRecordsTableProcessedTableManager =
    ProcessedTableManager<
      _$TaskDatabase,
      $TaskRecordsTable,
      TaskRecord,
      $$TaskRecordsTableFilterComposer,
      $$TaskRecordsTableOrderingComposer,
      $$TaskRecordsTableAnnotationComposer,
      $$TaskRecordsTableCreateCompanionBuilder,
      $$TaskRecordsTableUpdateCompanionBuilder,
      (
        TaskRecord,
        BaseReferences<_$TaskDatabase, $TaskRecordsTable, TaskRecord>,
      ),
      TaskRecord,
      PrefetchHooks Function()
    >;
typedef $$SettingRecordsTableCreateCompanionBuilder =
    SettingRecordsCompanion Function({
      required String key,
      required String value,
      Value<int> rowid,
    });
typedef $$SettingRecordsTableUpdateCompanionBuilder =
    SettingRecordsCompanion Function({
      Value<String> key,
      Value<String> value,
      Value<int> rowid,
    });

class $$SettingRecordsTableFilterComposer
    extends Composer<_$TaskDatabase, $SettingRecordsTable> {
  $$SettingRecordsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SettingRecordsTableOrderingComposer
    extends Composer<_$TaskDatabase, $SettingRecordsTable> {
  $$SettingRecordsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SettingRecordsTableAnnotationComposer
    extends Composer<_$TaskDatabase, $SettingRecordsTable> {
  $$SettingRecordsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$SettingRecordsTableTableManager
    extends
        RootTableManager<
          _$TaskDatabase,
          $SettingRecordsTable,
          SettingRecord,
          $$SettingRecordsTableFilterComposer,
          $$SettingRecordsTableOrderingComposer,
          $$SettingRecordsTableAnnotationComposer,
          $$SettingRecordsTableCreateCompanionBuilder,
          $$SettingRecordsTableUpdateCompanionBuilder,
          (
            SettingRecord,
            BaseReferences<_$TaskDatabase, $SettingRecordsTable, SettingRecord>,
          ),
          SettingRecord,
          PrefetchHooks Function()
        > {
  $$SettingRecordsTableTableManager(
    _$TaskDatabase db,
    $SettingRecordsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SettingRecordsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SettingRecordsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SettingRecordsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> key = const Value.absent(),
                Value<String> value = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) =>
                  SettingRecordsCompanion(key: key, value: value, rowid: rowid),
          createCompanionCallback:
              ({
                required String key,
                required String value,
                Value<int> rowid = const Value.absent(),
              }) => SettingRecordsCompanion.insert(
                key: key,
                value: value,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SettingRecordsTable, SettingRecord>(table),
                  BaseReferences<
                    _$TaskDatabase,
                    $SettingRecordsTable,
                    SettingRecord
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SettingRecordsTableProcessedTableManager =
    ProcessedTableManager<
      _$TaskDatabase,
      $SettingRecordsTable,
      SettingRecord,
      $$SettingRecordsTableFilterComposer,
      $$SettingRecordsTableOrderingComposer,
      $$SettingRecordsTableAnnotationComposer,
      $$SettingRecordsTableCreateCompanionBuilder,
      $$SettingRecordsTableUpdateCompanionBuilder,
      (
        SettingRecord,
        BaseReferences<_$TaskDatabase, $SettingRecordsTable, SettingRecord>,
      ),
      SettingRecord,
      PrefetchHooks Function()
    >;

class $TaskDatabaseManager {
  final _$TaskDatabase _db;
  $TaskDatabaseManager(this._db);
  $$ListRecordsTableTableManager get listRecords =>
      $$ListRecordsTableTableManager(_db, _db.listRecords);
  $$TaskRecordsTableTableManager get taskRecords =>
      $$TaskRecordsTableTableManager(_db, _db.taskRecords);
  $$SettingRecordsTableTableManager get settingRecords =>
      $$SettingRecordsTableTableManager(_db, _db.settingRecords);
}
