import 'package:flutter_test/flutter_test.dart';
import 'package:tikepay/services/voice_service.dart';

void main() {
  group('isSecureWebOrigin', () {
    test('accepts https and localhost origins', () {
      expect(VoiceRecognitionService.isSecureWebOrigin(Uri.parse('https://app.tikepay.mx')), isTrue);
      expect(VoiceRecognitionService.isSecureWebOrigin(Uri.parse('http://localhost:8080')), isTrue);
      expect(VoiceRecognitionService.isSecureWebOrigin(Uri.parse('http://127.0.0.1:8080')), isTrue);
    });

    test('rejects insecure LAN origins', () {
      expect(VoiceRecognitionService.isSecureWebOrigin(Uri.parse('http://192.168.1.50:8080')), isFalse);
      expect(VoiceRecognitionService.isSecureWebOrigin(Uri.parse('http://10.0.2.2:8080')), isFalse);
    });
  });

  group('describeUnavailable', () {
    test('explains HTTPS/localhost requirement on web', () {
      final message = VoiceRecognitionService.describeUnavailable(
        isWeb: true,
        secureWebOrigin: false,
      );
      expect(message, contains('HTTPS'));
      expect(message, contains('Escribir orden'));
    });

    test('explains unsupported browser on web', () {
      final message = VoiceRecognitionService.describeUnavailable(
        isWeb: true,
        secureWebOrigin: true,
        code: 'not supported',
      );
      expect(message, contains('Chrome'));
      expect(message, contains('Edge'));
    });

    test('explains blocked microphone permission on web', () {
      final message = VoiceRecognitionService.describeUnavailable(
        isWeb: true,
        secureWebOrigin: true,
        code: 'not-allowed',
      );
      expect(message, contains('bloqueó el micrófono'));
    });

    test('explains missing speech service on Android', () {
      final message = VoiceRecognitionService.describeUnavailable(
        isWeb: false,
        secureWebOrigin: true,
        code: 'not available',
      );
      expect(message, contains('Servicios de voz de Google'));
      expect(message, contains('Escribir orden'));
    });

    test('explains microphone permission on Android', () {
      final message = VoiceRecognitionService.describeUnavailable(
        isWeb: false,
        secureWebOrigin: true,
        code: 'error_permission',
      );
      expect(message, contains('Permiso'));
      expect(message, contains('Micrófono'));
    });
  });

  group('friendlyError', () {
    test('maps common runtime errors', () {
      expect(VoiceRecognitionService.friendlyError('error_no_match'), contains('No escuché'));
      expect(VoiceRecognitionService.friendlyError('error_network'), contains('conexión'));
      expect(VoiceRecognitionService.friendlyError('error_busy'), contains('ocupado'));
      expect(
        VoiceRecognitionService.friendlyError('error_language_not_supported'),
        contains('español'),
      );
      expect(VoiceRecognitionService.friendlyError('error_permission'), contains('permiso'));
    });
  });
}
