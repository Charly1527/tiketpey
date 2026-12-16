import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tikepay/services/api_client.dart';

void main() {
  final audio = <int>[82, 73, 70, 70, 0, 255];

  test('Envia audio WAV y autenticacion JWT', () async {
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/voice/transcribe');
      expect(request.headers['content-type'], 'audio/wav');
      expect(request.headers['authorization'], 'Bearer token-prueba');
      expect(request.bodyBytes, audio);

      return http.Response(
        jsonEncode({
          'text': 'agrega dos cafés tres conchas',
          'confidence': 0.914,
          'engine': 'vosk',
          'requires_review': true,
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    final api = ApiClient(
      baseUrl: 'https://tikepay.ssjcro.fun',
      token: 'token-prueba',
      httpClient: client,
    );

    final resultado = await api.transcribeAudio(audio);

    expect(resultado['engine'], 'vosk');
    expect(resultado['text'], 'agrega dos cafés tres conchas');
    expect(resultado['requires_review'], true);
  });

  // Comprobar el manejo de errores del backend.
  for (final codigo in [401, 413, 415, 422, 429, 503]) {
    test('Controla error HTTP $codigo', () async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode({'detail': 'Error controlado'}),
          codigo,
        );
      });

      final api = ApiClient(
        baseUrl: 'https://tikepay.ssjcro.fun',
        token: 'token-prueba',
        httpClient: client,
      );

      await expectLater(
        api.transcribeAudio(audio),
        throwsA(
          isA<AppException>().having(
            (error) => error.statusCode,
            'statusCode',
            codigo,
          ),
        ),
      );
    });
  }
}
