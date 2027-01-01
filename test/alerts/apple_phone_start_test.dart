import 'package:flutter_test/flutter_test.dart';
import 'package:people_mobile/alerts/alert_phone.dart';

// No binding is started here on purpose: this is the state main() is in when
// it builds the phone, before runApp. A phone built too early made the app
// stay blank on a real iPhone (builds 6 and 7).
void main() {
  test('the phone can be built before the app has started', () {
    expect(ApplePhone.new, returnsNormally);
  });
}
