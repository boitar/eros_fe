import 'package:isar_community/isar.dart';

part 'translation_entities.g.dart';

@Collection()
class TranslationLayerEntity {
  TranslationLayerEntity({
    this.id = Isar.autoIncrement,
    required this.imageKey,
    required this.gid,
    required this.ser,
    required this.updatedAtMs,
    required this.payloadJson,
  });

  Id id;

  @Index(unique: true, replace: true)
  String imageKey;

  @Index()
  String gid;

  @Index()
  int ser;

  @Index()
  int updatedAtMs;

  String payloadJson;
}

@Collection()
class GalleryTranslatePrefEntity {
  GalleryTranslatePrefEntity({
    this.id = Isar.autoIncrement,
    required this.gid,
    this.enabled,
    this.sourceId,
    required this.updatedAtMs,
  });

  Id id;

  @Index(unique: true, replace: true)
  String gid;

  bool? enabled;

  String? sourceId;

  @Index()
  int updatedAtMs;
}
