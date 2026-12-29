import '../core/errors.dart';
import '../core/validate.dart';

/// Limits on codes, kept while the app is open. They save the customer from
/// needless SMS and guesses. The server has its own limits and expiry, which
/// nobody can get around by restarting the app.
class OtpLimits {
  OtpLimits({DateTime Function()? now}) : _now = now ?? DateTime.now;
  final DateTime Function() _now;
  final _byNumber = <String, _Codes>{};

  static const wait = Duration(seconds: 60);
  static const life = Duration(minutes: 10);
  static const maxSent = 5;
  static const maxWrong = 5;

  _Codes _of(String phone) {
    final c = _byNumber[mobileDigits(phone) ?? phone] ??= _Codes();
    c.sent.removeWhere((t) => _now().difference(t) > const Duration(hours: 1));
    return c;
  }

  /// Seconds until another code can be asked for.
  int waitFor(String phone) {
    final last = _of(phone).sent.lastOrNull;
    if (last == null) return 0;
    final left = wait - _now().difference(last);
    return left.isNegative ? 0 : (left.inMilliseconds / 1000).ceil();
  }

  /// Whether the last code can still be typed in.
  bool canEnter(String phone) {
    final c = _of(phone);
    return !c.used && c.sent.isNotEmpty && c.wrong < maxWrong && _now().difference(c.sent.last) < life;
  }

  bool tooMany(String phone) => _of(phone).sent.length >= maxSent;

  /// Asks for a code, unless one was sent a moment ago.
  Future<void> send(String phone, Future<void> Function() ask) async {
    final s = waitFor(phone);
    if (s > 0) {
      if (canEnter(phone)) return;
      throw ApiException('Please wait $s seconds before you ask for a new code.', kind: ApiFailure.rejected, code: 'OTP_WAIT');
    }
    if (tooMany(phone)) throw const ApiException('We have sent several codes to this number. Please try again in an hour, or contact TIFBOX support.', kind: ApiFailure.rejected, code: 'OTP_LIMIT');
    await ask();
    _of(phone)
      ..sent.add(_now())
      ..used = false
      ..wrong = 0;
  }

  /// Checks a code, counting wrong ones.
  Future<void> verify(String phone, String code, Future<void> Function() check) async {
    final c = _of(phone);
    if (Check.code(code) case final bad?) throw ApiException(bad, kind: ApiFailure.rejected, code: 'BAD_CODE');
    if (c.wrong >= maxWrong) throw const ApiException('Too many wrong codes. Please ask for a new one.', kind: ApiFailure.rejected, code: 'OTP_LOCKED');
    if (c.sent.isNotEmpty && _now().difference(c.sent.last) >= life) throw const ApiException('This code has expired. Please ask for a new one.', kind: ApiFailure.rejected, code: 'OTP_EXPIRED');
    try {
      await check();
      c.used = true;
    } on ApiException catch (e) {
      if (e.code != 'otp_expired' && e.code != 'BAD_CODE') rethrow;
      final left = maxWrong - ++c.wrong;
      throw ApiException(
        left == 0 ? 'Too many wrong codes. Please ask for a new one.' : 'That code is wrong or too old. You have $left ${left == 1 ? 'try' : 'tries'} left.',
        kind: ApiFailure.rejected,
        code: left == 0 ? 'OTP_LOCKED' : 'BAD_CODE',
      );
    }
  }
}

class _Codes {
  final sent = <DateTime>[];
  int wrong = 0;
  bool used = false;
}
