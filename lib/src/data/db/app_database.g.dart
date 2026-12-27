// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $FavoriteItemsTable extends FavoriteItems
    with TableInfo<$FavoriteItemsTable, FavoriteItem> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $FavoriteItemsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _bvidMeta = const VerificationMeta('bvid');
  @override
  late final GeneratedColumn<String> bvid = GeneratedColumn<String>(
    'bvid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _cidMeta = const VerificationMeta('cid');
  @override
  late final GeneratedColumn<int> cid = GeneratedColumn<int>(
    'cid',
    aliasedName,
    true,
    type: DriftSqlType.int,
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
  static const VerificationMeta _partTitleMeta = const VerificationMeta(
    'partTitle',
  );
  @override
  late final GeneratedColumn<String> partTitle = GeneratedColumn<String>(
    'part_title',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _upNameMeta = const VerificationMeta('upName');
  @override
  late final GeneratedColumn<String> upName = GeneratedColumn<String>(
    'up_name',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _coverUrlMeta = const VerificationMeta(
    'coverUrl',
  );
  @override
  late final GeneratedColumn<String> coverUrl = GeneratedColumn<String>(
    'cover_url',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _durationSecMeta = const VerificationMeta(
    'durationSec',
  );
  @override
  late final GeneratedColumn<int> durationSec = GeneratedColumn<int>(
    'duration_sec',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _createdAtMsMeta = const VerificationMeta(
    'createdAtMs',
  );
  @override
  late final GeneratedColumn<int> createdAtMs = GeneratedColumn<int>(
    'created_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    bvid,
    cid,
    title,
    partTitle,
    upName,
    coverUrl,
    durationSec,
    createdAtMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'favorite_items';
  @override
  VerificationContext validateIntegrity(
    Insertable<FavoriteItem> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('bvid')) {
      context.handle(
        _bvidMeta,
        bvid.isAcceptableOrUnknown(data['bvid']!, _bvidMeta),
      );
    } else if (isInserting) {
      context.missing(_bvidMeta);
    }
    if (data.containsKey('cid')) {
      context.handle(
        _cidMeta,
        cid.isAcceptableOrUnknown(data['cid']!, _cidMeta),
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
    if (data.containsKey('part_title')) {
      context.handle(
        _partTitleMeta,
        partTitle.isAcceptableOrUnknown(data['part_title']!, _partTitleMeta),
      );
    }
    if (data.containsKey('up_name')) {
      context.handle(
        _upNameMeta,
        upName.isAcceptableOrUnknown(data['up_name']!, _upNameMeta),
      );
    }
    if (data.containsKey('cover_url')) {
      context.handle(
        _coverUrlMeta,
        coverUrl.isAcceptableOrUnknown(data['cover_url']!, _coverUrlMeta),
      );
    }
    if (data.containsKey('duration_sec')) {
      context.handle(
        _durationSecMeta,
        durationSec.isAcceptableOrUnknown(
          data['duration_sec']!,
          _durationSecMeta,
        ),
      );
    }
    if (data.containsKey('created_at_ms')) {
      context.handle(
        _createdAtMsMeta,
        createdAtMs.isAcceptableOrUnknown(
          data['created_at_ms']!,
          _createdAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_createdAtMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {bvid};
  @override
  FavoriteItem map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return FavoriteItem(
      bvid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}bvid'],
      )!,
      cid: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cid'],
      ),
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      partTitle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}part_title'],
      ),
      upName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}up_name'],
      ),
      coverUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cover_url'],
      ),
      durationSec: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}duration_sec'],
      )!,
      createdAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at_ms'],
      )!,
    );
  }

  @override
  $FavoriteItemsTable createAlias(String alias) {
    return $FavoriteItemsTable(attachedDatabase, alias);
  }
}

class FavoriteItem extends DataClass implements Insertable<FavoriteItem> {
  final String bvid;
  final int? cid;
  final String title;
  final String? partTitle;
  final String? upName;
  final String? coverUrl;
  final int durationSec;
  final int createdAtMs;
  const FavoriteItem({
    required this.bvid,
    this.cid,
    required this.title,
    this.partTitle,
    this.upName,
    this.coverUrl,
    required this.durationSec,
    required this.createdAtMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['bvid'] = Variable<String>(bvid);
    if (!nullToAbsent || cid != null) {
      map['cid'] = Variable<int>(cid);
    }
    map['title'] = Variable<String>(title);
    if (!nullToAbsent || partTitle != null) {
      map['part_title'] = Variable<String>(partTitle);
    }
    if (!nullToAbsent || upName != null) {
      map['up_name'] = Variable<String>(upName);
    }
    if (!nullToAbsent || coverUrl != null) {
      map['cover_url'] = Variable<String>(coverUrl);
    }
    map['duration_sec'] = Variable<int>(durationSec);
    map['created_at_ms'] = Variable<int>(createdAtMs);
    return map;
  }

  FavoriteItemsCompanion toCompanion(bool nullToAbsent) {
    return FavoriteItemsCompanion(
      bvid: Value(bvid),
      cid: cid == null && nullToAbsent ? const Value.absent() : Value(cid),
      title: Value(title),
      partTitle: partTitle == null && nullToAbsent
          ? const Value.absent()
          : Value(partTitle),
      upName: upName == null && nullToAbsent
          ? const Value.absent()
          : Value(upName),
      coverUrl: coverUrl == null && nullToAbsent
          ? const Value.absent()
          : Value(coverUrl),
      durationSec: Value(durationSec),
      createdAtMs: Value(createdAtMs),
    );
  }

  factory FavoriteItem.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return FavoriteItem(
      bvid: serializer.fromJson<String>(json['bvid']),
      cid: serializer.fromJson<int?>(json['cid']),
      title: serializer.fromJson<String>(json['title']),
      partTitle: serializer.fromJson<String?>(json['partTitle']),
      upName: serializer.fromJson<String?>(json['upName']),
      coverUrl: serializer.fromJson<String?>(json['coverUrl']),
      durationSec: serializer.fromJson<int>(json['durationSec']),
      createdAtMs: serializer.fromJson<int>(json['createdAtMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'bvid': serializer.toJson<String>(bvid),
      'cid': serializer.toJson<int?>(cid),
      'title': serializer.toJson<String>(title),
      'partTitle': serializer.toJson<String?>(partTitle),
      'upName': serializer.toJson<String?>(upName),
      'coverUrl': serializer.toJson<String?>(coverUrl),
      'durationSec': serializer.toJson<int>(durationSec),
      'createdAtMs': serializer.toJson<int>(createdAtMs),
    };
  }

  FavoriteItem copyWith({
    String? bvid,
    Value<int?> cid = const Value.absent(),
    String? title,
    Value<String?> partTitle = const Value.absent(),
    Value<String?> upName = const Value.absent(),
    Value<String?> coverUrl = const Value.absent(),
    int? durationSec,
    int? createdAtMs,
  }) => FavoriteItem(
    bvid: bvid ?? this.bvid,
    cid: cid.present ? cid.value : this.cid,
    title: title ?? this.title,
    partTitle: partTitle.present ? partTitle.value : this.partTitle,
    upName: upName.present ? upName.value : this.upName,
    coverUrl: coverUrl.present ? coverUrl.value : this.coverUrl,
    durationSec: durationSec ?? this.durationSec,
    createdAtMs: createdAtMs ?? this.createdAtMs,
  );
  FavoriteItem copyWithCompanion(FavoriteItemsCompanion data) {
    return FavoriteItem(
      bvid: data.bvid.present ? data.bvid.value : this.bvid,
      cid: data.cid.present ? data.cid.value : this.cid,
      title: data.title.present ? data.title.value : this.title,
      partTitle: data.partTitle.present ? data.partTitle.value : this.partTitle,
      upName: data.upName.present ? data.upName.value : this.upName,
      coverUrl: data.coverUrl.present ? data.coverUrl.value : this.coverUrl,
      durationSec: data.durationSec.present
          ? data.durationSec.value
          : this.durationSec,
      createdAtMs: data.createdAtMs.present
          ? data.createdAtMs.value
          : this.createdAtMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('FavoriteItem(')
          ..write('bvid: $bvid, ')
          ..write('cid: $cid, ')
          ..write('title: $title, ')
          ..write('partTitle: $partTitle, ')
          ..write('upName: $upName, ')
          ..write('coverUrl: $coverUrl, ')
          ..write('durationSec: $durationSec, ')
          ..write('createdAtMs: $createdAtMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    bvid,
    cid,
    title,
    partTitle,
    upName,
    coverUrl,
    durationSec,
    createdAtMs,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is FavoriteItem &&
          other.bvid == this.bvid &&
          other.cid == this.cid &&
          other.title == this.title &&
          other.partTitle == this.partTitle &&
          other.upName == this.upName &&
          other.coverUrl == this.coverUrl &&
          other.durationSec == this.durationSec &&
          other.createdAtMs == this.createdAtMs);
}

class FavoriteItemsCompanion extends UpdateCompanion<FavoriteItem> {
  final Value<String> bvid;
  final Value<int?> cid;
  final Value<String> title;
  final Value<String?> partTitle;
  final Value<String?> upName;
  final Value<String?> coverUrl;
  final Value<int> durationSec;
  final Value<int> createdAtMs;
  final Value<int> rowid;
  const FavoriteItemsCompanion({
    this.bvid = const Value.absent(),
    this.cid = const Value.absent(),
    this.title = const Value.absent(),
    this.partTitle = const Value.absent(),
    this.upName = const Value.absent(),
    this.coverUrl = const Value.absent(),
    this.durationSec = const Value.absent(),
    this.createdAtMs = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  FavoriteItemsCompanion.insert({
    required String bvid,
    this.cid = const Value.absent(),
    required String title,
    this.partTitle = const Value.absent(),
    this.upName = const Value.absent(),
    this.coverUrl = const Value.absent(),
    this.durationSec = const Value.absent(),
    required int createdAtMs,
    this.rowid = const Value.absent(),
  }) : bvid = Value(bvid),
       title = Value(title),
       createdAtMs = Value(createdAtMs);
  static Insertable<FavoriteItem> custom({
    Expression<String>? bvid,
    Expression<int>? cid,
    Expression<String>? title,
    Expression<String>? partTitle,
    Expression<String>? upName,
    Expression<String>? coverUrl,
    Expression<int>? durationSec,
    Expression<int>? createdAtMs,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (bvid != null) 'bvid': bvid,
      if (cid != null) 'cid': cid,
      if (title != null) 'title': title,
      if (partTitle != null) 'part_title': partTitle,
      if (upName != null) 'up_name': upName,
      if (coverUrl != null) 'cover_url': coverUrl,
      if (durationSec != null) 'duration_sec': durationSec,
      if (createdAtMs != null) 'created_at_ms': createdAtMs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  FavoriteItemsCompanion copyWith({
    Value<String>? bvid,
    Value<int?>? cid,
    Value<String>? title,
    Value<String?>? partTitle,
    Value<String?>? upName,
    Value<String?>? coverUrl,
    Value<int>? durationSec,
    Value<int>? createdAtMs,
    Value<int>? rowid,
  }) {
    return FavoriteItemsCompanion(
      bvid: bvid ?? this.bvid,
      cid: cid ?? this.cid,
      title: title ?? this.title,
      partTitle: partTitle ?? this.partTitle,
      upName: upName ?? this.upName,
      coverUrl: coverUrl ?? this.coverUrl,
      durationSec: durationSec ?? this.durationSec,
      createdAtMs: createdAtMs ?? this.createdAtMs,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (bvid.present) {
      map['bvid'] = Variable<String>(bvid.value);
    }
    if (cid.present) {
      map['cid'] = Variable<int>(cid.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (partTitle.present) {
      map['part_title'] = Variable<String>(partTitle.value);
    }
    if (upName.present) {
      map['up_name'] = Variable<String>(upName.value);
    }
    if (coverUrl.present) {
      map['cover_url'] = Variable<String>(coverUrl.value);
    }
    if (durationSec.present) {
      map['duration_sec'] = Variable<int>(durationSec.value);
    }
    if (createdAtMs.present) {
      map['created_at_ms'] = Variable<int>(createdAtMs.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('FavoriteItemsCompanion(')
          ..write('bvid: $bvid, ')
          ..write('cid: $cid, ')
          ..write('title: $title, ')
          ..write('partTitle: $partTitle, ')
          ..write('upName: $upName, ')
          ..write('coverUrl: $coverUrl, ')
          ..write('durationSec: $durationSec, ')
          ..write('createdAtMs: $createdAtMs, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $HistoryItemsTable extends HistoryItems
    with TableInfo<$HistoryItemsTable, HistoryItem> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $HistoryItemsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _bvidMeta = const VerificationMeta('bvid');
  @override
  late final GeneratedColumn<String> bvid = GeneratedColumn<String>(
    'bvid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _cidMeta = const VerificationMeta('cid');
  @override
  late final GeneratedColumn<int> cid = GeneratedColumn<int>(
    'cid',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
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
  static const VerificationMeta _partTitleMeta = const VerificationMeta(
    'partTitle',
  );
  @override
  late final GeneratedColumn<String> partTitle = GeneratedColumn<String>(
    'part_title',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _upNameMeta = const VerificationMeta('upName');
  @override
  late final GeneratedColumn<String> upName = GeneratedColumn<String>(
    'up_name',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _coverUrlMeta = const VerificationMeta(
    'coverUrl',
  );
  @override
  late final GeneratedColumn<String> coverUrl = GeneratedColumn<String>(
    'cover_url',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _durationSecMeta = const VerificationMeta(
    'durationSec',
  );
  @override
  late final GeneratedColumn<int> durationSec = GeneratedColumn<int>(
    'duration_sec',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _positionSecMeta = const VerificationMeta(
    'positionSec',
  );
  @override
  late final GeneratedColumn<int> positionSec = GeneratedColumn<int>(
    'position_sec',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _playedAtMsMeta = const VerificationMeta(
    'playedAtMs',
  );
  @override
  late final GeneratedColumn<int> playedAtMs = GeneratedColumn<int>(
    'played_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    bvid,
    cid,
    title,
    partTitle,
    upName,
    coverUrl,
    durationSec,
    positionSec,
    playedAtMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'history_items';
  @override
  VerificationContext validateIntegrity(
    Insertable<HistoryItem> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('bvid')) {
      context.handle(
        _bvidMeta,
        bvid.isAcceptableOrUnknown(data['bvid']!, _bvidMeta),
      );
    } else if (isInserting) {
      context.missing(_bvidMeta);
    }
    if (data.containsKey('cid')) {
      context.handle(
        _cidMeta,
        cid.isAcceptableOrUnknown(data['cid']!, _cidMeta),
      );
    } else if (isInserting) {
      context.missing(_cidMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('part_title')) {
      context.handle(
        _partTitleMeta,
        partTitle.isAcceptableOrUnknown(data['part_title']!, _partTitleMeta),
      );
    }
    if (data.containsKey('up_name')) {
      context.handle(
        _upNameMeta,
        upName.isAcceptableOrUnknown(data['up_name']!, _upNameMeta),
      );
    }
    if (data.containsKey('cover_url')) {
      context.handle(
        _coverUrlMeta,
        coverUrl.isAcceptableOrUnknown(data['cover_url']!, _coverUrlMeta),
      );
    }
    if (data.containsKey('duration_sec')) {
      context.handle(
        _durationSecMeta,
        durationSec.isAcceptableOrUnknown(
          data['duration_sec']!,
          _durationSecMeta,
        ),
      );
    }
    if (data.containsKey('position_sec')) {
      context.handle(
        _positionSecMeta,
        positionSec.isAcceptableOrUnknown(
          data['position_sec']!,
          _positionSecMeta,
        ),
      );
    }
    if (data.containsKey('played_at_ms')) {
      context.handle(
        _playedAtMsMeta,
        playedAtMs.isAcceptableOrUnknown(
          data['played_at_ms']!,
          _playedAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_playedAtMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {bvid, cid},
  ];
  @override
  HistoryItem map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return HistoryItem(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      bvid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}bvid'],
      )!,
      cid: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cid'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      partTitle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}part_title'],
      ),
      upName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}up_name'],
      ),
      coverUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cover_url'],
      ),
      durationSec: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}duration_sec'],
      )!,
      positionSec: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}position_sec'],
      )!,
      playedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}played_at_ms'],
      )!,
    );
  }

  @override
  $HistoryItemsTable createAlias(String alias) {
    return $HistoryItemsTable(attachedDatabase, alias);
  }
}

class HistoryItem extends DataClass implements Insertable<HistoryItem> {
  final int id;
  final String bvid;
  final int cid;
  final String title;
  final String? partTitle;
  final String? upName;
  final String? coverUrl;
  final int durationSec;

  /// 断点续播进度（秒）。
  final int positionSec;

  /// 最近播放时间（毫秒时间戳，列表按此倒序）。
  final int playedAtMs;
  const HistoryItem({
    required this.id,
    required this.bvid,
    required this.cid,
    required this.title,
    this.partTitle,
    this.upName,
    this.coverUrl,
    required this.durationSec,
    required this.positionSec,
    required this.playedAtMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['bvid'] = Variable<String>(bvid);
    map['cid'] = Variable<int>(cid);
    map['title'] = Variable<String>(title);
    if (!nullToAbsent || partTitle != null) {
      map['part_title'] = Variable<String>(partTitle);
    }
    if (!nullToAbsent || upName != null) {
      map['up_name'] = Variable<String>(upName);
    }
    if (!nullToAbsent || coverUrl != null) {
      map['cover_url'] = Variable<String>(coverUrl);
    }
    map['duration_sec'] = Variable<int>(durationSec);
    map['position_sec'] = Variable<int>(positionSec);
    map['played_at_ms'] = Variable<int>(playedAtMs);
    return map;
  }

  HistoryItemsCompanion toCompanion(bool nullToAbsent) {
    return HistoryItemsCompanion(
      id: Value(id),
      bvid: Value(bvid),
      cid: Value(cid),
      title: Value(title),
      partTitle: partTitle == null && nullToAbsent
          ? const Value.absent()
          : Value(partTitle),
      upName: upName == null && nullToAbsent
          ? const Value.absent()
          : Value(upName),
      coverUrl: coverUrl == null && nullToAbsent
          ? const Value.absent()
          : Value(coverUrl),
      durationSec: Value(durationSec),
      positionSec: Value(positionSec),
      playedAtMs: Value(playedAtMs),
    );
  }

  factory HistoryItem.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return HistoryItem(
      id: serializer.fromJson<int>(json['id']),
      bvid: serializer.fromJson<String>(json['bvid']),
      cid: serializer.fromJson<int>(json['cid']),
      title: serializer.fromJson<String>(json['title']),
      partTitle: serializer.fromJson<String?>(json['partTitle']),
      upName: serializer.fromJson<String?>(json['upName']),
      coverUrl: serializer.fromJson<String?>(json['coverUrl']),
      durationSec: serializer.fromJson<int>(json['durationSec']),
      positionSec: serializer.fromJson<int>(json['positionSec']),
      playedAtMs: serializer.fromJson<int>(json['playedAtMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'bvid': serializer.toJson<String>(bvid),
      'cid': serializer.toJson<int>(cid),
      'title': serializer.toJson<String>(title),
      'partTitle': serializer.toJson<String?>(partTitle),
      'upName': serializer.toJson<String?>(upName),
      'coverUrl': serializer.toJson<String?>(coverUrl),
      'durationSec': serializer.toJson<int>(durationSec),
      'positionSec': serializer.toJson<int>(positionSec),
      'playedAtMs': serializer.toJson<int>(playedAtMs),
    };
  }

  HistoryItem copyWith({
    int? id,
    String? bvid,
    int? cid,
    String? title,
    Value<String?> partTitle = const Value.absent(),
    Value<String?> upName = const Value.absent(),
    Value<String?> coverUrl = const Value.absent(),
    int? durationSec,
    int? positionSec,
    int? playedAtMs,
  }) => HistoryItem(
    id: id ?? this.id,
    bvid: bvid ?? this.bvid,
    cid: cid ?? this.cid,
    title: title ?? this.title,
    partTitle: partTitle.present ? partTitle.value : this.partTitle,
    upName: upName.present ? upName.value : this.upName,
    coverUrl: coverUrl.present ? coverUrl.value : this.coverUrl,
    durationSec: durationSec ?? this.durationSec,
    positionSec: positionSec ?? this.positionSec,
    playedAtMs: playedAtMs ?? this.playedAtMs,
  );
  HistoryItem copyWithCompanion(HistoryItemsCompanion data) {
    return HistoryItem(
      id: data.id.present ? data.id.value : this.id,
      bvid: data.bvid.present ? data.bvid.value : this.bvid,
      cid: data.cid.present ? data.cid.value : this.cid,
      title: data.title.present ? data.title.value : this.title,
      partTitle: data.partTitle.present ? data.partTitle.value : this.partTitle,
      upName: data.upName.present ? data.upName.value : this.upName,
      coverUrl: data.coverUrl.present ? data.coverUrl.value : this.coverUrl,
      durationSec: data.durationSec.present
          ? data.durationSec.value
          : this.durationSec,
      positionSec: data.positionSec.present
          ? data.positionSec.value
          : this.positionSec,
      playedAtMs: data.playedAtMs.present
          ? data.playedAtMs.value
          : this.playedAtMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('HistoryItem(')
          ..write('id: $id, ')
          ..write('bvid: $bvid, ')
          ..write('cid: $cid, ')
          ..write('title: $title, ')
          ..write('partTitle: $partTitle, ')
          ..write('upName: $upName, ')
          ..write('coverUrl: $coverUrl, ')
          ..write('durationSec: $durationSec, ')
          ..write('positionSec: $positionSec, ')
          ..write('playedAtMs: $playedAtMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    bvid,
    cid,
    title,
    partTitle,
    upName,
    coverUrl,
    durationSec,
    positionSec,
    playedAtMs,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HistoryItem &&
          other.id == this.id &&
          other.bvid == this.bvid &&
          other.cid == this.cid &&
          other.title == this.title &&
          other.partTitle == this.partTitle &&
          other.upName == this.upName &&
          other.coverUrl == this.coverUrl &&
          other.durationSec == this.durationSec &&
          other.positionSec == this.positionSec &&
          other.playedAtMs == this.playedAtMs);
}

class HistoryItemsCompanion extends UpdateCompanion<HistoryItem> {
  final Value<int> id;
  final Value<String> bvid;
  final Value<int> cid;
  final Value<String> title;
  final Value<String?> partTitle;
  final Value<String?> upName;
  final Value<String?> coverUrl;
  final Value<int> durationSec;
  final Value<int> positionSec;
  final Value<int> playedAtMs;
  const HistoryItemsCompanion({
    this.id = const Value.absent(),
    this.bvid = const Value.absent(),
    this.cid = const Value.absent(),
    this.title = const Value.absent(),
    this.partTitle = const Value.absent(),
    this.upName = const Value.absent(),
    this.coverUrl = const Value.absent(),
    this.durationSec = const Value.absent(),
    this.positionSec = const Value.absent(),
    this.playedAtMs = const Value.absent(),
  });
  HistoryItemsCompanion.insert({
    this.id = const Value.absent(),
    required String bvid,
    required int cid,
    required String title,
    this.partTitle = const Value.absent(),
    this.upName = const Value.absent(),
    this.coverUrl = const Value.absent(),
    this.durationSec = const Value.absent(),
    this.positionSec = const Value.absent(),
    required int playedAtMs,
  }) : bvid = Value(bvid),
       cid = Value(cid),
       title = Value(title),
       playedAtMs = Value(playedAtMs);
  static Insertable<HistoryItem> custom({
    Expression<int>? id,
    Expression<String>? bvid,
    Expression<int>? cid,
    Expression<String>? title,
    Expression<String>? partTitle,
    Expression<String>? upName,
    Expression<String>? coverUrl,
    Expression<int>? durationSec,
    Expression<int>? positionSec,
    Expression<int>? playedAtMs,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (bvid != null) 'bvid': bvid,
      if (cid != null) 'cid': cid,
      if (title != null) 'title': title,
      if (partTitle != null) 'part_title': partTitle,
      if (upName != null) 'up_name': upName,
      if (coverUrl != null) 'cover_url': coverUrl,
      if (durationSec != null) 'duration_sec': durationSec,
      if (positionSec != null) 'position_sec': positionSec,
      if (playedAtMs != null) 'played_at_ms': playedAtMs,
    });
  }

  HistoryItemsCompanion copyWith({
    Value<int>? id,
    Value<String>? bvid,
    Value<int>? cid,
    Value<String>? title,
    Value<String?>? partTitle,
    Value<String?>? upName,
    Value<String?>? coverUrl,
    Value<int>? durationSec,
    Value<int>? positionSec,
    Value<int>? playedAtMs,
  }) {
    return HistoryItemsCompanion(
      id: id ?? this.id,
      bvid: bvid ?? this.bvid,
      cid: cid ?? this.cid,
      title: title ?? this.title,
      partTitle: partTitle ?? this.partTitle,
      upName: upName ?? this.upName,
      coverUrl: coverUrl ?? this.coverUrl,
      durationSec: durationSec ?? this.durationSec,
      positionSec: positionSec ?? this.positionSec,
      playedAtMs: playedAtMs ?? this.playedAtMs,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (bvid.present) {
      map['bvid'] = Variable<String>(bvid.value);
    }
    if (cid.present) {
      map['cid'] = Variable<int>(cid.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (partTitle.present) {
      map['part_title'] = Variable<String>(partTitle.value);
    }
    if (upName.present) {
      map['up_name'] = Variable<String>(upName.value);
    }
    if (coverUrl.present) {
      map['cover_url'] = Variable<String>(coverUrl.value);
    }
    if (durationSec.present) {
      map['duration_sec'] = Variable<int>(durationSec.value);
    }
    if (positionSec.present) {
      map['position_sec'] = Variable<int>(positionSec.value);
    }
    if (playedAtMs.present) {
      map['played_at_ms'] = Variable<int>(playedAtMs.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('HistoryItemsCompanion(')
          ..write('id: $id, ')
          ..write('bvid: $bvid, ')
          ..write('cid: $cid, ')
          ..write('title: $title, ')
          ..write('partTitle: $partTitle, ')
          ..write('upName: $upName, ')
          ..write('coverUrl: $coverUrl, ')
          ..write('durationSec: $durationSec, ')
          ..write('positionSec: $positionSec, ')
          ..write('playedAtMs: $playedAtMs')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $FavoriteItemsTable favoriteItems = $FavoriteItemsTable(this);
  late final $HistoryItemsTable historyItems = $HistoryItemsTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    favoriteItems,
    historyItems,
  ];
}

typedef $$FavoriteItemsTableCreateCompanionBuilder =
    FavoriteItemsCompanion Function({
      required String bvid,
      Value<int?> cid,
      required String title,
      Value<String?> partTitle,
      Value<String?> upName,
      Value<String?> coverUrl,
      Value<int> durationSec,
      required int createdAtMs,
      Value<int> rowid,
    });
typedef $$FavoriteItemsTableUpdateCompanionBuilder =
    FavoriteItemsCompanion Function({
      Value<String> bvid,
      Value<int?> cid,
      Value<String> title,
      Value<String?> partTitle,
      Value<String?> upName,
      Value<String?> coverUrl,
      Value<int> durationSec,
      Value<int> createdAtMs,
      Value<int> rowid,
    });

class $$FavoriteItemsTableFilterComposer
    extends Composer<_$AppDatabase, $FavoriteItemsTable> {
  $$FavoriteItemsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get bvid => $composableBuilder(
    column: $table.bvid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get cid => $composableBuilder(
    column: $table.cid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get partTitle => $composableBuilder(
    column: $table.partTitle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get upName => $composableBuilder(
    column: $table.upName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get coverUrl => $composableBuilder(
    column: $table.coverUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get durationSec => $composableBuilder(
    column: $table.durationSec,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => ColumnFilters(column),
  );
}

class $$FavoriteItemsTableOrderingComposer
    extends Composer<_$AppDatabase, $FavoriteItemsTable> {
  $$FavoriteItemsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get bvid => $composableBuilder(
    column: $table.bvid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get cid => $composableBuilder(
    column: $table.cid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get partTitle => $composableBuilder(
    column: $table.partTitle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get upName => $composableBuilder(
    column: $table.upName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get coverUrl => $composableBuilder(
    column: $table.coverUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get durationSec => $composableBuilder(
    column: $table.durationSec,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$FavoriteItemsTableAnnotationComposer
    extends Composer<_$AppDatabase, $FavoriteItemsTable> {
  $$FavoriteItemsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get bvid =>
      $composableBuilder(column: $table.bvid, builder: (column) => column);

  GeneratedColumn<int> get cid =>
      $composableBuilder(column: $table.cid, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get partTitle =>
      $composableBuilder(column: $table.partTitle, builder: (column) => column);

  GeneratedColumn<String> get upName =>
      $composableBuilder(column: $table.upName, builder: (column) => column);

  GeneratedColumn<String> get coverUrl =>
      $composableBuilder(column: $table.coverUrl, builder: (column) => column);

  GeneratedColumn<int> get durationSec => $composableBuilder(
    column: $table.durationSec,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => column,
  );
}

class $$FavoriteItemsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $FavoriteItemsTable,
          FavoriteItem,
          $$FavoriteItemsTableFilterComposer,
          $$FavoriteItemsTableOrderingComposer,
          $$FavoriteItemsTableAnnotationComposer,
          $$FavoriteItemsTableCreateCompanionBuilder,
          $$FavoriteItemsTableUpdateCompanionBuilder,
          (
            FavoriteItem,
            BaseReferences<_$AppDatabase, $FavoriteItemsTable, FavoriteItem>,
          ),
          FavoriteItem,
          PrefetchHooks Function()
        > {
  $$FavoriteItemsTableTableManager(_$AppDatabase db, $FavoriteItemsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$FavoriteItemsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$FavoriteItemsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$FavoriteItemsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> bvid = const Value.absent(),
                Value<int?> cid = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String?> partTitle = const Value.absent(),
                Value<String?> upName = const Value.absent(),
                Value<String?> coverUrl = const Value.absent(),
                Value<int> durationSec = const Value.absent(),
                Value<int> createdAtMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => FavoriteItemsCompanion(
                bvid: bvid,
                cid: cid,
                title: title,
                partTitle: partTitle,
                upName: upName,
                coverUrl: coverUrl,
                durationSec: durationSec,
                createdAtMs: createdAtMs,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String bvid,
                Value<int?> cid = const Value.absent(),
                required String title,
                Value<String?> partTitle = const Value.absent(),
                Value<String?> upName = const Value.absent(),
                Value<String?> coverUrl = const Value.absent(),
                Value<int> durationSec = const Value.absent(),
                required int createdAtMs,
                Value<int> rowid = const Value.absent(),
              }) => FavoriteItemsCompanion.insert(
                bvid: bvid,
                cid: cid,
                title: title,
                partTitle: partTitle,
                upName: upName,
                coverUrl: coverUrl,
                durationSec: durationSec,
                createdAtMs: createdAtMs,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$FavoriteItemsTable, FavoriteItem>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $FavoriteItemsTable,
                    FavoriteItem
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$FavoriteItemsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $FavoriteItemsTable,
      FavoriteItem,
      $$FavoriteItemsTableFilterComposer,
      $$FavoriteItemsTableOrderingComposer,
      $$FavoriteItemsTableAnnotationComposer,
      $$FavoriteItemsTableCreateCompanionBuilder,
      $$FavoriteItemsTableUpdateCompanionBuilder,
      (
        FavoriteItem,
        BaseReferences<_$AppDatabase, $FavoriteItemsTable, FavoriteItem>,
      ),
      FavoriteItem,
      PrefetchHooks Function()
    >;
typedef $$HistoryItemsTableCreateCompanionBuilder =
    HistoryItemsCompanion Function({
      Value<int> id,
      required String bvid,
      required int cid,
      required String title,
      Value<String?> partTitle,
      Value<String?> upName,
      Value<String?> coverUrl,
      Value<int> durationSec,
      Value<int> positionSec,
      required int playedAtMs,
    });
typedef $$HistoryItemsTableUpdateCompanionBuilder =
    HistoryItemsCompanion Function({
      Value<int> id,
      Value<String> bvid,
      Value<int> cid,
      Value<String> title,
      Value<String?> partTitle,
      Value<String?> upName,
      Value<String?> coverUrl,
      Value<int> durationSec,
      Value<int> positionSec,
      Value<int> playedAtMs,
    });

class $$HistoryItemsTableFilterComposer
    extends Composer<_$AppDatabase, $HistoryItemsTable> {
  $$HistoryItemsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get bvid => $composableBuilder(
    column: $table.bvid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get cid => $composableBuilder(
    column: $table.cid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get partTitle => $composableBuilder(
    column: $table.partTitle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get upName => $composableBuilder(
    column: $table.upName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get coverUrl => $composableBuilder(
    column: $table.coverUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get durationSec => $composableBuilder(
    column: $table.durationSec,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get positionSec => $composableBuilder(
    column: $table.positionSec,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get playedAtMs => $composableBuilder(
    column: $table.playedAtMs,
    builder: (column) => ColumnFilters(column),
  );
}

class $$HistoryItemsTableOrderingComposer
    extends Composer<_$AppDatabase, $HistoryItemsTable> {
  $$HistoryItemsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get bvid => $composableBuilder(
    column: $table.bvid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get cid => $composableBuilder(
    column: $table.cid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get partTitle => $composableBuilder(
    column: $table.partTitle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get upName => $composableBuilder(
    column: $table.upName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get coverUrl => $composableBuilder(
    column: $table.coverUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get durationSec => $composableBuilder(
    column: $table.durationSec,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get positionSec => $composableBuilder(
    column: $table.positionSec,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get playedAtMs => $composableBuilder(
    column: $table.playedAtMs,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$HistoryItemsTableAnnotationComposer
    extends Composer<_$AppDatabase, $HistoryItemsTable> {
  $$HistoryItemsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get bvid =>
      $composableBuilder(column: $table.bvid, builder: (column) => column);

  GeneratedColumn<int> get cid =>
      $composableBuilder(column: $table.cid, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get partTitle =>
      $composableBuilder(column: $table.partTitle, builder: (column) => column);

  GeneratedColumn<String> get upName =>
      $composableBuilder(column: $table.upName, builder: (column) => column);

  GeneratedColumn<String> get coverUrl =>
      $composableBuilder(column: $table.coverUrl, builder: (column) => column);

  GeneratedColumn<int> get durationSec => $composableBuilder(
    column: $table.durationSec,
    builder: (column) => column,
  );

  GeneratedColumn<int> get positionSec => $composableBuilder(
    column: $table.positionSec,
    builder: (column) => column,
  );

  GeneratedColumn<int> get playedAtMs => $composableBuilder(
    column: $table.playedAtMs,
    builder: (column) => column,
  );
}

class $$HistoryItemsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $HistoryItemsTable,
          HistoryItem,
          $$HistoryItemsTableFilterComposer,
          $$HistoryItemsTableOrderingComposer,
          $$HistoryItemsTableAnnotationComposer,
          $$HistoryItemsTableCreateCompanionBuilder,
          $$HistoryItemsTableUpdateCompanionBuilder,
          (
            HistoryItem,
            BaseReferences<_$AppDatabase, $HistoryItemsTable, HistoryItem>,
          ),
          HistoryItem,
          PrefetchHooks Function()
        > {
  $$HistoryItemsTableTableManager(_$AppDatabase db, $HistoryItemsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$HistoryItemsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$HistoryItemsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$HistoryItemsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> bvid = const Value.absent(),
                Value<int> cid = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String?> partTitle = const Value.absent(),
                Value<String?> upName = const Value.absent(),
                Value<String?> coverUrl = const Value.absent(),
                Value<int> durationSec = const Value.absent(),
                Value<int> positionSec = const Value.absent(),
                Value<int> playedAtMs = const Value.absent(),
              }) => HistoryItemsCompanion(
                id: id,
                bvid: bvid,
                cid: cid,
                title: title,
                partTitle: partTitle,
                upName: upName,
                coverUrl: coverUrl,
                durationSec: durationSec,
                positionSec: positionSec,
                playedAtMs: playedAtMs,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String bvid,
                required int cid,
                required String title,
                Value<String?> partTitle = const Value.absent(),
                Value<String?> upName = const Value.absent(),
                Value<String?> coverUrl = const Value.absent(),
                Value<int> durationSec = const Value.absent(),
                Value<int> positionSec = const Value.absent(),
                required int playedAtMs,
              }) => HistoryItemsCompanion.insert(
                id: id,
                bvid: bvid,
                cid: cid,
                title: title,
                partTitle: partTitle,
                upName: upName,
                coverUrl: coverUrl,
                durationSec: durationSec,
                positionSec: positionSec,
                playedAtMs: playedAtMs,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$HistoryItemsTable, HistoryItem>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $HistoryItemsTable,
                    HistoryItem
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$HistoryItemsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $HistoryItemsTable,
      HistoryItem,
      $$HistoryItemsTableFilterComposer,
      $$HistoryItemsTableOrderingComposer,
      $$HistoryItemsTableAnnotationComposer,
      $$HistoryItemsTableCreateCompanionBuilder,
      $$HistoryItemsTableUpdateCompanionBuilder,
      (
        HistoryItem,
        BaseReferences<_$AppDatabase, $HistoryItemsTable, HistoryItem>,
      ),
      HistoryItem,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$FavoriteItemsTableTableManager get favoriteItems =>
      $$FavoriteItemsTableTableManager(_db, _db.favoriteItems);
  $$HistoryItemsTableTableManager get historyItems =>
      $$HistoryItemsTableTableManager(_db, _db.historyItems);
}
