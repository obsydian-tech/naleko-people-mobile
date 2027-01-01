import 'package:flutter_test/flutter_test.dart';
import 'package:people_mobile/config/app_config.dart';

void main() {
  test('a build with no addresses says which are missing', () {
    final config = AppConfig.fromEnvironment();
    expect(config.isComplete, false);
    expect(config.missing, contains('API_BASE_URL'));
  });

  test('a server address that is not https counts as missing', () {
    AppConfig config(String address) => AppConfig(
      apiBaseUrl: address,
      cognitoRegion: 'r',
      cognitoUserPoolId: 'p',
      cognitoClientId: 'c',
    );
    expect(config('http://api.test').missing, ['API_BASE_URL']);
    expect(config('https://api.test').missing, isEmpty);
  });
}
