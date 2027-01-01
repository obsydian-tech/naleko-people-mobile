import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:people_mobile/device/lock.dart';

class _Phone extends Fake implements LocalAuthentication {
  _Phone(this.answer);

  final Future<bool> Function() answer;
  Map<Symbol, dynamic>? asked;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #authenticate) {
      asked = invocation.namedArguments;
      return answer();
    }
    return super.noSuchMethod(invocation);
  }
}

void main() {
  test('only face or fingerprint is asked for', () async {
    final phone = _Phone(() async => true);
    expect(await BiometricLock(phone).unlock(), isTrue);
    expect(phone.asked![#biometricOnly], isTrue);
  });

  test(
    'a Show uses its own words, and does not carry on after leaving',
    () async {
      final phone = _Phone(() async => true);
      await BiometricLock(phone)
          .unlock(reason: 'Show your number', carryOnAway: false);
      expect(phone.asked![#localizedReason], 'Show your number');
      expect(phone.asked![#persistAcrossBackgrounding], isFalse);
      // Face or fingerprint only, in every case.
      expect(phone.asked![#biometricOnly], isTrue);
    },
  );

  test('the app\'s own unlock keeps today\'s words and behaviour', () async {
    final phone = _Phone(() async => true);
    await BiometricLock(phone).unlock();
    expect(phone.asked![#localizedReason], 'Open Naleko People');
    expect(phone.asked![#persistAcrossBackgrounding], isTrue);
  });

  test('before an ID opens only face or fingerprint counts', () async {
    final phone = _Phone(() async => true);
    expect(await BiometricLock(phone).confirm(), isTrue);
    expect(phone.asked![#biometricOnly], isTrue);
    expect(await const NoLock().confirm(), isTrue);
  });

  test('a failed check before an ID does not open', () async {
    expect(await BiometricLock(_Phone(() async => false)).confirm(), isFalse);
    expect(
      await BiometricLock(
        _Phone(
          () async => throw LocalAuthException(
            code: LocalAuthExceptionCode.noCredentialsSet,
          ),
        ),
      ).confirm(),
      isFalse,
    );
  });

  test('a failed or cancelled check does not open', () async {
    expect(await BiometricLock(_Phone(() async => false)).unlock(), isFalse);
  });

  for (final code in LocalAuthExceptionCode.values) {
    test('${code.name} does not open and does not throw', () async {
      final phone = _Phone(() async => throw LocalAuthException(code: code));
      expect(await BiometricLock(phone).unlock(), isFalse);
    });
  }
}
