// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'annual_report_entities.dart';

// **************************************************************************
// IsarCollectionGenerator
// **************************************************************************

// coverage:ignore-file
// ignore_for_file: duplicate_ignore, non_constant_identifier_names, constant_identifier_names, invalid_use_of_protected_member, unnecessary_cast, prefer_const_constructors, lines_longer_than_80_chars, require_trailing_commas, inference_failure_on_function_invocation, unnecessary_parenthesis, unnecessary_raw_strings, unnecessary_null_checks, join_return_with_assignment, prefer_final_locals, avoid_js_rounded_ints, avoid_positional_boolean_parameters, always_specify_types

extension GetCloudFavoriteRecordCollection on Isar {
  IsarCollection<CloudFavoriteRecord> get cloudFavoriteRecords =>
      this.collection();
}

const CloudFavoriteRecordSchema = CollectionSchema(
  name: r'CloudFavoriteRecord',
  id: 6021341813900398976,
  properties: {
    r'category': PropertySchema(
      id: 0,
      name: r'category',
      type: IsarType.string,
    ),
    r'favNote': PropertySchema(id: 1, name: r'favNote', type: IsarType.string),
    r'favTime': PropertySchema(id: 2, name: r'favTime', type: IsarType.long),
    r'favTitle': PropertySchema(
      id: 3,
      name: r'favTitle',
      type: IsarType.string,
    ),
    r'favcat': PropertySchema(id: 4, name: r'favcat', type: IsarType.string),
    r'filecount': PropertySchema(
      id: 5,
      name: r'filecount',
      type: IsarType.long,
    ),
    r'gid': PropertySchema(id: 6, name: r'gid', type: IsarType.string),
    r'imgUrl': PropertySchema(id: 7, name: r'imgUrl', type: IsarType.string),
    r'memberId': PropertySchema(
      id: 8,
      name: r'memberId',
      type: IsarType.string,
    ),
    r'postTime': PropertySchema(
      id: 9,
      name: r'postTime',
      type: IsarType.string,
    ),
    r'rating': PropertySchema(id: 10, name: r'rating', type: IsarType.double),
    r'simpleTagsJson': PropertySchema(
      id: 11,
      name: r'simpleTagsJson',
      type: IsarType.string,
    ),
    r'syncedAt': PropertySchema(id: 12, name: r'syncedAt', type: IsarType.long),
    r'title': PropertySchema(id: 13, name: r'title', type: IsarType.string),
    r'token': PropertySchema(id: 14, name: r'token', type: IsarType.string),
  },

  estimateSize: _cloudFavoriteRecordEstimateSize,
  serialize: _cloudFavoriteRecordSerialize,
  deserialize: _cloudFavoriteRecordDeserialize,
  deserializeProp: _cloudFavoriteRecordDeserializeProp,
  idName: r'id',
  indexes: {
    r'memberId_gid': IndexSchema(
      id: -4216753749865244394,
      name: r'memberId_gid',
      unique: true,
      replace: true,
      properties: [
        IndexPropertySchema(
          name: r'memberId',
          type: IndexType.hash,
          caseSensitive: true,
        ),
        IndexPropertySchema(
          name: r'gid',
          type: IndexType.hash,
          caseSensitive: true,
        ),
      ],
    ),
    r'memberId_favTime': IndexSchema(
      id: -4787430745977144431,
      name: r'memberId_favTime',
      unique: false,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'memberId',
          type: IndexType.hash,
          caseSensitive: true,
        ),
        IndexPropertySchema(
          name: r'favTime',
          type: IndexType.value,
          caseSensitive: false,
        ),
      ],
    ),
    r'favTime': IndexSchema(
      id: -2030201616029995849,
      name: r'favTime',
      unique: false,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'favTime',
          type: IndexType.value,
          caseSensitive: false,
        ),
      ],
    ),
  },
  links: {},
  embeddedSchemas: {},

  getId: _cloudFavoriteRecordGetId,
  getLinks: _cloudFavoriteRecordGetLinks,
  attach: _cloudFavoriteRecordAttach,
  version: '3.3.0-dev.1',
);

int _cloudFavoriteRecordEstimateSize(
  CloudFavoriteRecord object,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  var bytesCount = offsets.last;
  bytesCount += 3 + object.category.length * 3;
  {
    final value = object.favNote;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  bytesCount += 3 + object.favTitle.length * 3;
  bytesCount += 3 + object.favcat.length * 3;
  bytesCount += 3 + object.gid.length * 3;
  bytesCount += 3 + object.imgUrl.length * 3;
  bytesCount += 3 + object.memberId.length * 3;
  {
    final value = object.postTime;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  bytesCount += 3 + object.simpleTagsJson.length * 3;
  bytesCount += 3 + object.title.length * 3;
  bytesCount += 3 + object.token.length * 3;
  return bytesCount;
}

void _cloudFavoriteRecordSerialize(
  CloudFavoriteRecord object,
  IsarWriter writer,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  writer.writeString(offsets[0], object.category);
  writer.writeString(offsets[1], object.favNote);
  writer.writeLong(offsets[2], object.favTime);
  writer.writeString(offsets[3], object.favTitle);
  writer.writeString(offsets[4], object.favcat);
  writer.writeLong(offsets[5], object.filecount);
  writer.writeString(offsets[6], object.gid);
  writer.writeString(offsets[7], object.imgUrl);
  writer.writeString(offsets[8], object.memberId);
  writer.writeString(offsets[9], object.postTime);
  writer.writeDouble(offsets[10], object.rating);
  writer.writeString(offsets[11], object.simpleTagsJson);
  writer.writeLong(offsets[12], object.syncedAt);
  writer.writeString(offsets[13], object.title);
  writer.writeString(offsets[14], object.token);
}

CloudFavoriteRecord _cloudFavoriteRecordDeserialize(
  Id id,
  IsarReader reader,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  final object = CloudFavoriteRecord(
    category: reader.readString(offsets[0]),
    favNote: reader.readStringOrNull(offsets[1]),
    favTime: reader.readLong(offsets[2]),
    favTitle: reader.readString(offsets[3]),
    favcat: reader.readString(offsets[4]),
    filecount: reader.readLong(offsets[5]),
    gid: reader.readString(offsets[6]),
    id: id,
    imgUrl: reader.readString(offsets[7]),
    memberId: reader.readString(offsets[8]),
    postTime: reader.readStringOrNull(offsets[9]),
    rating: reader.readDoubleOrNull(offsets[10]),
    simpleTagsJson: reader.readStringOrNull(offsets[11]) ?? '[]',
    syncedAt: reader.readLong(offsets[12]),
    title: reader.readString(offsets[13]),
    token: reader.readString(offsets[14]),
  );
  return object;
}

P _cloudFavoriteRecordDeserializeProp<P>(
  IsarReader reader,
  int propertyId,
  int offset,
  Map<Type, List<int>> allOffsets,
) {
  switch (propertyId) {
    case 0:
      return (reader.readString(offset)) as P;
    case 1:
      return (reader.readStringOrNull(offset)) as P;
    case 2:
      return (reader.readLong(offset)) as P;
    case 3:
      return (reader.readString(offset)) as P;
    case 4:
      return (reader.readString(offset)) as P;
    case 5:
      return (reader.readLong(offset)) as P;
    case 6:
      return (reader.readString(offset)) as P;
    case 7:
      return (reader.readString(offset)) as P;
    case 8:
      return (reader.readString(offset)) as P;
    case 9:
      return (reader.readStringOrNull(offset)) as P;
    case 10:
      return (reader.readDoubleOrNull(offset)) as P;
    case 11:
      return (reader.readStringOrNull(offset) ?? '[]') as P;
    case 12:
      return (reader.readLong(offset)) as P;
    case 13:
      return (reader.readString(offset)) as P;
    case 14:
      return (reader.readString(offset)) as P;
    default:
      throw IsarError('Unknown property with id $propertyId');
  }
}

Id _cloudFavoriteRecordGetId(CloudFavoriteRecord object) {
  return object.id;
}

List<IsarLinkBase<dynamic>> _cloudFavoriteRecordGetLinks(
  CloudFavoriteRecord object,
) {
  return [];
}

void _cloudFavoriteRecordAttach(
  IsarCollection<dynamic> col,
  Id id,
  CloudFavoriteRecord object,
) {
  object.id = id;
}

extension CloudFavoriteRecordByIndex on IsarCollection<CloudFavoriteRecord> {
  Future<CloudFavoriteRecord?> getByMemberIdGid(String memberId, String gid) {
    return getByIndex(r'memberId_gid', [memberId, gid]);
  }

  CloudFavoriteRecord? getByMemberIdGidSync(String memberId, String gid) {
    return getByIndexSync(r'memberId_gid', [memberId, gid]);
  }

  Future<bool> deleteByMemberIdGid(String memberId, String gid) {
    return deleteByIndex(r'memberId_gid', [memberId, gid]);
  }

  bool deleteByMemberIdGidSync(String memberId, String gid) {
    return deleteByIndexSync(r'memberId_gid', [memberId, gid]);
  }

  Future<List<CloudFavoriteRecord?>> getAllByMemberIdGid(
    List<String> memberIdValues,
    List<String> gidValues,
  ) {
    final len = memberIdValues.length;
    assert(
      gidValues.length == len,
      'All index values must have the same length',
    );
    final values = <List<dynamic>>[];
    for (var i = 0; i < len; i++) {
      values.add([memberIdValues[i], gidValues[i]]);
    }

    return getAllByIndex(r'memberId_gid', values);
  }

  List<CloudFavoriteRecord?> getAllByMemberIdGidSync(
    List<String> memberIdValues,
    List<String> gidValues,
  ) {
    final len = memberIdValues.length;
    assert(
      gidValues.length == len,
      'All index values must have the same length',
    );
    final values = <List<dynamic>>[];
    for (var i = 0; i < len; i++) {
      values.add([memberIdValues[i], gidValues[i]]);
    }

    return getAllByIndexSync(r'memberId_gid', values);
  }

  Future<int> deleteAllByMemberIdGid(
    List<String> memberIdValues,
    List<String> gidValues,
  ) {
    final len = memberIdValues.length;
    assert(
      gidValues.length == len,
      'All index values must have the same length',
    );
    final values = <List<dynamic>>[];
    for (var i = 0; i < len; i++) {
      values.add([memberIdValues[i], gidValues[i]]);
    }

    return deleteAllByIndex(r'memberId_gid', values);
  }

  int deleteAllByMemberIdGidSync(
    List<String> memberIdValues,
    List<String> gidValues,
  ) {
    final len = memberIdValues.length;
    assert(
      gidValues.length == len,
      'All index values must have the same length',
    );
    final values = <List<dynamic>>[];
    for (var i = 0; i < len; i++) {
      values.add([memberIdValues[i], gidValues[i]]);
    }

    return deleteAllByIndexSync(r'memberId_gid', values);
  }

  Future<Id> putByMemberIdGid(CloudFavoriteRecord object) {
    return putByIndex(r'memberId_gid', object);
  }

  Id putByMemberIdGidSync(CloudFavoriteRecord object, {bool saveLinks = true}) {
    return putByIndexSync(r'memberId_gid', object, saveLinks: saveLinks);
  }

  Future<List<Id>> putAllByMemberIdGid(List<CloudFavoriteRecord> objects) {
    return putAllByIndex(r'memberId_gid', objects);
  }

  List<Id> putAllByMemberIdGidSync(
    List<CloudFavoriteRecord> objects, {
    bool saveLinks = true,
  }) {
    return putAllByIndexSync(r'memberId_gid', objects, saveLinks: saveLinks);
  }
}

extension CloudFavoriteRecordQueryWhereSort
    on QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QWhere> {
  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterWhere> anyId() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(const IdWhereClause.any());
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterWhere>
  anyFavTime() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        const IndexWhereClause.any(indexName: r'favTime'),
      );
    });
  }
}

extension CloudFavoriteRecordQueryWhere
    on QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QWhereClause> {
  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterWhereClause>
  idEqualTo(Id id) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(IdWhereClause.between(lower: id, upper: id));
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterWhereClause>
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

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterWhereClause>
  idGreaterThan(Id id, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.greaterThan(lower: id, includeLower: include),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterWhereClause>
  idLessThan(Id id, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.lessThan(upper: id, includeUpper: include),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterWhereClause>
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

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterWhereClause>
  memberIdEqualToAnyGid(String memberId) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(indexName: r'memberId_gid', value: [memberId]),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterWhereClause>
  memberIdNotEqualToAnyGid(String memberId) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'memberId_gid',
                lower: [],
                upper: [memberId],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'memberId_gid',
                lower: [memberId],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'memberId_gid',
                lower: [memberId],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'memberId_gid',
                lower: [],
                upper: [memberId],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterWhereClause>
  memberIdGidEqualTo(String memberId, String gid) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(
          indexName: r'memberId_gid',
          value: [memberId, gid],
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterWhereClause>
  memberIdEqualToGidNotEqualTo(String memberId, String gid) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'memberId_gid',
                lower: [memberId],
                upper: [memberId, gid],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'memberId_gid',
                lower: [memberId, gid],
                includeLower: false,
                upper: [memberId],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'memberId_gid',
                lower: [memberId, gid],
                includeLower: false,
                upper: [memberId],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'memberId_gid',
                lower: [memberId],
                upper: [memberId, gid],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterWhereClause>
  memberIdEqualToAnyFavTime(String memberId) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(
          indexName: r'memberId_favTime',
          value: [memberId],
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterWhereClause>
  memberIdNotEqualToAnyFavTime(String memberId) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'memberId_favTime',
                lower: [],
                upper: [memberId],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'memberId_favTime',
                lower: [memberId],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'memberId_favTime',
                lower: [memberId],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'memberId_favTime',
                lower: [],
                upper: [memberId],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterWhereClause>
  memberIdFavTimeEqualTo(String memberId, int favTime) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(
          indexName: r'memberId_favTime',
          value: [memberId, favTime],
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterWhereClause>
  memberIdEqualToFavTimeNotEqualTo(String memberId, int favTime) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'memberId_favTime',
                lower: [memberId],
                upper: [memberId, favTime],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'memberId_favTime',
                lower: [memberId, favTime],
                includeLower: false,
                upper: [memberId],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'memberId_favTime',
                lower: [memberId, favTime],
                includeLower: false,
                upper: [memberId],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'memberId_favTime',
                lower: [memberId],
                upper: [memberId, favTime],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterWhereClause>
  memberIdEqualToFavTimeGreaterThan(
    String memberId,
    int favTime, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'memberId_favTime',
          lower: [memberId, favTime],
          includeLower: include,
          upper: [memberId],
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterWhereClause>
  memberIdEqualToFavTimeLessThan(
    String memberId,
    int favTime, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'memberId_favTime',
          lower: [memberId],
          upper: [memberId, favTime],
          includeUpper: include,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterWhereClause>
  memberIdEqualToFavTimeBetween(
    String memberId,
    int lowerFavTime,
    int upperFavTime, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'memberId_favTime',
          lower: [memberId, lowerFavTime],
          includeLower: includeLower,
          upper: [memberId, upperFavTime],
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterWhereClause>
  favTimeEqualTo(int favTime) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(indexName: r'favTime', value: [favTime]),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterWhereClause>
  favTimeNotEqualTo(int favTime) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'favTime',
                lower: [],
                upper: [favTime],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'favTime',
                lower: [favTime],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'favTime',
                lower: [favTime],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'favTime',
                lower: [],
                upper: [favTime],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterWhereClause>
  favTimeGreaterThan(int favTime, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'favTime',
          lower: [favTime],
          includeLower: include,
          upper: [],
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterWhereClause>
  favTimeLessThan(int favTime, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'favTime',
          lower: [],
          upper: [favTime],
          includeUpper: include,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterWhereClause>
  favTimeBetween(
    int lowerFavTime,
    int upperFavTime, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'favTime',
          lower: [lowerFavTime],
          includeLower: includeLower,
          upper: [upperFavTime],
          includeUpper: includeUpper,
        ),
      );
    });
  }
}

extension CloudFavoriteRecordQueryFilter
    on
        QueryBuilder<
          CloudFavoriteRecord,
          CloudFavoriteRecord,
          QFilterCondition
        > {
  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  categoryEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'category',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  categoryGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'category',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  categoryLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'category',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  categoryBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'category',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  categoryStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'category',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  categoryEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'category',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  categoryContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'category',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  categoryMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'category',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  categoryIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'category', value: ''),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  categoryIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'category', value: ''),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favNoteIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'favNote'),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favNoteIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'favNote'),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favNoteEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'favNote',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favNoteGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'favNote',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favNoteLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'favNote',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favNoteBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'favNote',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favNoteStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'favNote',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favNoteEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'favNote',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favNoteContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'favNote',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favNoteMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'favNote',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favNoteIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'favNote', value: ''),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favNoteIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'favNote', value: ''),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favTimeEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'favTime', value: value),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favTimeGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'favTime',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favTimeLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'favTime',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favTimeBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'favTime',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favTitleEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'favTitle',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favTitleGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'favTitle',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favTitleLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'favTitle',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favTitleBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'favTitle',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favTitleStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'favTitle',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favTitleEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'favTitle',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favTitleContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'favTitle',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favTitleMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'favTitle',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favTitleIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'favTitle', value: ''),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favTitleIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'favTitle', value: ''),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favcatEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'favcat',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favcatGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'favcat',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favcatLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'favcat',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favcatBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'favcat',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favcatStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'favcat',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favcatEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'favcat',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favcatContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'favcat',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favcatMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'favcat',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favcatIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'favcat', value: ''),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  favcatIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'favcat', value: ''),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  filecountEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'filecount', value: value),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  filecountGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'filecount',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  filecountLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'filecount',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  filecountBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'filecount',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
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

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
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

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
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

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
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

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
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

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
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

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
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

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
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

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  gidIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'gid', value: ''),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  gidIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'gid', value: ''),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  idEqualTo(Id value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'id', value: value),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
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

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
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

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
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

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  imgUrlEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'imgUrl',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  imgUrlGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'imgUrl',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  imgUrlLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'imgUrl',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  imgUrlBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'imgUrl',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  imgUrlStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'imgUrl',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  imgUrlEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'imgUrl',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  imgUrlContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'imgUrl',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  imgUrlMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'imgUrl',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  imgUrlIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'imgUrl', value: ''),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  imgUrlIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'imgUrl', value: ''),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  memberIdEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'memberId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  memberIdGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'memberId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  memberIdLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'memberId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  memberIdBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'memberId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  memberIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'memberId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  memberIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'memberId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  memberIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'memberId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  memberIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'memberId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  memberIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'memberId', value: ''),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  memberIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'memberId', value: ''),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  postTimeIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'postTime'),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  postTimeIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'postTime'),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  postTimeEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'postTime',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  postTimeGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'postTime',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  postTimeLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'postTime',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  postTimeBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'postTime',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  postTimeStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'postTime',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  postTimeEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'postTime',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  postTimeContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'postTime',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  postTimeMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'postTime',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  postTimeIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'postTime', value: ''),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  postTimeIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'postTime', value: ''),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  ratingIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'rating'),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  ratingIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'rating'),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  ratingEqualTo(double? value, {double epsilon = Query.epsilon}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'rating',
          value: value,

          epsilon: epsilon,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  ratingGreaterThan(
    double? value, {
    bool include = false,
    double epsilon = Query.epsilon,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'rating',
          value: value,

          epsilon: epsilon,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  ratingLessThan(
    double? value, {
    bool include = false,
    double epsilon = Query.epsilon,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'rating',
          value: value,

          epsilon: epsilon,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  ratingBetween(
    double? lower,
    double? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    double epsilon = Query.epsilon,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'rating',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,

          epsilon: epsilon,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  simpleTagsJsonEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'simpleTagsJson',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  simpleTagsJsonGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'simpleTagsJson',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  simpleTagsJsonLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'simpleTagsJson',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  simpleTagsJsonBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'simpleTagsJson',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  simpleTagsJsonStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'simpleTagsJson',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  simpleTagsJsonEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'simpleTagsJson',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  simpleTagsJsonContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'simpleTagsJson',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  simpleTagsJsonMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'simpleTagsJson',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  simpleTagsJsonIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'simpleTagsJson', value: ''),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  simpleTagsJsonIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'simpleTagsJson', value: ''),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  syncedAtEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'syncedAt', value: value),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  syncedAtGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'syncedAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  syncedAtLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'syncedAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  syncedAtBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'syncedAt',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  titleEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'title',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  titleGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'title',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  titleLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'title',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  titleBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'title',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  titleStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'title',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  titleEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'title',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  titleContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'title',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  titleMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'title',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  titleIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'title', value: ''),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  titleIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'title', value: ''),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  tokenEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'token',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  tokenGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'token',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  tokenLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'token',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  tokenBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'token',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  tokenStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'token',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  tokenEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'token',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  tokenContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'token',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  tokenMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'token',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  tokenIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'token', value: ''),
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterFilterCondition>
  tokenIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'token', value: ''),
      );
    });
  }
}

extension CloudFavoriteRecordQueryObject
    on
        QueryBuilder<
          CloudFavoriteRecord,
          CloudFavoriteRecord,
          QFilterCondition
        > {}

extension CloudFavoriteRecordQueryLinks
    on
        QueryBuilder<
          CloudFavoriteRecord,
          CloudFavoriteRecord,
          QFilterCondition
        > {}

extension CloudFavoriteRecordQuerySortBy
    on QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QSortBy> {
  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  sortByCategory() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'category', Sort.asc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  sortByCategoryDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'category', Sort.desc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  sortByFavNote() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'favNote', Sort.asc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  sortByFavNoteDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'favNote', Sort.desc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  sortByFavTime() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'favTime', Sort.asc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  sortByFavTimeDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'favTime', Sort.desc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  sortByFavTitle() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'favTitle', Sort.asc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  sortByFavTitleDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'favTitle', Sort.desc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  sortByFavcat() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'favcat', Sort.asc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  sortByFavcatDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'favcat', Sort.desc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  sortByFilecount() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'filecount', Sort.asc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  sortByFilecountDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'filecount', Sort.desc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  sortByGid() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'gid', Sort.asc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  sortByGidDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'gid', Sort.desc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  sortByImgUrl() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'imgUrl', Sort.asc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  sortByImgUrlDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'imgUrl', Sort.desc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  sortByMemberId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'memberId', Sort.asc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  sortByMemberIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'memberId', Sort.desc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  sortByPostTime() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'postTime', Sort.asc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  sortByPostTimeDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'postTime', Sort.desc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  sortByRating() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'rating', Sort.asc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  sortByRatingDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'rating', Sort.desc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  sortBySimpleTagsJson() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'simpleTagsJson', Sort.asc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  sortBySimpleTagsJsonDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'simpleTagsJson', Sort.desc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  sortBySyncedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'syncedAt', Sort.asc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  sortBySyncedAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'syncedAt', Sort.desc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  sortByTitle() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'title', Sort.asc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  sortByTitleDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'title', Sort.desc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  sortByToken() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'token', Sort.asc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  sortByTokenDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'token', Sort.desc);
    });
  }
}

extension CloudFavoriteRecordQuerySortThenBy
    on QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QSortThenBy> {
  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenByCategory() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'category', Sort.asc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenByCategoryDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'category', Sort.desc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenByFavNote() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'favNote', Sort.asc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenByFavNoteDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'favNote', Sort.desc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenByFavTime() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'favTime', Sort.asc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenByFavTimeDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'favTime', Sort.desc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenByFavTitle() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'favTitle', Sort.asc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenByFavTitleDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'favTitle', Sort.desc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenByFavcat() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'favcat', Sort.asc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenByFavcatDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'favcat', Sort.desc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenByFilecount() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'filecount', Sort.asc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenByFilecountDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'filecount', Sort.desc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenByGid() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'gid', Sort.asc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenByGidDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'gid', Sort.desc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenById() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.asc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenByIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.desc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenByImgUrl() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'imgUrl', Sort.asc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenByImgUrlDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'imgUrl', Sort.desc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenByMemberId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'memberId', Sort.asc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenByMemberIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'memberId', Sort.desc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenByPostTime() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'postTime', Sort.asc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenByPostTimeDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'postTime', Sort.desc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenByRating() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'rating', Sort.asc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenByRatingDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'rating', Sort.desc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenBySimpleTagsJson() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'simpleTagsJson', Sort.asc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenBySimpleTagsJsonDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'simpleTagsJson', Sort.desc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenBySyncedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'syncedAt', Sort.asc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenBySyncedAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'syncedAt', Sort.desc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenByTitle() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'title', Sort.asc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenByTitleDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'title', Sort.desc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenByToken() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'token', Sort.asc);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QAfterSortBy>
  thenByTokenDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'token', Sort.desc);
    });
  }
}

extension CloudFavoriteRecordQueryWhereDistinct
    on QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QDistinct> {
  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QDistinct>
  distinctByCategory({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'category', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QDistinct>
  distinctByFavNote({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'favNote', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QDistinct>
  distinctByFavTime() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'favTime');
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QDistinct>
  distinctByFavTitle({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'favTitle', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QDistinct>
  distinctByFavcat({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'favcat', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QDistinct>
  distinctByFilecount() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'filecount');
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QDistinct>
  distinctByGid({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'gid', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QDistinct>
  distinctByImgUrl({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'imgUrl', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QDistinct>
  distinctByMemberId({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'memberId', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QDistinct>
  distinctByPostTime({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'postTime', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QDistinct>
  distinctByRating() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'rating');
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QDistinct>
  distinctBySimpleTagsJson({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(
        r'simpleTagsJson',
        caseSensitive: caseSensitive,
      );
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QDistinct>
  distinctBySyncedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'syncedAt');
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QDistinct>
  distinctByTitle({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'title', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QDistinct>
  distinctByToken({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'token', caseSensitive: caseSensitive);
    });
  }
}

extension CloudFavoriteRecordQueryProperty
    on QueryBuilder<CloudFavoriteRecord, CloudFavoriteRecord, QQueryProperty> {
  QueryBuilder<CloudFavoriteRecord, int, QQueryOperations> idProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'id');
    });
  }

  QueryBuilder<CloudFavoriteRecord, String, QQueryOperations>
  categoryProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'category');
    });
  }

  QueryBuilder<CloudFavoriteRecord, String?, QQueryOperations>
  favNoteProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'favNote');
    });
  }

  QueryBuilder<CloudFavoriteRecord, int, QQueryOperations> favTimeProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'favTime');
    });
  }

  QueryBuilder<CloudFavoriteRecord, String, QQueryOperations>
  favTitleProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'favTitle');
    });
  }

  QueryBuilder<CloudFavoriteRecord, String, QQueryOperations> favcatProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'favcat');
    });
  }

  QueryBuilder<CloudFavoriteRecord, int, QQueryOperations> filecountProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'filecount');
    });
  }

  QueryBuilder<CloudFavoriteRecord, String, QQueryOperations> gidProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'gid');
    });
  }

  QueryBuilder<CloudFavoriteRecord, String, QQueryOperations> imgUrlProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'imgUrl');
    });
  }

  QueryBuilder<CloudFavoriteRecord, String, QQueryOperations>
  memberIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'memberId');
    });
  }

  QueryBuilder<CloudFavoriteRecord, String?, QQueryOperations>
  postTimeProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'postTime');
    });
  }

  QueryBuilder<CloudFavoriteRecord, double?, QQueryOperations>
  ratingProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'rating');
    });
  }

  QueryBuilder<CloudFavoriteRecord, String, QQueryOperations>
  simpleTagsJsonProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'simpleTagsJson');
    });
  }

  QueryBuilder<CloudFavoriteRecord, int, QQueryOperations> syncedAtProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'syncedAt');
    });
  }

  QueryBuilder<CloudFavoriteRecord, String, QQueryOperations> titleProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'title');
    });
  }

  QueryBuilder<CloudFavoriteRecord, String, QQueryOperations> tokenProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'token');
    });
  }
}

// coverage:ignore-file
// ignore_for_file: duplicate_ignore, non_constant_identifier_names, constant_identifier_names, invalid_use_of_protected_member, unnecessary_cast, prefer_const_constructors, lines_longer_than_80_chars, require_trailing_commas, inference_failure_on_function_invocation, unnecessary_parenthesis, unnecessary_raw_strings, unnecessary_null_checks, join_return_with_assignment, prefer_final_locals, avoid_js_rounded_ints, avoid_positional_boolean_parameters, always_specify_types

extension GetAnnualReportSyncMetaCollection on Isar {
  IsarCollection<AnnualReportSyncMeta> get annualReportSyncMetas =>
      this.collection();
}

const AnnualReportSyncMetaSchema = CollectionSchema(
  name: r'AnnualReportSyncMeta',
  id: -5787119684639577434,
  properties: {
    r'favcatSummaryJson': PropertySchema(
      id: 0,
      name: r'favcatSummaryJson',
      type: IsarType.string,
    ),
    r'headFavTime': PropertySchema(
      id: 1,
      name: r'headFavTime',
      type: IsarType.long,
    ),
    r'headGid': PropertySchema(id: 2, name: r'headGid', type: IsarType.string),
    r'lastSyncTime': PropertySchema(
      id: 3,
      name: r'lastSyncTime',
      type: IsarType.long,
    ),
    r'lastSyncedPages': PropertySchema(
      id: 4,
      name: r'lastSyncedPages',
      type: IsarType.long,
    ),
    r'memberId': PropertySchema(
      id: 5,
      name: r'memberId',
      type: IsarType.string,
    ),
    r'pendingRestorePostedOrder': PropertySchema(
      id: 6,
      name: r'pendingRestorePostedOrder',
      type: IsarType.bool,
    ),
    r'resumeCursor': PropertySchema(
      id: 7,
      name: r'resumeCursor',
      type: IsarType.string,
    ),
    r'year': PropertySchema(id: 8, name: r'year', type: IsarType.long),
    r'yearSealed': PropertySchema(
      id: 9,
      name: r'yearSealed',
      type: IsarType.bool,
    ),
  },

  estimateSize: _annualReportSyncMetaEstimateSize,
  serialize: _annualReportSyncMetaSerialize,
  deserialize: _annualReportSyncMetaDeserialize,
  deserializeProp: _annualReportSyncMetaDeserializeProp,
  idName: r'id',
  indexes: {
    r'memberId_year': IndexSchema(
      id: 6415085023060340208,
      name: r'memberId_year',
      unique: true,
      replace: true,
      properties: [
        IndexPropertySchema(
          name: r'memberId',
          type: IndexType.hash,
          caseSensitive: true,
        ),
        IndexPropertySchema(
          name: r'year',
          type: IndexType.value,
          caseSensitive: false,
        ),
      ],
    ),
  },
  links: {},
  embeddedSchemas: {},

  getId: _annualReportSyncMetaGetId,
  getLinks: _annualReportSyncMetaGetLinks,
  attach: _annualReportSyncMetaAttach,
  version: '3.3.0-dev.1',
);

int _annualReportSyncMetaEstimateSize(
  AnnualReportSyncMeta object,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  var bytesCount = offsets.last;
  {
    final value = object.favcatSummaryJson;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  {
    final value = object.headGid;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  bytesCount += 3 + object.memberId.length * 3;
  {
    final value = object.resumeCursor;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  return bytesCount;
}

void _annualReportSyncMetaSerialize(
  AnnualReportSyncMeta object,
  IsarWriter writer,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  writer.writeString(offsets[0], object.favcatSummaryJson);
  writer.writeLong(offsets[1], object.headFavTime);
  writer.writeString(offsets[2], object.headGid);
  writer.writeLong(offsets[3], object.lastSyncTime);
  writer.writeLong(offsets[4], object.lastSyncedPages);
  writer.writeString(offsets[5], object.memberId);
  writer.writeBool(offsets[6], object.pendingRestorePostedOrder);
  writer.writeString(offsets[7], object.resumeCursor);
  writer.writeLong(offsets[8], object.year);
  writer.writeBool(offsets[9], object.yearSealed);
}

AnnualReportSyncMeta _annualReportSyncMetaDeserialize(
  Id id,
  IsarReader reader,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  final object = AnnualReportSyncMeta(
    favcatSummaryJson: reader.readStringOrNull(offsets[0]),
    headFavTime: reader.readLongOrNull(offsets[1]),
    headGid: reader.readStringOrNull(offsets[2]),
    id: id,
    lastSyncTime: reader.readLongOrNull(offsets[3]),
    lastSyncedPages: reader.readLongOrNull(offsets[4]) ?? 0,
    memberId: reader.readString(offsets[5]),
    pendingRestorePostedOrder: reader.readBoolOrNull(offsets[6]) ?? false,
    resumeCursor: reader.readStringOrNull(offsets[7]),
    year: reader.readLong(offsets[8]),
    yearSealed: reader.readBoolOrNull(offsets[9]) ?? false,
  );
  return object;
}

P _annualReportSyncMetaDeserializeProp<P>(
  IsarReader reader,
  int propertyId,
  int offset,
  Map<Type, List<int>> allOffsets,
) {
  switch (propertyId) {
    case 0:
      return (reader.readStringOrNull(offset)) as P;
    case 1:
      return (reader.readLongOrNull(offset)) as P;
    case 2:
      return (reader.readStringOrNull(offset)) as P;
    case 3:
      return (reader.readLongOrNull(offset)) as P;
    case 4:
      return (reader.readLongOrNull(offset) ?? 0) as P;
    case 5:
      return (reader.readString(offset)) as P;
    case 6:
      return (reader.readBoolOrNull(offset) ?? false) as P;
    case 7:
      return (reader.readStringOrNull(offset)) as P;
    case 8:
      return (reader.readLong(offset)) as P;
    case 9:
      return (reader.readBoolOrNull(offset) ?? false) as P;
    default:
      throw IsarError('Unknown property with id $propertyId');
  }
}

Id _annualReportSyncMetaGetId(AnnualReportSyncMeta object) {
  return object.id;
}

List<IsarLinkBase<dynamic>> _annualReportSyncMetaGetLinks(
  AnnualReportSyncMeta object,
) {
  return [];
}

void _annualReportSyncMetaAttach(
  IsarCollection<dynamic> col,
  Id id,
  AnnualReportSyncMeta object,
) {
  object.id = id;
}

extension AnnualReportSyncMetaByIndex on IsarCollection<AnnualReportSyncMeta> {
  Future<AnnualReportSyncMeta?> getByMemberIdYear(String memberId, int year) {
    return getByIndex(r'memberId_year', [memberId, year]);
  }

  AnnualReportSyncMeta? getByMemberIdYearSync(String memberId, int year) {
    return getByIndexSync(r'memberId_year', [memberId, year]);
  }

  Future<bool> deleteByMemberIdYear(String memberId, int year) {
    return deleteByIndex(r'memberId_year', [memberId, year]);
  }

  bool deleteByMemberIdYearSync(String memberId, int year) {
    return deleteByIndexSync(r'memberId_year', [memberId, year]);
  }

  Future<List<AnnualReportSyncMeta?>> getAllByMemberIdYear(
    List<String> memberIdValues,
    List<int> yearValues,
  ) {
    final len = memberIdValues.length;
    assert(
      yearValues.length == len,
      'All index values must have the same length',
    );
    final values = <List<dynamic>>[];
    for (var i = 0; i < len; i++) {
      values.add([memberIdValues[i], yearValues[i]]);
    }

    return getAllByIndex(r'memberId_year', values);
  }

  List<AnnualReportSyncMeta?> getAllByMemberIdYearSync(
    List<String> memberIdValues,
    List<int> yearValues,
  ) {
    final len = memberIdValues.length;
    assert(
      yearValues.length == len,
      'All index values must have the same length',
    );
    final values = <List<dynamic>>[];
    for (var i = 0; i < len; i++) {
      values.add([memberIdValues[i], yearValues[i]]);
    }

    return getAllByIndexSync(r'memberId_year', values);
  }

  Future<int> deleteAllByMemberIdYear(
    List<String> memberIdValues,
    List<int> yearValues,
  ) {
    final len = memberIdValues.length;
    assert(
      yearValues.length == len,
      'All index values must have the same length',
    );
    final values = <List<dynamic>>[];
    for (var i = 0; i < len; i++) {
      values.add([memberIdValues[i], yearValues[i]]);
    }

    return deleteAllByIndex(r'memberId_year', values);
  }

  int deleteAllByMemberIdYearSync(
    List<String> memberIdValues,
    List<int> yearValues,
  ) {
    final len = memberIdValues.length;
    assert(
      yearValues.length == len,
      'All index values must have the same length',
    );
    final values = <List<dynamic>>[];
    for (var i = 0; i < len; i++) {
      values.add([memberIdValues[i], yearValues[i]]);
    }

    return deleteAllByIndexSync(r'memberId_year', values);
  }

  Future<Id> putByMemberIdYear(AnnualReportSyncMeta object) {
    return putByIndex(r'memberId_year', object);
  }

  Id putByMemberIdYearSync(
    AnnualReportSyncMeta object, {
    bool saveLinks = true,
  }) {
    return putByIndexSync(r'memberId_year', object, saveLinks: saveLinks);
  }

  Future<List<Id>> putAllByMemberIdYear(List<AnnualReportSyncMeta> objects) {
    return putAllByIndex(r'memberId_year', objects);
  }

  List<Id> putAllByMemberIdYearSync(
    List<AnnualReportSyncMeta> objects, {
    bool saveLinks = true,
  }) {
    return putAllByIndexSync(r'memberId_year', objects, saveLinks: saveLinks);
  }
}

extension AnnualReportSyncMetaQueryWhereSort
    on QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QWhere> {
  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterWhere>
  anyId() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(const IdWhereClause.any());
    });
  }
}

extension AnnualReportSyncMetaQueryWhere
    on QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QWhereClause> {
  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterWhereClause>
  idEqualTo(Id id) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(IdWhereClause.between(lower: id, upper: id));
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterWhereClause>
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

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterWhereClause>
  idGreaterThan(Id id, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.greaterThan(lower: id, includeLower: include),
      );
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterWhereClause>
  idLessThan(Id id, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.lessThan(upper: id, includeUpper: include),
      );
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterWhereClause>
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

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterWhereClause>
  memberIdEqualToAnyYear(String memberId) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(
          indexName: r'memberId_year',
          value: [memberId],
        ),
      );
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterWhereClause>
  memberIdNotEqualToAnyYear(String memberId) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'memberId_year',
                lower: [],
                upper: [memberId],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'memberId_year',
                lower: [memberId],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'memberId_year',
                lower: [memberId],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'memberId_year',
                lower: [],
                upper: [memberId],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterWhereClause>
  memberIdYearEqualTo(String memberId, int year) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(
          indexName: r'memberId_year',
          value: [memberId, year],
        ),
      );
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterWhereClause>
  memberIdEqualToYearNotEqualTo(String memberId, int year) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'memberId_year',
                lower: [memberId],
                upper: [memberId, year],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'memberId_year',
                lower: [memberId, year],
                includeLower: false,
                upper: [memberId],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'memberId_year',
                lower: [memberId, year],
                includeLower: false,
                upper: [memberId],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'memberId_year',
                lower: [memberId],
                upper: [memberId, year],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterWhereClause>
  memberIdEqualToYearGreaterThan(
    String memberId,
    int year, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'memberId_year',
          lower: [memberId, year],
          includeLower: include,
          upper: [memberId],
        ),
      );
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterWhereClause>
  memberIdEqualToYearLessThan(
    String memberId,
    int year, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'memberId_year',
          lower: [memberId],
          upper: [memberId, year],
          includeUpper: include,
        ),
      );
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterWhereClause>
  memberIdEqualToYearBetween(
    String memberId,
    int lowerYear,
    int upperYear, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'memberId_year',
          lower: [memberId, lowerYear],
          includeLower: includeLower,
          upper: [memberId, upperYear],
          includeUpper: includeUpper,
        ),
      );
    });
  }
}

extension AnnualReportSyncMetaQueryFilter
    on
        QueryBuilder<
          AnnualReportSyncMeta,
          AnnualReportSyncMeta,
          QFilterCondition
        > {
  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  favcatSummaryJsonIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'favcatSummaryJson'),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  favcatSummaryJsonIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'favcatSummaryJson'),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  favcatSummaryJsonEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'favcatSummaryJson',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  favcatSummaryJsonGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'favcatSummaryJson',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  favcatSummaryJsonLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'favcatSummaryJson',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  favcatSummaryJsonBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'favcatSummaryJson',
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
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  favcatSummaryJsonStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'favcatSummaryJson',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  favcatSummaryJsonEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'favcatSummaryJson',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  favcatSummaryJsonContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'favcatSummaryJson',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  favcatSummaryJsonMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'favcatSummaryJson',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  favcatSummaryJsonIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'favcatSummaryJson', value: ''),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  favcatSummaryJsonIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'favcatSummaryJson', value: ''),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  headFavTimeIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'headFavTime'),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  headFavTimeIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'headFavTime'),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  headFavTimeEqualTo(int? value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'headFavTime', value: value),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  headFavTimeGreaterThan(int? value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'headFavTime',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  headFavTimeLessThan(int? value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'headFavTime',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  headFavTimeBetween(
    int? lower,
    int? upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'headFavTime',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  headGidIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'headGid'),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  headGidIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'headGid'),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  headGidEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'headGid',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  headGidGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'headGid',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  headGidLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'headGid',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  headGidBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'headGid',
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
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  headGidStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'headGid',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  headGidEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'headGid',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  headGidContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'headGid',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  headGidMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'headGid',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  headGidIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'headGid', value: ''),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  headGidIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'headGid', value: ''),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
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
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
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
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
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
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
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
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  lastSyncTimeIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'lastSyncTime'),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  lastSyncTimeIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'lastSyncTime'),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  lastSyncTimeEqualTo(int? value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'lastSyncTime', value: value),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  lastSyncTimeGreaterThan(int? value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'lastSyncTime',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  lastSyncTimeLessThan(int? value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'lastSyncTime',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  lastSyncTimeBetween(
    int? lower,
    int? upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'lastSyncTime',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  lastSyncedPagesEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'lastSyncedPages', value: value),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  lastSyncedPagesGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'lastSyncedPages',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  lastSyncedPagesLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'lastSyncedPages',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  lastSyncedPagesBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'lastSyncedPages',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  memberIdEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'memberId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  memberIdGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'memberId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  memberIdLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'memberId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  memberIdBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'memberId',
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
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  memberIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'memberId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  memberIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'memberId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  memberIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'memberId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  memberIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'memberId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  memberIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'memberId', value: ''),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  memberIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'memberId', value: ''),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  pendingRestorePostedOrderEqualTo(bool value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'pendingRestorePostedOrder',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  resumeCursorIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'resumeCursor'),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  resumeCursorIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'resumeCursor'),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  resumeCursorEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'resumeCursor',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  resumeCursorGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'resumeCursor',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  resumeCursorLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'resumeCursor',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  resumeCursorBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'resumeCursor',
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
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  resumeCursorStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'resumeCursor',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  resumeCursorEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'resumeCursor',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  resumeCursorContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'resumeCursor',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  resumeCursorMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'resumeCursor',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  resumeCursorIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'resumeCursor', value: ''),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  resumeCursorIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'resumeCursor', value: ''),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  yearEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'year', value: value),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  yearGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'year',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  yearLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'year',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  yearBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'year',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<
    AnnualReportSyncMeta,
    AnnualReportSyncMeta,
    QAfterFilterCondition
  >
  yearSealedEqualTo(bool value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'yearSealed', value: value),
      );
    });
  }
}

extension AnnualReportSyncMetaQueryObject
    on
        QueryBuilder<
          AnnualReportSyncMeta,
          AnnualReportSyncMeta,
          QFilterCondition
        > {}

extension AnnualReportSyncMetaQueryLinks
    on
        QueryBuilder<
          AnnualReportSyncMeta,
          AnnualReportSyncMeta,
          QFilterCondition
        > {}

extension AnnualReportSyncMetaQuerySortBy
    on QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QSortBy> {
  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  sortByFavcatSummaryJson() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'favcatSummaryJson', Sort.asc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  sortByFavcatSummaryJsonDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'favcatSummaryJson', Sort.desc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  sortByHeadFavTime() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'headFavTime', Sort.asc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  sortByHeadFavTimeDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'headFavTime', Sort.desc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  sortByHeadGid() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'headGid', Sort.asc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  sortByHeadGidDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'headGid', Sort.desc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  sortByLastSyncTime() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'lastSyncTime', Sort.asc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  sortByLastSyncTimeDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'lastSyncTime', Sort.desc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  sortByLastSyncedPages() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'lastSyncedPages', Sort.asc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  sortByLastSyncedPagesDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'lastSyncedPages', Sort.desc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  sortByMemberId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'memberId', Sort.asc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  sortByMemberIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'memberId', Sort.desc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  sortByPendingRestorePostedOrder() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'pendingRestorePostedOrder', Sort.asc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  sortByPendingRestorePostedOrderDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'pendingRestorePostedOrder', Sort.desc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  sortByResumeCursor() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'resumeCursor', Sort.asc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  sortByResumeCursorDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'resumeCursor', Sort.desc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  sortByYear() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'year', Sort.asc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  sortByYearDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'year', Sort.desc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  sortByYearSealed() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'yearSealed', Sort.asc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  sortByYearSealedDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'yearSealed', Sort.desc);
    });
  }
}

extension AnnualReportSyncMetaQuerySortThenBy
    on QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QSortThenBy> {
  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  thenByFavcatSummaryJson() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'favcatSummaryJson', Sort.asc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  thenByFavcatSummaryJsonDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'favcatSummaryJson', Sort.desc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  thenByHeadFavTime() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'headFavTime', Sort.asc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  thenByHeadFavTimeDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'headFavTime', Sort.desc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  thenByHeadGid() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'headGid', Sort.asc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  thenByHeadGidDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'headGid', Sort.desc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  thenById() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.asc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  thenByIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.desc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  thenByLastSyncTime() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'lastSyncTime', Sort.asc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  thenByLastSyncTimeDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'lastSyncTime', Sort.desc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  thenByLastSyncedPages() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'lastSyncedPages', Sort.asc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  thenByLastSyncedPagesDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'lastSyncedPages', Sort.desc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  thenByMemberId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'memberId', Sort.asc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  thenByMemberIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'memberId', Sort.desc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  thenByPendingRestorePostedOrder() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'pendingRestorePostedOrder', Sort.asc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  thenByPendingRestorePostedOrderDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'pendingRestorePostedOrder', Sort.desc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  thenByResumeCursor() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'resumeCursor', Sort.asc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  thenByResumeCursorDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'resumeCursor', Sort.desc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  thenByYear() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'year', Sort.asc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  thenByYearDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'year', Sort.desc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  thenByYearSealed() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'yearSealed', Sort.asc);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QAfterSortBy>
  thenByYearSealedDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'yearSealed', Sort.desc);
    });
  }
}

extension AnnualReportSyncMetaQueryWhereDistinct
    on QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QDistinct> {
  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QDistinct>
  distinctByFavcatSummaryJson({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(
        r'favcatSummaryJson',
        caseSensitive: caseSensitive,
      );
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QDistinct>
  distinctByHeadFavTime() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'headFavTime');
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QDistinct>
  distinctByHeadGid({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'headGid', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QDistinct>
  distinctByLastSyncTime() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'lastSyncTime');
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QDistinct>
  distinctByLastSyncedPages() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'lastSyncedPages');
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QDistinct>
  distinctByMemberId({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'memberId', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QDistinct>
  distinctByPendingRestorePostedOrder() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'pendingRestorePostedOrder');
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QDistinct>
  distinctByResumeCursor({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'resumeCursor', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QDistinct>
  distinctByYear() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'year');
    });
  }

  QueryBuilder<AnnualReportSyncMeta, AnnualReportSyncMeta, QDistinct>
  distinctByYearSealed() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'yearSealed');
    });
  }
}

extension AnnualReportSyncMetaQueryProperty
    on
        QueryBuilder<
          AnnualReportSyncMeta,
          AnnualReportSyncMeta,
          QQueryProperty
        > {
  QueryBuilder<AnnualReportSyncMeta, int, QQueryOperations> idProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'id');
    });
  }

  QueryBuilder<AnnualReportSyncMeta, String?, QQueryOperations>
  favcatSummaryJsonProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'favcatSummaryJson');
    });
  }

  QueryBuilder<AnnualReportSyncMeta, int?, QQueryOperations>
  headFavTimeProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'headFavTime');
    });
  }

  QueryBuilder<AnnualReportSyncMeta, String?, QQueryOperations>
  headGidProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'headGid');
    });
  }

  QueryBuilder<AnnualReportSyncMeta, int?, QQueryOperations>
  lastSyncTimeProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'lastSyncTime');
    });
  }

  QueryBuilder<AnnualReportSyncMeta, int, QQueryOperations>
  lastSyncedPagesProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'lastSyncedPages');
    });
  }

  QueryBuilder<AnnualReportSyncMeta, String, QQueryOperations>
  memberIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'memberId');
    });
  }

  QueryBuilder<AnnualReportSyncMeta, bool, QQueryOperations>
  pendingRestorePostedOrderProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'pendingRestorePostedOrder');
    });
  }

  QueryBuilder<AnnualReportSyncMeta, String?, QQueryOperations>
  resumeCursorProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'resumeCursor');
    });
  }

  QueryBuilder<AnnualReportSyncMeta, int, QQueryOperations> yearProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'year');
    });
  }

  QueryBuilder<AnnualReportSyncMeta, bool, QQueryOperations>
  yearSealedProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'yearSealed');
    });
  }
}

// coverage:ignore-file
// ignore_for_file: duplicate_ignore, non_constant_identifier_names, constant_identifier_names, invalid_use_of_protected_member, unnecessary_cast, prefer_const_constructors, lines_longer_than_80_chars, require_trailing_commas, inference_failure_on_function_invocation, unnecessary_parenthesis, unnecessary_raw_strings, unnecessary_null_checks, join_return_with_assignment, prefer_final_locals, avoid_js_rounded_ints, avoid_positional_boolean_parameters, always_specify_types

extension GetReadingSessionEventCollection on Isar {
  IsarCollection<ReadingSessionEvent> get readingSessionEvents =>
      this.collection();
}

const ReadingSessionEventSchema = CollectionSchema(
  name: r'ReadingSessionEvent',
  id: 557253840222307888,
  properties: {
    r'completed': PropertySchema(
      id: 0,
      name: r'completed',
      type: IsarType.bool,
    ),
    r'durationSec': PropertySchema(
      id: 1,
      name: r'durationSec',
      type: IsarType.long,
    ),
    r'endTime': PropertySchema(id: 2, name: r'endTime', type: IsarType.long),
    r'gid': PropertySchema(id: 3, name: r'gid', type: IsarType.string),
    r'maxPageIndex': PropertySchema(
      id: 4,
      name: r'maxPageIndex',
      type: IsarType.long,
    ),
    r'pagesRead': PropertySchema(
      id: 5,
      name: r'pagesRead',
      type: IsarType.long,
    ),
    r'startTime': PropertySchema(
      id: 6,
      name: r'startTime',
      type: IsarType.long,
    ),
    r'totalPages': PropertySchema(
      id: 7,
      name: r'totalPages',
      type: IsarType.long,
    ),
  },

  estimateSize: _readingSessionEventEstimateSize,
  serialize: _readingSessionEventSerialize,
  deserialize: _readingSessionEventDeserialize,
  deserializeProp: _readingSessionEventDeserializeProp,
  idName: r'id',
  indexes: {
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
    r'startTime': IndexSchema(
      id: -3870335341264752872,
      name: r'startTime',
      unique: false,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'startTime',
          type: IndexType.value,
          caseSensitive: false,
        ),
      ],
    ),
  },
  links: {},
  embeddedSchemas: {},

  getId: _readingSessionEventGetId,
  getLinks: _readingSessionEventGetLinks,
  attach: _readingSessionEventAttach,
  version: '3.3.0-dev.1',
);

int _readingSessionEventEstimateSize(
  ReadingSessionEvent object,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  var bytesCount = offsets.last;
  bytesCount += 3 + object.gid.length * 3;
  return bytesCount;
}

void _readingSessionEventSerialize(
  ReadingSessionEvent object,
  IsarWriter writer,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  writer.writeBool(offsets[0], object.completed);
  writer.writeLong(offsets[1], object.durationSec);
  writer.writeLong(offsets[2], object.endTime);
  writer.writeString(offsets[3], object.gid);
  writer.writeLong(offsets[4], object.maxPageIndex);
  writer.writeLong(offsets[5], object.pagesRead);
  writer.writeLong(offsets[6], object.startTime);
  writer.writeLong(offsets[7], object.totalPages);
}

ReadingSessionEvent _readingSessionEventDeserialize(
  Id id,
  IsarReader reader,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  final object = ReadingSessionEvent(
    completed: reader.readBool(offsets[0]),
    durationSec: reader.readLong(offsets[1]),
    endTime: reader.readLong(offsets[2]),
    gid: reader.readString(offsets[3]),
    id: id,
    maxPageIndex: reader.readLong(offsets[4]),
    pagesRead: reader.readLong(offsets[5]),
    startTime: reader.readLong(offsets[6]),
    totalPages: reader.readLong(offsets[7]),
  );
  return object;
}

P _readingSessionEventDeserializeProp<P>(
  IsarReader reader,
  int propertyId,
  int offset,
  Map<Type, List<int>> allOffsets,
) {
  switch (propertyId) {
    case 0:
      return (reader.readBool(offset)) as P;
    case 1:
      return (reader.readLong(offset)) as P;
    case 2:
      return (reader.readLong(offset)) as P;
    case 3:
      return (reader.readString(offset)) as P;
    case 4:
      return (reader.readLong(offset)) as P;
    case 5:
      return (reader.readLong(offset)) as P;
    case 6:
      return (reader.readLong(offset)) as P;
    case 7:
      return (reader.readLong(offset)) as P;
    default:
      throw IsarError('Unknown property with id $propertyId');
  }
}

Id _readingSessionEventGetId(ReadingSessionEvent object) {
  return object.id;
}

List<IsarLinkBase<dynamic>> _readingSessionEventGetLinks(
  ReadingSessionEvent object,
) {
  return [];
}

void _readingSessionEventAttach(
  IsarCollection<dynamic> col,
  Id id,
  ReadingSessionEvent object,
) {
  object.id = id;
}

extension ReadingSessionEventQueryWhereSort
    on QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QWhere> {
  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterWhere> anyId() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(const IdWhereClause.any());
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterWhere>
  anyStartTime() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        const IndexWhereClause.any(indexName: r'startTime'),
      );
    });
  }
}

extension ReadingSessionEventQueryWhere
    on QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QWhereClause> {
  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterWhereClause>
  idEqualTo(Id id) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(IdWhereClause.between(lower: id, upper: id));
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterWhereClause>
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

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterWhereClause>
  idGreaterThan(Id id, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.greaterThan(lower: id, includeLower: include),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterWhereClause>
  idLessThan(Id id, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.lessThan(upper: id, includeUpper: include),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterWhereClause>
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

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterWhereClause>
  gidEqualTo(String gid) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(indexName: r'gid', value: [gid]),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterWhereClause>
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

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterWhereClause>
  startTimeEqualTo(int startTime) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(indexName: r'startTime', value: [startTime]),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterWhereClause>
  startTimeNotEqualTo(int startTime) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'startTime',
                lower: [],
                upper: [startTime],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'startTime',
                lower: [startTime],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'startTime',
                lower: [startTime],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'startTime',
                lower: [],
                upper: [startTime],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterWhereClause>
  startTimeGreaterThan(int startTime, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'startTime',
          lower: [startTime],
          includeLower: include,
          upper: [],
        ),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterWhereClause>
  startTimeLessThan(int startTime, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'startTime',
          lower: [],
          upper: [startTime],
          includeUpper: include,
        ),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterWhereClause>
  startTimeBetween(
    int lowerStartTime,
    int upperStartTime, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'startTime',
          lower: [lowerStartTime],
          includeLower: includeLower,
          upper: [upperStartTime],
          includeUpper: includeUpper,
        ),
      );
    });
  }
}

extension ReadingSessionEventQueryFilter
    on
        QueryBuilder<
          ReadingSessionEvent,
          ReadingSessionEvent,
          QFilterCondition
        > {
  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
  completedEqualTo(bool value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'completed', value: value),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
  durationSecEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'durationSec', value: value),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
  durationSecGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'durationSec',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
  durationSecLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'durationSec',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
  durationSecBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'durationSec',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
  endTimeEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'endTime', value: value),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
  endTimeGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'endTime',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
  endTimeLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'endTime',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
  endTimeBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'endTime',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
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

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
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

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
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

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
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

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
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

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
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

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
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

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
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

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
  gidIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'gid', value: ''),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
  gidIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'gid', value: ''),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
  idEqualTo(Id value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'id', value: value),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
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

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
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

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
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

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
  maxPageIndexEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'maxPageIndex', value: value),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
  maxPageIndexGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'maxPageIndex',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
  maxPageIndexLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'maxPageIndex',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
  maxPageIndexBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'maxPageIndex',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
  pagesReadEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'pagesRead', value: value),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
  pagesReadGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'pagesRead',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
  pagesReadLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'pagesRead',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
  pagesReadBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'pagesRead',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
  startTimeEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'startTime', value: value),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
  startTimeGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'startTime',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
  startTimeLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'startTime',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
  startTimeBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'startTime',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
  totalPagesEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'totalPages', value: value),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
  totalPagesGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'totalPages',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
  totalPagesLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'totalPages',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterFilterCondition>
  totalPagesBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'totalPages',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }
}

extension ReadingSessionEventQueryObject
    on
        QueryBuilder<
          ReadingSessionEvent,
          ReadingSessionEvent,
          QFilterCondition
        > {}

extension ReadingSessionEventQueryLinks
    on
        QueryBuilder<
          ReadingSessionEvent,
          ReadingSessionEvent,
          QFilterCondition
        > {}

extension ReadingSessionEventQuerySortBy
    on QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QSortBy> {
  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  sortByCompleted() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'completed', Sort.asc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  sortByCompletedDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'completed', Sort.desc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  sortByDurationSec() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'durationSec', Sort.asc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  sortByDurationSecDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'durationSec', Sort.desc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  sortByEndTime() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'endTime', Sort.asc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  sortByEndTimeDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'endTime', Sort.desc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  sortByGid() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'gid', Sort.asc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  sortByGidDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'gid', Sort.desc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  sortByMaxPageIndex() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'maxPageIndex', Sort.asc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  sortByMaxPageIndexDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'maxPageIndex', Sort.desc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  sortByPagesRead() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'pagesRead', Sort.asc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  sortByPagesReadDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'pagesRead', Sort.desc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  sortByStartTime() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'startTime', Sort.asc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  sortByStartTimeDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'startTime', Sort.desc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  sortByTotalPages() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'totalPages', Sort.asc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  sortByTotalPagesDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'totalPages', Sort.desc);
    });
  }
}

extension ReadingSessionEventQuerySortThenBy
    on QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QSortThenBy> {
  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  thenByCompleted() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'completed', Sort.asc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  thenByCompletedDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'completed', Sort.desc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  thenByDurationSec() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'durationSec', Sort.asc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  thenByDurationSecDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'durationSec', Sort.desc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  thenByEndTime() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'endTime', Sort.asc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  thenByEndTimeDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'endTime', Sort.desc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  thenByGid() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'gid', Sort.asc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  thenByGidDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'gid', Sort.desc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  thenById() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.asc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  thenByIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.desc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  thenByMaxPageIndex() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'maxPageIndex', Sort.asc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  thenByMaxPageIndexDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'maxPageIndex', Sort.desc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  thenByPagesRead() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'pagesRead', Sort.asc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  thenByPagesReadDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'pagesRead', Sort.desc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  thenByStartTime() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'startTime', Sort.asc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  thenByStartTimeDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'startTime', Sort.desc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  thenByTotalPages() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'totalPages', Sort.asc);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QAfterSortBy>
  thenByTotalPagesDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'totalPages', Sort.desc);
    });
  }
}

extension ReadingSessionEventQueryWhereDistinct
    on QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QDistinct> {
  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QDistinct>
  distinctByCompleted() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'completed');
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QDistinct>
  distinctByDurationSec() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'durationSec');
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QDistinct>
  distinctByEndTime() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'endTime');
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QDistinct>
  distinctByGid({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'gid', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QDistinct>
  distinctByMaxPageIndex() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'maxPageIndex');
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QDistinct>
  distinctByPagesRead() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'pagesRead');
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QDistinct>
  distinctByStartTime() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'startTime');
    });
  }

  QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QDistinct>
  distinctByTotalPages() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'totalPages');
    });
  }
}

extension ReadingSessionEventQueryProperty
    on QueryBuilder<ReadingSessionEvent, ReadingSessionEvent, QQueryProperty> {
  QueryBuilder<ReadingSessionEvent, int, QQueryOperations> idProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'id');
    });
  }

  QueryBuilder<ReadingSessionEvent, bool, QQueryOperations>
  completedProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'completed');
    });
  }

  QueryBuilder<ReadingSessionEvent, int, QQueryOperations>
  durationSecProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'durationSec');
    });
  }

  QueryBuilder<ReadingSessionEvent, int, QQueryOperations> endTimeProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'endTime');
    });
  }

  QueryBuilder<ReadingSessionEvent, String, QQueryOperations> gidProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'gid');
    });
  }

  QueryBuilder<ReadingSessionEvent, int, QQueryOperations>
  maxPageIndexProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'maxPageIndex');
    });
  }

  QueryBuilder<ReadingSessionEvent, int, QQueryOperations> pagesReadProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'pagesRead');
    });
  }

  QueryBuilder<ReadingSessionEvent, int, QQueryOperations> startTimeProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'startTime');
    });
  }

  QueryBuilder<ReadingSessionEvent, int, QQueryOperations>
  totalPagesProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'totalPages');
    });
  }
}
