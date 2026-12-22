import 'dart:convert';
import 'dart:io';

/// Gets JSON from a public service. Throws when that fails.
Future<Object?> fetchJson(Uri uri) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10)
    ..userAgent = 'moto_companion/0.1';
  try {
    final res = await (await client.getUrl(uri))
        .close()
        .timeout(const Duration(seconds: 20));
    final body = await res
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) {
      throw HttpException('status ${res.statusCode}');
    }
    return jsonDecode(body);
  } finally {
    client.close(force: true);
  }
}
