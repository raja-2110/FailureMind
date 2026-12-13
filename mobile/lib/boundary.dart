import 'dart:convert';

Future<dynamic> readServerJson(Stream<List<int>> stream) async {
  final bytes = <int>[];
  await for (final chunk in stream) {
    if (bytes.length + chunk.length > 262144) {
      throw const FormatException('Server response too large');
    }
    bytes.addAll(chunk);
  }
  return jsonDecode(utf8.decode(bytes));
}

bool sameConversation(String? origin, Uri destination) =>
    origin == null || origin == destination.origin;
