import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:eros_fe/translate/store/layer_repository.dart';
import 'package:eros_fe/translate/store/patch_store.dart';
import 'package:eros_fe/translate/store/secret_store.dart';
import 'package:eros_fe/translate/store/settings_store.dart';
import 'package:eros_fe/translate/translate.dart';
import 'package:flutter_test/flutter_test.dart';

const _box = Rect.fromLTRB(0.2, 0.2, 0.6, 0.6);

TranslationLayer _sampleLayer({DateTime? updatedAt}) => TranslationLayer(
  imageKey: 'eh:0123456789',
  gid: '42',
  ser: 1,
  imageWidth: 800,
  imageHeight: 1200,
  detectorId: 'ogkalu-rtdetr-v4s-int8',
  ocrId: 'manga-ocr-onnx-v1',
  sourceLang: 'ja',
  bubbles: const [
    TranslationBubble(
      id: 'b0',
      order: 0,
      kind: BubbleKind.dialogue,
      textBox: _box,
      orientation: TextOrientation.vertical,
      sourceText: 'おはよう',
    ),
    TranslationBubble(
      id: 'b1',
      order: 1,
      kind: BubbleKind.narration,
      textBox: _box,
      orientation: TextOrientation.horizontal,
      sourceText: '朝',
    ),
  ],
  updatedAt: updatedAt ?? DateTime.utc(2026, 12, 3),
);

void main() {
  test('LayerRepository separates keys, preserves history, rollback and pin protection', () async {
    final repo = InMemoryLayerRepository();
    await repo.saveLayer(_sampleLayer());

    const sysKey = 'system:v1:-:zh-Hans';
    const gooKey = 'google:v1:-:zh-Hans';

    await repo.upsertSourceVersion(
      'eh:0123456789',
      resultKey: sysKey,
      sourceId: 'system',
      version: TranslationVersion(
        texts: const {'b0': '早安 v1', 'b1': '早晨 v1'},
        createdAt: DateTime.utc(2026, 12, 3, 1),
        ocrRevisions: const {'b0': 0, 'b1': 0},
      ),
    );
    await repo.upsertSourceVersion(
      'eh:0123456789',
      resultKey: sysKey,
      sourceId: 'system',
      version: TranslationVersion(
        texts: const {'b0': '早安 v2', 'b1': '早晨 v2'},
        createdAt: DateTime.utc(2026, 12, 3, 2),
        ocrRevisions: const {'b0': 0, 'b1': 0},
      ),
    );
    await repo.upsertSourceVersion(
      'eh:0123456789',
      resultKey: gooKey,
      sourceId: 'google',
      version: TranslationVersion(
        texts: const {'b0': '谷歌早安', 'b1': '谷歌早晨'},
        createdAt: DateTime.utc(2026, 12, 3, 3),
        ocrRevisions: const {'b0': 0, 'b1': 0},
      ),
    );

    // Pin b0 with user edit; verify page retranslate/switch does not overwrite it.
    await repo.pinBubble(
      'eh:0123456789',
      const BubblePin(bubbleId: 'b0', editedText: '手动精修早安'),
    );

    var layer = (await repo.getLayer('eh:0123456789'))!;
    expect(layer.results[sysKey]!.versions, hasLength(2));
    expect(layer.results[sysKey]!.current, 1);
    expect(layer.textFor('b0', gooKey), '手动精修早安');
    expect(layer.textFor('b1', gooKey), '谷歌早晨');
    expect(layer.textFor('b1', sysKey), '早晨 v2');

    // Roll back system result to version 0.
    await repo.selectSourceVersion(
      'eh:0123456789',
      resultKey: sysKey,
      version: 0,
    );
    layer = (await repo.getLayer('eh:0123456789'))!;
    expect(layer.textFor('b1', sysKey), '早晨 v1');

    // Unpin restores b0 to active source.
    await repo.unpinBubble('eh:0123456789', 'b0');
    layer = (await repo.getLayer('eh:0123456789'))!;
    expect(layer.textFor('b0', sysKey), '早安 v1');

    // OCR re-recognition increments ocrRevision.
    await repo.updateBubbleOcr(
      'eh:0123456789',
      bubbleId: 'b0',
      sourceText: 'おはようございます',
    );
    layer = (await repo.getLayer('eh:0123456789'))!;
    expect(layer.bubbles.first.ocrRevision, 1);
    expect(layer.bubbles.first.sourceText, 'おはようございます');
  });

  test(
    'LayerRepository prunes expired entries according to retention policy',
    () async {
      final repo = InMemoryLayerRepository();
      final now = DateTime.utc(2026, 12, 20);
      await repo.saveLayer(_sampleLayer(updatedAt: DateTime.utc(2026, 12, 1)));
      await repo.saveLayer(
        _sampleLayer(updatedAt: DateTime.utc(2026, 12, 18))
            .copyWith(imageKey: 'eh:aaaaaaaaaa', gid: '99'),
      );

      final foreverPruned = await repo.pruneExpired(
        CacheRetention.forever,
        now: now,
      );
      expect(foreverPruned, isEmpty);

      final d7Pruned = await repo.pruneExpired(CacheRetention.d7, now: now);
      expect(d7Pruned, ['42']);
      expect(await repo.getLayer('eh:0123456789'), isNull);
      expect(await repo.getLayer('eh:aaaaaaaaaa'), isNotNull);
    },
  );

  test(
    'PatchStore writes PNG patches, rejects traversal, tracks bytes and prunes',
    () async {
      final tempDir = await Directory.systemTemp.createTemp('patch_store_test');
      addTearDown(() => tempDir.delete(recursive: true));

      final store = PatchStore(tempDir.path);
      final bytes = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1, 2, 3, 4]);
      final rel = await store.savePatch(
        gid: '42',
        imageKey: 'eh:0123456789',
        bubbleId: 'b0',
        pngBytes: bytes,
      );
      expect(rel, endsWith('.png'));
      expect(await store.readPatchBytes(rel), bytes);
      expect(await store.totalBytes(), bytes.length);

      expect(() => store.resolvePath('../escape.png'), throwsArgumentError);

      final rel2 = await store.savePatch(
        gid: '42',
        imageKey: 'eh:0123456789',
        bubbleId: 'b1',
        pngBytes: bytes,
      );
      await store.pruneGalleryPatches('42', {rel});
      expect(await store.readPatchBytes(rel), isNotNull);
      expect(await store.readPatchBytes(rel2), isNull);

      await store.deleteGallery('42');
      expect(await store.totalBytes(), 0);
    },
  );

  test('SecretStore macOS options disable data protection keychain (R3) and redact secrets', () async {
    expect(SecureSecretStore.macOsOptions.usesDataProtectionKeychain, isFalse);

    final secrets = InMemorySecretStore();
    const rawKey = 'sk-super-secret-value-12345';
    await secrets.write('key:custom-1', rawKey);
    expect(await secrets.read('key:custom-1'), rawKey);

    final settingsStore = InMemorySettingsStore();
    await settingsStore.save(
      ImageTranslateSettings(
        customSources: [
          TranslateSourceConfig(
            id: 'custom:1',
            kind: TranslateSourceKind.openAiCompatible,
            displayName: 'Test LLM',
            builtin: false,
            cost: TranslateCostTier.paid,
            endpoint: Uri.https('api.example.test', '/v1'),
            secretRef: 'key:custom-1',
          ),
        ],
      ),
    );
    expect(settingsStore.lastSavedJson, isNot(contains(rawKey)));
    expect(
      redactSecrets('Auth error for $rawKey on host', [rawKey]),
      'Auth error for [REDACTED] on host',
    );
  });

  test('LayerRepository serializes concurrent read-modify-write updates on the same imageKey with zero lost updates', () async {
    final repo = InMemoryLayerRepository(
      artificialDelay: const Duration(milliseconds: 15),
    );
    await repo.saveLayer(_sampleLayer());

    const sysKey = 'system:v1:-:zh-Hans';
    const gooKey = 'google:v1:-:zh-Hans';

    // Concurrent upserts of two different sources + pin on the exact same imageKey.
    await Future.wait([
      repo.upsertSourceVersion(
        'eh:0123456789',
        resultKey: sysKey,
        sourceId: 'system',
        version: TranslationVersion(
          texts: const {'b0': '系统并发译', 'b1': '系统朝'},
          createdAt: DateTime.utc(2026, 12, 3, 4),
          ocrRevisions: const {'b0': 0, 'b1': 0},
        ),
      ),
      repo.upsertSourceVersion(
        'eh:0123456789',
        resultKey: gooKey,
        sourceId: 'google',
        version: TranslationVersion(
          texts: const {'b0': '谷歌并发译', 'b1': '谷歌朝'},
          createdAt: DateTime.utc(2026, 12, 3, 5),
          ocrRevisions: const {'b0': 0, 'b1': 0},
        ),
      ),
      repo.pinBubble(
        'eh:0123456789',
        const BubblePin(bubbleId: 'b0', editedText: '并发手改'),
      ),
    ]);

    final layer = (await repo.getLayer('eh:0123456789'))!;
    expect(layer.results.keys, containsAll([sysKey, gooKey]));
    expect(layer.results[sysKey]!.currentVersion.texts['b0'], '系统并发译');
    expect(layer.results[gooKey]!.currentVersion.texts['b0'], '谷歌并发译');
    expect(layer.pins['b0']?.editedText, '并发手改');
  });

  test('resolveFreshBubbleText invalidates stale ocrRevision while preserving manual editedText', () async {
    final repo = InMemoryLayerRepository();
    await repo.saveLayer(_sampleLayer());

    const sysKey = 'system:v1:-:zh-Hans';
    await repo.upsertSourceVersion(
      'eh:0123456789',
      resultKey: sysKey,
      sourceId: 'system',
      version: TranslationVersion(
        texts: const {'b0': '旧OCR译文', 'b1': '旧旁白'},
        createdAt: DateTime.utc(2026, 12, 3, 1),
        ocrRevisions: const {'b0': 0, 'b1': 0},
      ),
    );

    // Increment ocrRevision for b0.
    await repo.updateBubbleOcr(
      'eh:0123456789',
      bubbleId: 'b0',
      sourceText: '新OCR原文',
    );
    var layer = (await repo.getLayer('eh:0123456789'))!;
    final b0 = layer.bubbles.firstWhere((b) => b.id == 'b0');
    final b1 = layer.bubbles.firstWhere((b) => b.id == 'b1');

    // b0 translation from ocrRevision 0 is now stale -> null; b1 remains fresh.
    expect(resolveFreshBubbleText(layer, b0, sysKey), isNull);
    expect(resolveFreshBubbleText(layer, b1, sysKey), '旧旁白');
    expect(staleBubbleIdsFor(layer, sysKey), ['b0']);

    // Manual editedText still takes highest priority even when ocrRevision changed.
    await repo.pinBubble(
      'eh:0123456789',
      const BubblePin(bubbleId: 'b0', editedText: '手动保留译文'),
    );
    layer = (await repo.getLayer('eh:0123456789'))!;
    expect(resolveFreshBubbleText(layer, b0, sysKey), '手动保留译文');
    expect(staleBubbleIdsFor(layer, sysKey), isEmpty);
  });

  test('saveLayer with stale render snapshot preserves higher ocrRevision while adopting new patch metadata', () async {
    final repo = InMemoryLayerRepository(
      artificialDelay: const Duration(milliseconds: 10),
    );
    final initial = _sampleLayer(updatedAt: DateTime.utc(2026, 12, 3, 1));
    await repo.saveLayer(initial);

    // Build a stale render snapshot (ocrRevision 0, old sourceText) that adds patch metadata.
    final renderSnapshot = initial.copyWith(
      bubbles: [
        TranslationBubble(
          id: initial.bubbles[0].id,
          order: initial.bubbles[0].order,
          kind: initial.bubbles[0].kind,
          textBox: initial.bubbles[0].textBox,
          orientation: initial.bubbles[0].orientation,
          sourceText: initial.bubbles[0].sourceText,
          ocrRevision: 0,
          patchFile: '42/patch_b0.png',
          patchRect: const Rect.fromLTRB(0.18, 0.18, 0.62, 0.62),
        ),
        initial.bubbles[1],
      ],
      updatedAt: DateTime.utc(2026, 12, 3, 1, 30),
    );

    // Concurrently update OCR (bumping ocrRevision -> 1) and save stale render patch.
    await Future.wait([
      repo.updateBubbleOcr(
        initial.imageKey,
        bubbleId: 'b0',
        sourceText: '重新识别的新原文',
      ),
      repo.saveLayer(renderSnapshot),
    ]);

    final merged = (await repo.getLayer(initial.imageKey))!;
    final b0 = merged.bubbles.firstWhere((b) => b.id == 'b0');
    expect(b0.ocrRevision, 1);
    expect(b0.sourceText, '重新识别的新原文');
    expect(b0.patchFile, '42/patch_b0.png');
    expect(b0.patchRect, const Rect.fromLTRB(0.18, 0.18, 0.62, 0.62));
  });

  test('saveLayer with stale snapshot never overwrites newer or longer results for the same resultKey', () async {
    final repo = InMemoryLayerRepository(
      artificialDelay: const Duration(milliseconds: 10),
    );
    const sysKey = 'system:v1:-:zh-Hans';
    final initial = _sampleLayer(updatedAt: DateTime.utc(2026, 12, 3, 1));
    await repo.saveLayer(initial);

    // First version persisted.
    final afterV1 = (await repo.upsertSourceVersion(
      initial.imageKey,
      resultKey: sysKey,
      sourceId: 'system',
      version: TranslationVersion(
        texts: const {'b0': '早安 v1', 'b1': '早晨 v1'},
        createdAt: DateTime.utc(2026, 12, 3, 2),
        ocrRevisions: const {'b0': 0, 'b1': 0},
      ),
    ))!;

    // Concurrently upsert v2 AND save the older v1 snapshot (e.g., renderLayer).
    await Future.wait([
      repo.upsertSourceVersion(
        initial.imageKey,
        resultKey: sysKey,
        sourceId: 'system',
        version: TranslationVersion(
          texts: const {'b0': '早安 v2', 'b1': '早晨 v2'},
          createdAt: DateTime.utc(2026, 12, 3, 3),
          ocrRevisions: const {'b0': 0, 'b1': 0},
        ),
      ),
      repo.saveLayer(afterV1),
    ]);

    final merged = (await repo.getLayer(initial.imageKey))!;
    final res = merged.results[sysKey]!;
    expect(res.versions, hasLength(2));
    expect(res.current, 1);
    expect(res.currentVersion.texts['b0'], '早安 v2');

    // Also verify same-version-count newer timestamp wins over older timestamp.
    final newerSameCount = initial.copyWith(
      results: {
        'google:v1:-:zh-Hans': TranslationSourceResult(
          resultKey: 'google:v1:-:zh-Hans',
          sourceId: 'google',
          versions: [
            TranslationVersion(
              texts: const {'b0': '较新谷歌', 'b1': '较新朝'},
              createdAt: DateTime.utc(2026, 12, 3, 5),
              ocrRevisions: const {'b0': 0, 'b1': 0},
            ),
          ],
          current: 0,
        ),
      },
      updatedAt: DateTime.utc(2026, 12, 3, 5),
    );
    final olderSameCount = initial.copyWith(
      results: {
        'google:v1:-:zh-Hans': TranslationSourceResult(
          resultKey: 'google:v1:-:zh-Hans',
          sourceId: 'google',
          versions: [
            TranslationVersion(
              texts: const {'b0': '较旧谷歌', 'b1': '较旧朝'},
              createdAt: DateTime.utc(2026, 12, 3, 4),
              ocrRevisions: const {'b0': 0, 'b1': 0},
            ),
          ],
          current: 0,
        ),
      },
      updatedAt: DateTime.utc(2026, 12, 3, 4),
    );
    await repo.saveLayer(newerSameCount);
    await repo.saveLayer(olderSameCount);

    final afterSameCount = (await repo.getLayer(initial.imageKey))!;
    expect(
      afterSameCount.results['google:v1:-:zh-Hans']!.currentVersion.texts['b0'],
      '较新谷歌',
    );
  });

  test('saveLayer with newer updatedAt from stale render snapshot never overwrites user pinBubble edits', () async {
    final repo = InMemoryLayerRepository(
      artificialDelay: const Duration(milliseconds: 10),
    );
    final initial = _sampleLayer(updatedAt: DateTime.utc(2026, 12, 3, 1))
        .copyWith(
          pins: const {'b0': BubblePin(bubbleId: 'b0', editedText: '旧手改译文')},
        );
    await repo.saveLayer(initial);

    // 1. Render task captures an older snapshot before the user edits b0 & b1.
    final staleRenderSnapshot = (await repo.getLayer(initial.imageKey))!;

    // 2. User edits b0 and pins b1 via dedicated atomic pinBubble calls.
    await repo.pinBubble(
      initial.imageKey,
      const BubblePin(bubbleId: 'b0', editedText: '用户最新精修译文'),
    );
    await repo.pinBubble(
      initial.imageKey,
      const BubblePin(bubbleId: 'b1', editedText: '用户新增旁白手改'),
    );

    // 3. Render task finishes LATER with a newer updatedAt (e.g. DateTime.now()
    //    after render completes) carrying the stale snapshot's pins and a new patchFile.
    final lateRenderSave = staleRenderSnapshot.copyWith(
      bubbles: [
        TranslationBubble(
          id: initial.bubbles[0].id,
          order: initial.bubbles[0].order,
          kind: initial.bubbles[0].kind,
          textBox: initial.bubbles[0].textBox,
          orientation: initial.bubbles[0].orientation,
          sourceText: initial.bubbles[0].sourceText,
          patchFile: '42/late_patch_b0.png',
          patchRect: const Rect.fromLTRB(0.2, 0.2, 0.6, 0.6),
        ),
        initial.bubbles[1],
      ],
      updatedAt: DateTime.now().toUtc().add(const Duration(seconds: 30)),
    );
    await repo.saveLayer(lateRenderSave);

    final merged = (await repo.getLayer(initial.imageKey))!;
    expect(merged.pins['b0']?.editedText, '用户最新精修译文');
    expect(merged.pins['b1']?.editedText, '用户新增旁白手改');
    expect(
      merged.bubbles.firstWhere((b) => b.id == 'b0').patchFile,
      '42/late_patch_b0.png',
    );
  });

  test('saveLayer with stale render snapshot never resurrects a pin removed by unpinBubble', () async {
    final repo = InMemoryLayerRepository(
      artificialDelay: const Duration(milliseconds: 10),
    );
    final initial = _sampleLayer(updatedAt: DateTime.utc(2026, 12, 3, 1))
        .copyWith(
          pins: const {'b0': BubblePin(bubbleId: 'b0', editedText: '将被撤销的手改')},
        );
    await repo.saveLayer(initial);

    // 1. Render task captures snapshot while b0 is still pinned.
    final staleRenderSnapshot = (await repo.getLayer(initial.imageKey))!;

    // 2. User unpins b0 via dedicated atomic unpinBubble.
    await repo.unpinBubble(initial.imageKey, 'b0');
    expect((await repo.getLayer(initial.imageKey))!.pins, isEmpty);

    // 3. Stale render snapshot finishes later and calls saveLayer -> must NOT
    //    resurrect the removed b0 pin while still persisting patch metadata.
    final lateRenderSave = staleRenderSnapshot.copyWith(
      bubbles: [
        TranslationBubble(
          id: initial.bubbles[0].id,
          order: initial.bubbles[0].order,
          kind: initial.bubbles[0].kind,
          textBox: initial.bubbles[0].textBox,
          orientation: initial.bubbles[0].orientation,
          sourceText: initial.bubbles[0].sourceText,
          patchFile: '42/unpin_patch_b0.png',
          patchRect: const Rect.fromLTRB(0.2, 0.2, 0.6, 0.6),
        ),
        initial.bubbles[1],
      ],
      updatedAt: DateTime.now().toUtc().add(const Duration(seconds: 30)),
    );
    await repo.saveLayer(lateRenderSave);

    final merged = (await repo.getLayer(initial.imageKey))!;
    expect(merged.pins.containsKey('b0'), isFalse);
    expect(
      merged.bubbles.firstWhere((b) => b.id == 'b0').patchFile,
      '42/unpin_patch_b0.png',
    );
  });
}
