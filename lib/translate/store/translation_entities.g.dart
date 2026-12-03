// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'translation_entities.dart';

// **************************************************************************
// IsarCollectionGenerator
// **************************************************************************

// coverage:ignore-file
// ignore_for_file: duplicate_ignore, non_constant_identifier_names, constant_identifier_names, invalid_use_of_protected_member, unnecessary_cast, prefer_const_constructors, lines_longer_than_80_chars, require_trailing_commas, inference_failure_on_function_invocation, unnecessary_parenthesis, unnecessary_raw_strings, unnecessary_null_checks, join_return_with_assignment, prefer_final_locals, avoid_js_rounded_ints, avoid_positional_boolean_parameters, always_specify_types

extension GetTranslationLayerEntityCollection on Isar {
  IsarCollection<TranslationLayerEntity> get translationLayerEntitys =>
      this.collection();
}

const TranslationLayerEntitySchema = CollectionSchema(
  name: r'TranslationLayerEntity',
  id: 6683076103492473880,
  properties: {
    r'gid': PropertySchema(id: 0, name: r'gid', type: IsarType.string),
    r'imageKey': PropertySchema(
      id: 1,
      name: r'imageKey',
      type: IsarType.string,
    ),
    r'payloadJson': PropertySchema(
      id: 2,
      name: r'payloadJson',
      type: IsarType.string,
    ),
    r'ser': PropertySchema(id: 3, name: r'ser', type: IsarType.long),
    r'updatedAtMs': PropertySchema(
      id: 4,
      name: r'updatedAtMs',
      type: IsarType.long,
    ),
  },

  estimateSize: _translationLayerEntityEstimateSize,
  serialize: _translationLayerEntitySerialize,
  deserialize: _translationLayerEntityDeserialize,
  deserializeProp: _translationLayerEntityDeserializeProp,
  idName: r'id',
  indexes: {
    r'imageKey': IndexSchema(
      id: 1812529417989219262,
      name: r'imageKey',
      unique: true,
      replace: true,
      properties: [
        IndexPropertySchema(
          name: r'imageKey',
          type: IndexType.hash,
          caseSensitive: true,
        ),
      ],
    ),
    r'gid': IndexSchema(
      id: -5769570954466121977,
      name: r'gid',
      unique: false,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'gid',
          type: IndexType.hash,
          caseSensitive: true,
        ),
      ],
    ),
    r'ser': IndexSchema(
      id: -633774112540732797,
      name: r'ser',
      unique: false,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'ser',
          type: IndexType.value,
          caseSensitive: false,
        ),
      ],
    ),
    r'updatedAtMs': IndexSchema(
      id: 2203618382568911480,
      name: r'updatedAtMs',
      unique: false,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'updatedAtMs',
          type: IndexType.value,
          caseSensitive: false,
        ),
      ],
    ),
  },
  links: {},
  embeddedSchemas: {},

  getId: _translationLayerEntityGetId,
  getLinks: _translationLayerEntityGetLinks,
  attach: _translationLayerEntityAttach,
  version: '3.3.0-dev.1',
);

int _translationLayerEntityEstimateSize(
  TranslationLayerEntity object,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  var bytesCount = offsets.last;
  bytesCount += 3 + object.gid.length * 3;
  bytesCount += 3 + object.imageKey.length * 3;
  bytesCount += 3 + object.payloadJson.length * 3;
  return bytesCount;
}

void _translationLayerEntitySerialize(
  TranslationLayerEntity object,
  IsarWriter writer,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  writer.writeString(offsets[0], object.gid);
  writer.writeString(offsets[1], object.imageKey);
  writer.writeString(offsets[2], object.payloadJson);
  writer.writeLong(offsets[3], object.ser);
  writer.writeLong(offsets[4], object.updatedAtMs);
}

TranslationLayerEntity _translationLayerEntityDeserialize(
  Id id,
  IsarReader reader,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  final object = TranslationLayerEntity(
    gid: reader.readString(offsets[0]),
    id: id,
    imageKey: reader.readString(offsets[1]),
    payloadJson: reader.readString(offsets[2]),
    ser: reader.readLong(offsets[3]),
    updatedAtMs: reader.readLong(offsets[4]),
  );
  return object;
}

P _translationLayerEntityDeserializeProp<P>(
  IsarReader reader,
  int propertyId,
  int offset,
  Map<Type, List<int>> allOffsets,
) {
  switch (propertyId) {
    case 0:
      return (reader.readString(offset)) as P;
    case 1:
      return (reader.readString(offset)) as P;
    case 2:
      return (reader.readString(offset)) as P;
    case 3:
      return (reader.readLong(offset)) as P;
    case 4:
      return (reader.readLong(offset)) as P;
    default:
      throw IsarError('Unknown property with id $propertyId');
  }
}

Id _translationLayerEntityGetId(TranslationLayerEntity object) {
  return object.id;
}

List<IsarLinkBase<dynamic>> _translationLayerEntityGetLinks(
  TranslationLayerEntity object,
) {
  return [];
}

void _translationLayerEntityAttach(
  IsarCollection<dynamic> col,
  Id id,
  TranslationLayerEntity object,
) {
  object.id = id;
}

extension TranslationLayerEntityByIndex
    on IsarCollection<TranslationLayerEntity> {
  Future<TranslationLayerEntity?> getByImageKey(String imageKey) {
    return getByIndex(r'imageKey', [imageKey]);
  }

  TranslationLayerEntity? getByImageKeySync(String imageKey) {
    return getByIndexSync(r'imageKey', [imageKey]);
  }

  Future<bool> deleteByImageKey(String imageKey) {
    return deleteByIndex(r'imageKey', [imageKey]);
  }

  bool deleteByImageKeySync(String imageKey) {
    return deleteByIndexSync(r'imageKey', [imageKey]);
  }

  Future<List<TranslationLayerEntity?>> getAllByImageKey(
    List<String> imageKeyValues,
  ) {
    final values = imageKeyValues.map((e) => [e]).toList();
    return getAllByIndex(r'imageKey', values);
  }

  List<TranslationLayerEntity?> getAllByImageKeySync(
    List<String> imageKeyValues,
  ) {
    final values = imageKeyValues.map((e) => [e]).toList();
    return getAllByIndexSync(r'imageKey', values);
  }

  Future<int> deleteAllByImageKey(List<String> imageKeyValues) {
    final values = imageKeyValues.map((e) => [e]).toList();
    return deleteAllByIndex(r'imageKey', values);
  }

  int deleteAllByImageKeySync(List<String> imageKeyValues) {
    final values = imageKeyValues.map((e) => [e]).toList();
    return deleteAllByIndexSync(r'imageKey', values);
  }

  Future<Id> putByImageKey(TranslationLayerEntity object) {
    return putByIndex(r'imageKey', object);
  }

  Id putByImageKeySync(TranslationLayerEntity object, {bool saveLinks = true}) {
    return putByIndexSync(r'imageKey', object, saveLinks: saveLinks);
  }

  Future<List<Id>> putAllByImageKey(List<TranslationLayerEntity> objects) {
    return putAllByIndex(r'imageKey', objects);
  }

  List<Id> putAllByImageKeySync(
    List<TranslationLayerEntity> objects, {
    bool saveLinks = true,
  }) {
    return putAllByIndexSync(r'imageKey', objects, saveLinks: saveLinks);
  }
}

extension TranslationLayerEntityQueryWhereSort
    on QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QWhere> {
  QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QAfterWhere>
  anyId() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(const IdWhereClause.any());
    });
  }

  QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QAfterWhere>
  anySer() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        const IndexWhereClause.any(indexName: r'ser'),
      );
    });
  }

  QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QAfterWhere>
  anyUpdatedAtMs() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        const IndexWhereClause.any(indexName: r'updatedAtMs'),
      );
    });
  }
}

extension TranslationLayerEntityQueryWhere
    on
        QueryBuilder<
          TranslationLayerEntity,
          TranslationLayerEntity,
          QWhereClause
        > {
  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterWhereClause
  >
  idEqualTo(Id id) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(IdWhereClause.between(lower: id, upper: id));
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterWhereClause
  >
  idNotEqualTo(Id id) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            )
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            );
      } else {
        return query
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            )
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            );
      }
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterWhereClause
  >
  idGreaterThan(Id id, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.greaterThan(lower: id, includeLower: include),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterWhereClause
  >
  idLessThan(Id id, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.lessThan(upper: id, includeUpper: include),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterWhereClause
  >
  idBetween(
    Id lowerId,
    Id upperId, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.between(
          lower: lowerId,
          includeLower: includeLower,
          upper: upperId,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterWhereClause
  >
  imageKeyEqualTo(String imageKey) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(indexName: r'imageKey', value: [imageKey]),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterWhereClause
  >
  imageKeyNotEqualTo(String imageKey) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'imageKey',
                lower: [],
                upper: [imageKey],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'imageKey',
                lower: [imageKey],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'imageKey',
                lower: [imageKey],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'imageKey',
                lower: [],
                upper: [imageKey],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterWhereClause
  >
  gidEqualTo(String gid) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(indexName: r'gid', value: [gid]),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterWhereClause
  >
  gidNotEqualTo(String gid) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'gid',
                lower: [],
                upper: [gid],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'gid',
                lower: [gid],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'gid',
                lower: [gid],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'gid',
                lower: [],
                upper: [gid],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterWhereClause
  >
  serEqualTo(int ser) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(indexName: r'ser', value: [ser]),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterWhereClause
  >
  serNotEqualTo(int ser) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'ser',
                lower: [],
                upper: [ser],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'ser',
                lower: [ser],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'ser',
                lower: [ser],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'ser',
                lower: [],
                upper: [ser],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterWhereClause
  >
  serGreaterThan(int ser, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'ser',
          lower: [ser],
          includeLower: include,
          upper: [],
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterWhereClause
  >
  serLessThan(int ser, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'ser',
          lower: [],
          upper: [ser],
          includeUpper: include,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterWhereClause
  >
  serBetween(
    int lowerSer,
    int upperSer, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'ser',
          lower: [lowerSer],
          includeLower: includeLower,
          upper: [upperSer],
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterWhereClause
  >
  updatedAtMsEqualTo(int updatedAtMs) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(
          indexName: r'updatedAtMs',
          value: [updatedAtMs],
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterWhereClause
  >
  updatedAtMsNotEqualTo(int updatedAtMs) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'updatedAtMs',
                lower: [],
                upper: [updatedAtMs],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'updatedAtMs',
                lower: [updatedAtMs],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'updatedAtMs',
                lower: [updatedAtMs],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'updatedAtMs',
                lower: [],
                upper: [updatedAtMs],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterWhereClause
  >
  updatedAtMsGreaterThan(int updatedAtMs, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'updatedAtMs',
          lower: [updatedAtMs],
          includeLower: include,
          upper: [],
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterWhereClause
  >
  updatedAtMsLessThan(int updatedAtMs, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'updatedAtMs',
          lower: [],
          upper: [updatedAtMs],
          includeUpper: include,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterWhereClause
  >
  updatedAtMsBetween(
    int lowerUpdatedAtMs,
    int upperUpdatedAtMs, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'updatedAtMs',
          lower: [lowerUpdatedAtMs],
          includeLower: includeLower,
          upper: [upperUpdatedAtMs],
          includeUpper: includeUpper,
        ),
      );
    });
  }
}

extension TranslationLayerEntityQueryFilter
    on
        QueryBuilder<
          TranslationLayerEntity,
          TranslationLayerEntity,
          QFilterCondition
        > {
  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  gidEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'gid',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  gidGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'gid',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  gidLessThan(String value, {bool include = false, bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'gid',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  gidBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'gid',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  gidStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'gid',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  gidEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'gid',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  gidContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'gid',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  gidMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'gid',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  gidIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'gid', value: ''),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  gidIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'gid', value: ''),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  idEqualTo(Id value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'id', value: value),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  idGreaterThan(Id value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  idLessThan(Id value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  idBetween(
    Id lower,
    Id upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'id',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  imageKeyEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'imageKey',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  imageKeyGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'imageKey',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  imageKeyLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'imageKey',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  imageKeyBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'imageKey',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  imageKeyStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'imageKey',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  imageKeyEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'imageKey',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  imageKeyContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'imageKey',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  imageKeyMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'imageKey',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  imageKeyIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'imageKey', value: ''),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  imageKeyIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'imageKey', value: ''),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  payloadJsonEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'payloadJson',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  payloadJsonGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'payloadJson',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  payloadJsonLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'payloadJson',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  payloadJsonBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'payloadJson',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  payloadJsonStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'payloadJson',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  payloadJsonEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'payloadJson',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  payloadJsonContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'payloadJson',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  payloadJsonMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'payloadJson',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  payloadJsonIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'payloadJson', value: ''),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  payloadJsonIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'payloadJson', value: ''),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  serEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'ser', value: value),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  serGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'ser',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  serLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'ser',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  serBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'ser',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  updatedAtMsEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'updatedAtMs', value: value),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  updatedAtMsGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'updatedAtMs',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  updatedAtMsLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'updatedAtMs',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<
    TranslationLayerEntity,
    TranslationLayerEntity,
    QAfterFilterCondition
  >
  updatedAtMsBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'updatedAtMs',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }
}

extension TranslationLayerEntityQueryObject
    on
        QueryBuilder<
          TranslationLayerEntity,
          TranslationLayerEntity,
          QFilterCondition
        > {}

extension TranslationLayerEntityQueryLinks
    on
        QueryBuilder<
          TranslationLayerEntity,
          TranslationLayerEntity,
          QFilterCondition
        > {}

extension TranslationLayerEntityQuerySortBy
    on QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QSortBy> {
  QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QAfterSortBy>
  sortByGid() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'gid', Sort.asc);
    });
  }

  QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QAfterSortBy>
  sortByGidDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'gid', Sort.desc);
    });
  }

  QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QAfterSortBy>
  sortByImageKey() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'imageKey', Sort.asc);
    });
  }

  QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QAfterSortBy>
  sortByImageKeyDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'imageKey', Sort.desc);
    });
  }

  QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QAfterSortBy>
  sortByPayloadJson() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'payloadJson', Sort.asc);
    });
  }

  QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QAfterSortBy>
  sortByPayloadJsonDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'payloadJson', Sort.desc);
    });
  }

  QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QAfterSortBy>
  sortBySer() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'ser', Sort.asc);
    });
  }

  QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QAfterSortBy>
  sortBySerDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'ser', Sort.desc);
    });
  }

  QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QAfterSortBy>
  sortByUpdatedAtMs() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'updatedAtMs', Sort.asc);
    });
  }

  QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QAfterSortBy>
  sortByUpdatedAtMsDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'updatedAtMs', Sort.desc);
    });
  }
}

extension TranslationLayerEntityQuerySortThenBy
    on
        QueryBuilder<
          TranslationLayerEntity,
          TranslationLayerEntity,
          QSortThenBy
        > {
  QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QAfterSortBy>
  thenByGid() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'gid', Sort.asc);
    });
  }

  QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QAfterSortBy>
  thenByGidDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'gid', Sort.desc);
    });
  }

  QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QAfterSortBy>
  thenById() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.asc);
    });
  }

  QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QAfterSortBy>
  thenByIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.desc);
    });
  }

  QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QAfterSortBy>
  thenByImageKey() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'imageKey', Sort.asc);
    });
  }

  QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QAfterSortBy>
  thenByImageKeyDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'imageKey', Sort.desc);
    });
  }

  QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QAfterSortBy>
  thenByPayloadJson() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'payloadJson', Sort.asc);
    });
  }

  QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QAfterSortBy>
  thenByPayloadJsonDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'payloadJson', Sort.desc);
    });
  }

  QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QAfterSortBy>
  thenBySer() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'ser', Sort.asc);
    });
  }

  QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QAfterSortBy>
  thenBySerDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'ser', Sort.desc);
    });
  }

  QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QAfterSortBy>
  thenByUpdatedAtMs() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'updatedAtMs', Sort.asc);
    });
  }

  QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QAfterSortBy>
  thenByUpdatedAtMsDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'updatedAtMs', Sort.desc);
    });
  }
}

extension TranslationLayerEntityQueryWhereDistinct
    on QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QDistinct> {
  QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QDistinct>
  distinctByGid({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'gid', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QDistinct>
  distinctByImageKey({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'imageKey', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QDistinct>
  distinctByPayloadJson({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'payloadJson', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QDistinct>
  distinctBySer() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'ser');
    });
  }

  QueryBuilder<TranslationLayerEntity, TranslationLayerEntity, QDistinct>
  distinctByUpdatedAtMs() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'updatedAtMs');
    });
  }
}

extension TranslationLayerEntityQueryProperty
    on
        QueryBuilder<
          TranslationLayerEntity,
          TranslationLayerEntity,
          QQueryProperty
        > {
  QueryBuilder<TranslationLayerEntity, int, QQueryOperations> idProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'id');
    });
  }

  QueryBuilder<TranslationLayerEntity, String, QQueryOperations> gidProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'gid');
    });
  }

  QueryBuilder<TranslationLayerEntity, String, QQueryOperations>
  imageKeyProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'imageKey');
    });
  }

  QueryBuilder<TranslationLayerEntity, String, QQueryOperations>
  payloadJsonProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'payloadJson');
    });
  }

  QueryBuilder<TranslationLayerEntity, int, QQueryOperations> serProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'ser');
    });
  }

  QueryBuilder<TranslationLayerEntity, int, QQueryOperations>
  updatedAtMsProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'updatedAtMs');
    });
  }
}

// coverage:ignore-file
// ignore_for_file: duplicate_ignore, non_constant_identifier_names, constant_identifier_names, invalid_use_of_protected_member, unnecessary_cast, prefer_const_constructors, lines_longer_than_80_chars, require_trailing_commas, inference_failure_on_function_invocation, unnecessary_parenthesis, unnecessary_raw_strings, unnecessary_null_checks, join_return_with_assignment, prefer_final_locals, avoid_js_rounded_ints, avoid_positional_boolean_parameters, always_specify_types

extension GetGalleryTranslatePrefEntityCollection on Isar {
  IsarCollection<GalleryTranslatePrefEntity> get galleryTranslatePrefEntitys =>
      this.collection();
}

const GalleryTranslatePrefEntitySchema = CollectionSchema(
  name: r'GalleryTranslatePrefEntity',
  id: 4733845787970715150,
  properties: {
    r'enabled': PropertySchema(id: 0, name: r'enabled', type: IsarType.bool),
    r'gid': PropertySchema(id: 1, name: r'gid', type: IsarType.string),
    r'sourceId': PropertySchema(
      id: 2,
      name: r'sourceId',
      type: IsarType.string,
    ),
    r'updatedAtMs': PropertySchema(
      id: 3,
      name: r'updatedAtMs',
      type: IsarType.long,
    ),
  },

  estimateSize: _galleryTranslatePrefEntityEstimateSize,
  serialize: _galleryTranslatePrefEntitySerialize,
  deserialize: _galleryTranslatePrefEntityDeserialize,
  deserializeProp: _galleryTranslatePrefEntityDeserializeProp,
  idName: r'id',
  indexes: {
    r'gid': IndexSchema(
      id: -5769570954466121977,
      name: r'gid',
      unique: true,
      replace: true,
      properties: [
        IndexPropertySchema(
          name: r'gid',
          type: IndexType.hash,
          caseSensitive: true,
        ),
      ],
    ),
    r'updatedAtMs': IndexSchema(
      id: 2203618382568911480,
      name: r'updatedAtMs',
      unique: false,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'updatedAtMs',
          type: IndexType.value,
          caseSensitive: false,
        ),
      ],
    ),
  },
  links: {},
  embeddedSchemas: {},

  getId: _galleryTranslatePrefEntityGetId,
  getLinks: _galleryTranslatePrefEntityGetLinks,
  attach: _galleryTranslatePrefEntityAttach,
  version: '3.3.0-dev.1',
);

int _galleryTranslatePrefEntityEstimateSize(
  GalleryTranslatePrefEntity object,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  var bytesCount = offsets.last;
  bytesCount += 3 + object.gid.length * 3;
  {
    final value = object.sourceId;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  return bytesCount;
}

void _galleryTranslatePrefEntitySerialize(
  GalleryTranslatePrefEntity object,
  IsarWriter writer,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  writer.writeBool(offsets[0], object.enabled);
  writer.writeString(offsets[1], object.gid);
  writer.writeString(offsets[2], object.sourceId);
  writer.writeLong(offsets[3], object.updatedAtMs);
}

GalleryTranslatePrefEntity _galleryTranslatePrefEntityDeserialize(
  Id id,
  IsarReader reader,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  final object = GalleryTranslatePrefEntity(
    enabled: reader.readBoolOrNull(offsets[0]),
    gid: reader.readString(offsets[1]),
    id: id,
    sourceId: reader.readStringOrNull(offsets[2]),
    updatedAtMs: reader.readLong(offsets[3]),
  );
  return object;
}

P _galleryTranslatePrefEntityDeserializeProp<P>(
  IsarReader reader,
  int propertyId,
  int offset,
  Map<Type, List<int>> allOffsets,
) {
  switch (propertyId) {
    case 0:
      return (reader.readBoolOrNull(offset)) as P;
    case 1:
      return (reader.readString(offset)) as P;
    case 2:
      return (reader.readStringOrNull(offset)) as P;
    case 3:
      return (reader.readLong(offset)) as P;
    default:
      throw IsarError('Unknown property with id $propertyId');
  }
}

Id _galleryTranslatePrefEntityGetId(GalleryTranslatePrefEntity object) {
  return object.id;
}

List<IsarLinkBase<dynamic>> _galleryTranslatePrefEntityGetLinks(
  GalleryTranslatePrefEntity object,
) {
  return [];
}

void _galleryTranslatePrefEntityAttach(
  IsarCollection<dynamic> col,
  Id id,
  GalleryTranslatePrefEntity object,
) {
  object.id = id;
}

extension GalleryTranslatePrefEntityByIndex
    on IsarCollection<GalleryTranslatePrefEntity> {
  Future<GalleryTranslatePrefEntity?> getByGid(String gid) {
    return getByIndex(r'gid', [gid]);
  }

  GalleryTranslatePrefEntity? getByGidSync(String gid) {
    return getByIndexSync(r'gid', [gid]);
  }

  Future<bool> deleteByGid(String gid) {
    return deleteByIndex(r'gid', [gid]);
  }

  bool deleteByGidSync(String gid) {
    return deleteByIndexSync(r'gid', [gid]);
  }

  Future<List<GalleryTranslatePrefEntity?>> getAllByGid(
    List<String> gidValues,
  ) {
    final values = gidValues.map((e) => [e]).toList();
    return getAllByIndex(r'gid', values);
  }

  List<GalleryTranslatePrefEntity?> getAllByGidSync(List<String> gidValues) {
    final values = gidValues.map((e) => [e]).toList();
    return getAllByIndexSync(r'gid', values);
  }

  Future<int> deleteAllByGid(List<String> gidValues) {
    final values = gidValues.map((e) => [e]).toList();
    return deleteAllByIndex(r'gid', values);
  }

  int deleteAllByGidSync(List<String> gidValues) {
    final values = gidValues.map((e) => [e]).toList();
    return deleteAllByIndexSync(r'gid', values);
  }

  Future<Id> putByGid(GalleryTranslatePrefEntity object) {
    return putByIndex(r'gid', object);
  }

  Id putByGidSync(GalleryTranslatePrefEntity object, {bool saveLinks = true}) {
    return putByIndexSync(r'gid', object, saveLinks: saveLinks);
  }

  Future<List<Id>> putAllByGid(List<GalleryTranslatePrefEntity> objects) {
    return putAllByIndex(r'gid', objects);
  }

  List<Id> putAllByGidSync(
    List<GalleryTranslatePrefEntity> objects, {
    bool saveLinks = true,
  }) {
    return putAllByIndexSync(r'gid', objects, saveLinks: saveLinks);
  }
}

extension GalleryTranslatePrefEntityQueryWhereSort
    on
        QueryBuilder<
          GalleryTranslatePrefEntity,
          GalleryTranslatePrefEntity,
          QWhere
        > {
  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterWhere
  >
  anyId() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(const IdWhereClause.any());
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterWhere
  >
  anyUpdatedAtMs() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        const IndexWhereClause.any(indexName: r'updatedAtMs'),
      );
    });
  }
}

extension GalleryTranslatePrefEntityQueryWhere
    on
        QueryBuilder<
          GalleryTranslatePrefEntity,
          GalleryTranslatePrefEntity,
          QWhereClause
        > {
  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterWhereClause
  >
  idEqualTo(Id id) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(IdWhereClause.between(lower: id, upper: id));
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterWhereClause
  >
  idNotEqualTo(Id id) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            )
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            );
      } else {
        return query
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            )
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            );
      }
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterWhereClause
  >
  idGreaterThan(Id id, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.greaterThan(lower: id, includeLower: include),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterWhereClause
  >
  idLessThan(Id id, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.lessThan(upper: id, includeUpper: include),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterWhereClause
  >
  idBetween(
    Id lowerId,
    Id upperId, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.between(
          lower: lowerId,
          includeLower: includeLower,
          upper: upperId,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterWhereClause
  >
  gidEqualTo(String gid) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(indexName: r'gid', value: [gid]),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterWhereClause
  >
  gidNotEqualTo(String gid) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'gid',
                lower: [],
                upper: [gid],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'gid',
                lower: [gid],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'gid',
                lower: [gid],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'gid',
                lower: [],
                upper: [gid],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterWhereClause
  >
  updatedAtMsEqualTo(int updatedAtMs) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(
          indexName: r'updatedAtMs',
          value: [updatedAtMs],
        ),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterWhereClause
  >
  updatedAtMsNotEqualTo(int updatedAtMs) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'updatedAtMs',
                lower: [],
                upper: [updatedAtMs],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'updatedAtMs',
                lower: [updatedAtMs],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'updatedAtMs',
                lower: [updatedAtMs],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'updatedAtMs',
                lower: [],
                upper: [updatedAtMs],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterWhereClause
  >
  updatedAtMsGreaterThan(int updatedAtMs, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'updatedAtMs',
          lower: [updatedAtMs],
          includeLower: include,
          upper: [],
        ),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterWhereClause
  >
  updatedAtMsLessThan(int updatedAtMs, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'updatedAtMs',
          lower: [],
          upper: [updatedAtMs],
          includeUpper: include,
        ),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterWhereClause
  >
  updatedAtMsBetween(
    int lowerUpdatedAtMs,
    int upperUpdatedAtMs, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'updatedAtMs',
          lower: [lowerUpdatedAtMs],
          includeLower: includeLower,
          upper: [upperUpdatedAtMs],
          includeUpper: includeUpper,
        ),
      );
    });
  }
}

extension GalleryTranslatePrefEntityQueryFilter
    on
        QueryBuilder<
          GalleryTranslatePrefEntity,
          GalleryTranslatePrefEntity,
          QFilterCondition
        > {
  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  enabledIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'enabled'),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  enabledIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'enabled'),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  enabledEqualTo(bool? value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'enabled', value: value),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  gidEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'gid',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  gidGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'gid',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  gidLessThan(String value, {bool include = false, bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'gid',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  gidBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'gid',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  gidStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'gid',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  gidEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'gid',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  gidContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'gid',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  gidMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'gid',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  gidIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'gid', value: ''),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  gidIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'gid', value: ''),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  idEqualTo(Id value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'id', value: value),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  idGreaterThan(Id value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  idLessThan(Id value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  idBetween(
    Id lower,
    Id upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'id',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  sourceIdIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'sourceId'),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  sourceIdIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'sourceId'),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  sourceIdEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'sourceId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  sourceIdGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'sourceId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  sourceIdLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'sourceId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  sourceIdBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'sourceId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  sourceIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'sourceId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  sourceIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'sourceId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  sourceIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'sourceId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  sourceIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'sourceId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  sourceIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'sourceId', value: ''),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  sourceIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'sourceId', value: ''),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  updatedAtMsEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'updatedAtMs', value: value),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  updatedAtMsGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'updatedAtMs',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  updatedAtMsLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'updatedAtMs',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterFilterCondition
  >
  updatedAtMsBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'updatedAtMs',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }
}

extension GalleryTranslatePrefEntityQueryObject
    on
        QueryBuilder<
          GalleryTranslatePrefEntity,
          GalleryTranslatePrefEntity,
          QFilterCondition
        > {}

extension GalleryTranslatePrefEntityQueryLinks
    on
        QueryBuilder<
          GalleryTranslatePrefEntity,
          GalleryTranslatePrefEntity,
          QFilterCondition
        > {}

extension GalleryTranslatePrefEntityQuerySortBy
    on
        QueryBuilder<
          GalleryTranslatePrefEntity,
          GalleryTranslatePrefEntity,
          QSortBy
        > {
  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterSortBy
  >
  sortByEnabled() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'enabled', Sort.asc);
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterSortBy
  >
  sortByEnabledDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'enabled', Sort.desc);
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterSortBy
  >
  sortByGid() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'gid', Sort.asc);
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterSortBy
  >
  sortByGidDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'gid', Sort.desc);
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterSortBy
  >
  sortBySourceId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'sourceId', Sort.asc);
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterSortBy
  >
  sortBySourceIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'sourceId', Sort.desc);
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterSortBy
  >
  sortByUpdatedAtMs() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'updatedAtMs', Sort.asc);
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterSortBy
  >
  sortByUpdatedAtMsDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'updatedAtMs', Sort.desc);
    });
  }
}

extension GalleryTranslatePrefEntityQuerySortThenBy
    on
        QueryBuilder<
          GalleryTranslatePrefEntity,
          GalleryTranslatePrefEntity,
          QSortThenBy
        > {
  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterSortBy
  >
  thenByEnabled() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'enabled', Sort.asc);
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterSortBy
  >
  thenByEnabledDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'enabled', Sort.desc);
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterSortBy
  >
  thenByGid() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'gid', Sort.asc);
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterSortBy
  >
  thenByGidDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'gid', Sort.desc);
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterSortBy
  >
  thenById() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.asc);
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterSortBy
  >
  thenByIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.desc);
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterSortBy
  >
  thenBySourceId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'sourceId', Sort.asc);
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterSortBy
  >
  thenBySourceIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'sourceId', Sort.desc);
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterSortBy
  >
  thenByUpdatedAtMs() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'updatedAtMs', Sort.asc);
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QAfterSortBy
  >
  thenByUpdatedAtMsDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'updatedAtMs', Sort.desc);
    });
  }
}

extension GalleryTranslatePrefEntityQueryWhereDistinct
    on
        QueryBuilder<
          GalleryTranslatePrefEntity,
          GalleryTranslatePrefEntity,
          QDistinct
        > {
  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QDistinct
  >
  distinctByEnabled() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'enabled');
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QDistinct
  >
  distinctByGid({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'gid', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QDistinct
  >
  distinctBySourceId({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'sourceId', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<
    GalleryTranslatePrefEntity,
    GalleryTranslatePrefEntity,
    QDistinct
  >
  distinctByUpdatedAtMs() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'updatedAtMs');
    });
  }
}

extension GalleryTranslatePrefEntityQueryProperty
    on
        QueryBuilder<
          GalleryTranslatePrefEntity,
          GalleryTranslatePrefEntity,
          QQueryProperty
        > {
  QueryBuilder<GalleryTranslatePrefEntity, int, QQueryOperations> idProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'id');
    });
  }

  QueryBuilder<GalleryTranslatePrefEntity, bool?, QQueryOperations>
  enabledProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'enabled');
    });
  }

  QueryBuilder<GalleryTranslatePrefEntity, String, QQueryOperations>
  gidProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'gid');
    });
  }

  QueryBuilder<GalleryTranslatePrefEntity, String?, QQueryOperations>
  sourceIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'sourceId');
    });
  }

  QueryBuilder<GalleryTranslatePrefEntity, int, QQueryOperations>
  updatedAtMsProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'updatedAtMs');
    });
  }
}
