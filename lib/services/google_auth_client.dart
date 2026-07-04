import 'package:http/http.dart' as http;

// Wraps a normal http.Client, but stamps every outgoing request
// with the auth headers Google gave us after sign-in.
class GoogleAuthClient extends http.BaseClient {
  final Map<String, String> _headers;
  final http.Client _client = http.Client();

  GoogleAuthClient(this._headers);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers.addAll(_headers);
    return _client.send(request);
  }
}