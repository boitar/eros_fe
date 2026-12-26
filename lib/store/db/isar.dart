import 'package:isar_community/isar.dart';

import '../../annual_report/data/entities/annual_report_entities.dart';
import '../../index.dart';
import '../../translate/store/translation_entities.dart';
import 'entity/gallery_image_task.dart';
import 'entity/gallery_task.dart';
import 'entity/tag_translat.dart';
import 'entity/tag_translate_info.dart';
import 'entity/view_history.dart';

final List<CollectionSchema<dynamic>> schemas = [
  ViewHistorySchema,
  TagTranslatSchema,
  GalleryTaskSchema,
  GalleryImageTaskSchema,
  TagTranslateInfoSchema,
  TranslationLayerEntitySchema,
  GalleryTranslatePrefEntitySchema,
  CloudFavoriteRecordSchema,
  AnnualReportSyncMetaSchema,
  ReadingSessionEventSchema,
];

Future<Isar> openIsar() async {
  final dirPath = Global.appSupportPath;

  final isar = await Isar.open(
    schemas,
    directory: dirPath,
  );

  return isar;
}
