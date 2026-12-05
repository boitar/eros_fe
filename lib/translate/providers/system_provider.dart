import '../contract/engine_ports.dart';
import '../contract/models.dart';
import '../contract/source.dart';

/// Built-in offline system translation provider backed by [NativeTranslateBridge].
///
/// iOS 18+ / macOS 15+: Apple Translation framework.
/// Android: TranslationManager probe + ML Kit on-device translation.
/// Windows: hidden / unsupported.
class SystemProvider implements TranslateProvider {
  SystemProvider(this._bridge);

  static const TranslateSourceConfig defaultConfig = TranslateSourceConfig(
    id: 'system',
    kind: TranslateSourceKind.system,
    displayName: 'System',
    builtin: true,
    cost: TranslateCostTier.offline,
  );

  final NativeTranslateBridge _bridge;

  @override
  TranslateSourceConfig get config => defaultConfig;

  @override
  ResultKey resultKeyFor(String to) => '${config.id}:v1:-:$to';

  @override
  Future<TranslateAvailability> availability({
    required String from,
    required String to,
  }) async {
    final supported = await _bridge.isSupported();
    if (!supported) {
      return const TranslateAvailability(
        TranslateAvailabilityStatus.unsupported,
      );
    }
    return _bridge.availability(from, to);
  }

  @override
  Stream<TranslateChunk> translatePage(
    TranslatePageRequest req, {
    CancelToken? cancel,
  }) async* {
    if (req.segments.isEmpty) {
      return;
    }
    if (cancel?.isCancelled == true) {
      throw const TranslateCancelled();
    }

    final avail = await availability(from: req.from, to: req.to);
    switch (avail.status) {
      case TranslateAvailabilityStatus.needsLanguagePack:
      case TranslateAvailabilityStatus.downloading:
        throw LanguagePackMissing(req.from, req.to);
      case TranslateAvailabilityStatus.unsupported:
        throw UnsupportedPair(req.from, req.to);
      case TranslateAvailabilityStatus.unavailable:
      case TranslateAvailabilityStatus.needsKey:
        throw const SourceUnavailable('System translator is unavailable');
      case TranslateAvailabilityStatus.ready:
        break;
    }

    if (cancel?.isCancelled == true) {
      throw const TranslateCancelled();
    }

    final texts = [for (final s in req.segments) s.text];
    final translated = await _bridge.translateBatch(
      req.from,
      req.to,
      texts,
      shouldDispatch: req.shouldDispatch,
      onRequestDispatched: req.onRequestDispatched,
    );
    if (translated.length != req.segments.length) {
      throw const SourceUnavailable(
        'Native translation returned mismatched segment count',
      );
    }

    for (var i = 0; i < req.segments.length; i++) {
      if (cancel?.isCancelled == true) {
        throw const TranslateCancelled();
      }
      yield TranslateChunk(req.segments[i].bubbleId, translated[i].trim());
    }
  }

  @override
  Future<double?> estimateCostCny(TranslatePageRequest req) async => 0.0;
}
