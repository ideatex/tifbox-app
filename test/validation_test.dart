// The rules for everything people type, and the limits on codes.
import 'package:flutter_test/flutter_test.dart';
import 'package:tifbox/core/errors.dart';
import 'package:tifbox/core/validate.dart';
import 'package:tifbox/data/otp.dart';

void main() {
  group('Fields', () {
    test('a mobile number, however it is written', () {
      for (final v in ['9876543210', '+91 98765 43210', '09876543210', '0091-98765-43210', '(98765) 43210', '91 9876543210']) {
        expect(mobileDigits(v), '9876543210', reason: v);
        expect(Check.mobile(v), isNull, reason: v);
      }
      for (final v in [null, '', '   ', '98765', '5876543210', '98765432101', '9876543210x', '+1 9876543210']) {
        expect(Check.mobile(v), isNotNull, reason: '$v');
      }
      expect(mobileText('919876543210'), '+91 98765 43210');
      expect(mobileText(''), '');
    });

    test('names in any script, but only names', () {
      for (final v in ['Asha', 'Aarav Sharma', "D'Souza", 'A. K. Rao', 'आरव शर्मा', 'José-María', '  Asha   Rao ']) {
        expect(Check.name(v), isNull, reason: v);
      }
      for (final v in [null, '', ' ', 'A', '...', 'R2D2', '<b>Asha</b>', 'asha@x.in', 'New User', '😀😀', 'a' * 61]) {
        expect(Check.name(v), isNotNull, reason: '$v');
      }
      expect(tidy('  Asha   Rao '), 'Asha Rao');
    });

    test('email, address, pincode, message and code', () {
      expect([null, '', 'a@b.co', 'asha.rao+1@mail.example.in'].map(Check.email), everyElement(isNull));
      expect(['asha', 'asha@', '@x.in', 'a b@x.in', 'a@x', 'a@x..in', '${'a' * 120}@x.in'].map(Check.email), everyElement(isNotNull));
      expect(['12, MG Road', 'Flat 4B, Rose Tower'].map(Check.address), everyElement(isNull));
      expect([null, '', '12', '12 / 34', 'a' * 201].map(Check.address), everyElement(isNotNull));
      expect(['', '302017'].map(Check.pincode), everyElement(isNull));
      expect(['012345', '30201', '3020171', 'abcdef'].map(Check.pincode), everyElement(isNotNull));
      expect([Check.message('too short'), Check.message('x' * 1001), Check.code('12345'), Check.code('12a456')], everyElement(isNotNull));
      expect([Check.message('My tiffin did not come'), Check.code('012345')], everyElement(isNull));
    });

    test('a pasted number keeps its last digits', () {
      String type(String v) => MobileFormatter().formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: v)).text;
      expect(type('+91 98765 43210'), '9876543210');
      expect(type('09876543210'), '9876543210');
      expect(type('98765 4'), '987654');
      expect(type('98765432109'), '9876543210');
    });
  });

  group('Codes', () {
    late DateTime now;
    late OtpLimits o;
    var asked = 0;
    Future<void> send([String p = '9876543210']) => o.send(p, () async => asked++);
    Future<void> check(String code, {bool right = false}) => o.verify('9876543210', code, () async => right ? null : throw const ApiException('no', kind: ApiFailure.rejected, code: 'otp_expired'));
    Matcher refused(String code) => throwsA(isA<ApiException>().having((e) => e.code, 'code', code));

    setUp(() {
      now = DateTime(2027, 1, 1, 12);
      o = OtpLimits(now: () => now);
      asked = 0;
    });

    test('a second code waits a minute, also for the same number written differently', () async {
      await send();
      expect(o.waitFor('+91 98765 43210'), 60);
      await send('+91 98765 43210');
      expect(asked, 1, reason: 'the first code still works, so the customer goes on with it');
      now = now.add(const Duration(seconds: 61));
      await send();
      expect(asked, 2);
      await send('9811111111');
      expect(asked, 3, reason: 'another number has its own clock');
    });

    test('five codes an hour', () async {
      for (var i = 0; i < 5; i++) {
        await send();
        now = now.add(const Duration(minutes: 2));
      }
      await expectLater(send(), refused('OTP_LIMIT'));
      now = now.add(const Duration(hours: 1));
      await send();
      expect(asked, 6);
    });

    test('a code that failed to go out does not count', () async {
      await expectLater(o.send('9876543210', () async => throw const ApiException('offline', kind: ApiFailure.offline)), throwsA(isA<ApiException>()));
      expect(o.waitFor('9876543210'), 0);
    });

    test('five wrong tries, then only a new code helps', () async {
      await send();
      for (var i = 0; i < 4; i++) {
        await expectLater(check('111111'), refused('BAD_CODE'));
      }
      await expectLater(check('111111'), refused('OTP_LOCKED'));
      await expectLater(check('222222', right: true), refused('OTP_LOCKED'));
      now = now.add(const Duration(seconds: 61));
      await send();
      await check('333333', right: true);
    });

    test('a code is too old after ten minutes, and a lost connection is not a wrong try', () async {
      await send();
      for (var i = 0; i < 9; i++) {
        await expectLater(o.verify('9876543210', '111111', () async => throw const ApiException('offline', kind: ApiFailure.offline)), throwsA(isA<ApiException>()));
      }
      expect(o.canEnter('9876543210'), isTrue);
      now = now.add(const Duration(minutes: 10));
      await expectLater(check('111111', right: true), refused('OTP_EXPIRED'));
      expect(o.canEnter('9876543210'), isFalse);
    });
  });
}
