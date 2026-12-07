import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Secure key-value storage for translator API credentials.
///
/// Plaintext secrets must NEVER be persisted into Hive, Isar, logs, or error
/// payloads; settings only hold opaque `secretRef` identifiers.
abstract interface class SecretStore {
  Future<void> write(String secretRef, String secret);

  Future<String?> read(String secretRef);

  Future<void> delete(String secretRef);
}

/// Platform keychain/keystore backed [SecretStore].
///
/// R3: Configures `MacOsOptions(usesDataProtectionKeychain: false)` to prevent
/// `-34018` entitlement failures on unsigned or ad-hoc macOS builds.
class SecureSecretStore implements SecretStore {
  SecureSecretStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage(mOptions: macOsOptions);

  static const String _keyPrefix = 'eros_translate_secret:';

  static const MacOsOptions macOsOptions = MacOsOptions(
    usesDataProtectionKeychain: false,
  );

  final FlutterSecureStorage _storage;

  String _storageKey(String secretRef) => '$_keyPrefix$secretRef';

  @override
  Future<void> write(String secretRef, String secret) => _storage.write(
    key: _storageKey(secretRef),
    value: secret,
    mOptions: macOsOptions,
  );

  @override
  Future<String?> read(String secretRef) =>
      _storage.read(key: _storageKey(secretRef), mOptions: macOsOptions);

  @override
  Future<void> delete(String secretRef) =>
      _storage.delete(key: _storageKey(secretRef), mOptions: macOsOptions);
}

/// In-memory [SecretStore] for deterministic unit tests.
class InMemorySecretStore implements SecretStore {
  final Map<String, String> _secrets = {};

  @override
  Future<void> write(String secretRef, String secret) async {
    _secrets[secretRef] = secret;
  }

  @override
  Future<String?> read(String secretRef) async => _secrets[secretRef];

  @override
  Future<void> delete(String secretRef) async {
    _secrets.remove(secretRef);
  }

  /// Exposes keys only (never secret values) for test assertions.
  Set<String> get storedRefs => Set.unmodifiable(_secrets.keys);
}

/// Scrubs any known secret strings from diagnostic text before logging.
String redactSecrets(String text, Iterable<String?> secrets) {
  var result = text;
  for (final secret in secrets) {
    if (secret != null && secret.length >= 4) {
      result = result.replaceAll(secret, '[REDACTED]');
    }
  }
  return result;
}
