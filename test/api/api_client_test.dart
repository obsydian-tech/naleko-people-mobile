import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:people_mobile/api/api_client.dart';
import 'package:people_mobile/config/app_config.dart';

const _config = AppConfig(
  apiBaseUrl: 'https://api.example.test/',
  cognitoRegion: 'af-south-1',
  cognitoUserPoolId: 'pool',
  cognitoClientId: 'client',
);

void main() {
  test('sends the token and never a company', () async {
    late http.Request seen;
    final client = ApiClient(
      config: _config,
      tokenProvider: () async => 'token-1',
      httpClient: MockClient((request) async {
        seen = request;
        return http.Response('{"ok":true}', 200);
      }),
    );

    final body = await client.getJson('/v1/me/documents');

    expect(body['ok'], true);
    expect(seen.url.toString(), 'https://api.example.test/v1/me/documents');
    expect(seen.headers['Authorization'], 'Bearer token-1');
    expect(seen.url.queryParameters.containsKey('tenant_id'), false);
  });

  test('a refusal becomes an ApiException with the status', () async {
    final client = ApiClient(
      config: _config,
      tokenProvider: () async => null,
      httpClient: MockClient((_) async => http.Response('no', 403)),
    );

    expect(
      client.getJson('/v1/me/documents'),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 403)),
    );
  });

  test('nothing is ever sent to an address that is not https', () async {
    var sent = 0;
    final client = ApiClient(
      config: const AppConfig(
        apiBaseUrl: 'http://api.example.test',
        cognitoRegion: 'r',
        cognitoUserPoolId: 'p',
        cognitoClientId: 'c',
      ),
      tokenProvider: () async => 'token-1',
      httpClient: MockClient((_) async {
        sent++;
        return http.Response('{}', 200);
      }),
    );
    await expectLater(client.getJson('/v1/me'), throwsStateError);
    await expectLater(client.postJson('/v1/me', {}), throwsStateError);
    await expectLater(client.putJson('/v1/me', {}), throwsStateError);
    await expectLater(client.patchJson('/v1/me', {}), throwsStateError);
    await expectLater(client.deleteJson('/v1/me'), throwsStateError);
    expect(sent, 0);
  });
}
