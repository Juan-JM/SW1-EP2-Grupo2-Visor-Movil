import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Pide audio al servicio de voz de la PC (Piper, `es_MX-claude-high`), el mismo
/// que usa la web. Se arranca con `npm run voice` en CodeP2.

/// `--dart-define=VOICE_URL=http://<ip>:8770` si la voz no corre en la misma
/// máquina que el servidor.
const _fixedVoiceUrl = String.fromEnvironment('VOICE_URL');

/// En la nube (https) nginx publica la voz en `/voz`; en una PC de la red local
/// está en el puerto 8770.
String voiceServiceUrl(String serverUrl, {String fixed = _fixedVoiceUrl}) {
  if (fixed.isNotEmpty) return fixed.replaceAll(RegExp(r'/+$'), '');
  final server = Uri.parse(serverUrl);
  if (server.scheme == 'https') return '${serverUrl.replaceAll(RegExp(r'/+$'), '')}/voz';
  return Uri(scheme: 'http', host: server.host, port: 8770).toString();
}

/// Parte el texto en frases para empezar a hablar sin esperar el audio completo.
List<String> splitForSpeech(String text, {int maxChars = 180}) {
  final chunks = <String>[];

  for (final match in RegExp(r'[^.!?;:\n]+[.!?;:]*').allMatches(text)) {
    var rest = match.group(0)!.trim();

    while (rest.length > maxChars) {
      final space = rest.lastIndexOf(' ', maxChars);
      final at = space > 0 ? space : maxChars;
      chunks.add(rest.substring(0, at).trim());
      rest = rest.substring(at).trim();
    }
    if (rest.isNotEmpty) chunks.add(rest);
  }
  return chunks;
}

/// El WAV de una frase, o null si el servicio no responde.
Future<Uint8List?> fetchSpeech(
  http.Client client,
  String serviceUrl,
  String text, {
  String? token,
  Duration timeout = const Duration(seconds: 6),
}) async {
  try {
    final response = await client
        .post(
          Uri.parse('$serviceUrl/tts'),
          // En la nube `/voz` exige una sesión: la app se identifica con su token.
          headers: {'Content-Type': 'application/json', if (token != null) 'Authorization': 'Bearer $token'},
          body: jsonEncode({'text': text}),
        )
        .timeout(timeout);
    return response.statusCode == 200 ? response.bodyBytes : null;
  } catch (_) {
    return null;
  }
}
