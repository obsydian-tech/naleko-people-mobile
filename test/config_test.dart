import 'package:flutter_test/flutter_test.dart';
import 'package:people_mobile/config/app_config.dart';

void main() {
  test('a build with no addresses says which are missing', () {
    final config = AppConfig.fromEnvironment();
    expect(config.isComplete, false);
    expect(config.missing, contains('API_BASE_URL'));
  });
}
