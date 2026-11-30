import 'package:eros_fe/component/exception/error.dart';
import 'package:eros_fe/utils/cf_verification.dart';

/// Runs a forum avatar action and, when blocked by Cloudflare, lets an explicit
/// completed verification authorize at most one automatic retry.
///
/// Returns `null` when verification is cancelled or incomplete.
Future<T?> runAvatarActionWithCfVerification<T>({
  required Future<T> Function() action,
  required Future<CfVerification?> Function() verify,
  required Future<void> Function(CfVerification) synchronize,
  required void Function() checkAccount,
}) async {
  checkAccount();
  try {
    final result = await action();
    checkAccount();
    return result;
  } on EhError catch (error) {
    if (error.type != EhErrorType.cfBlocked) {
      rethrow;
    }
  }
  checkAccount();
  final verification = await verify();
  checkAccount();
  if (verification == null || !verification.isComplete) {
    return null;
  }
  await synchronize(verification);
  checkAccount();
  final retryResult = await action();
  checkAccount();
  return retryResult;
}

/// An explicit completed verification permits exactly one retry.
Future<bool> uploadAvatarWithVerification({
  required Future<void> Function() upload,
  required Future<CfVerification?> Function() verify,
  required Future<void> Function(CfVerification) synchronize,
  required void Function() checkAccount,
}) async {
  final completed = await runAvatarActionWithCfVerification<bool>(
    action: () async {
      await upload();
      return true;
    },
    verify: verify,
    synchronize: synchronize,
    checkAccount: checkAccount,
  );
  return completed == true;
}
