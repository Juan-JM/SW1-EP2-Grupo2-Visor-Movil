import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:uml_visor/piper_voice.dart';

void main() {
  test('la voz está en la máquina del servidor, puerto 8770', () {
    expect(voiceServiceUrl('http://192.168.100.23:8000', fixed: ''), 'http://192.168.100.23:8770');
    expect(voiceServiceUrl('https://ejemplo.com', fixed: ''), 'https://ejemplo.com/voz');
    expect(voiceServiceUrl('http://a:8000', fixed: 'http://b:9/'), 'http://b:9');
  });

  test('parte las respuestas largas sin perder palabras', () {
    final text = 'Primera frase. ${'palabra ' * 60}final.';
    final chunks = splitForSpeech(text);
    expect(chunks.every((c) => c.length <= 180), isTrue);
    expect(chunks.join(' '), text);
  });

  test('sin servicio de voz devuelve null para usar la voz del celular', () async {
    final down = MockClient((_) async => throw http.ClientException('sin red'));
    final broken = MockClient((_) async => http.Response('x', 500));
    final ok = MockClient((_) async => http.Response.bytes([1, 2], 200));

    expect(await fetchSpeech(down, 'http://a:8770', 'hola'), isNull);
    expect(await fetchSpeech(broken, 'http://a:8770', 'hola'), isNull);
    expect(await fetchSpeech(ok, 'http://a:8770', 'hola'), [1, 2]);
  });
}
