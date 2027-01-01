import '../api/api_client.dart';

/// The two phone routes (NH-527): say which phone to send alerts to, and stop
/// sending to it. The company and the person are never sent; the server reads
/// them from the sign-in.
class PhonesApi {
  PhonesApi(this.client);

  final ApiClient client;

  Future<void> register(String token, String service) async {
    await client.putJson('/v1/me/phones', {'token': token, 'service': service});
  }

  Future<void> remove(String token) async {
    await client.postJson('/v1/me/phones/remove', {'token': token});
  }
}
