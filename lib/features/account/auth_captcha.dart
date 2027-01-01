import 'package:flutter/services.dart';

import '../../core/core_api.dart';
import '../../core/failure_message.dart';

/// The backend requests a human check only on suspicious mail/auth traffic.
/// Solve it in the first-party HTTPS browser flow; retry a pre-handler 428
/// once with the short-lived token. Never retry an already redeemed OAuth code.
Future<dynamic> authCall(CoreCall core, String method, RecordData args) async {
  try {
    return await core(method, args);
  } on CoreFailure catch (error) {
    if (error.status != 428 ||
        !const [
          'register',
          'login',
          'requestVerification',
          'requestPasswordReset',
          'requestEmailChange',
        ].contains(method)) {
      rethrow;
    }
    final token = await const MethodChannel('aniparser/ipc')
        .invokeMethod<String>('solveCaptcha')
        .timeout(const Duration(minutes: 5));
    if (token == null || token.isEmpty || token.length > 2048) {
      throw const CoreFailure('Проверка отменена', 499);
    }
    return core(method, {...args, 'captcha': token});
  }
}
