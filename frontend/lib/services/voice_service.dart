import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Thin wrapper around speech_to_text configured for Spanish (Mexico).
class VoiceRecognitionService {
  final SpeechToText _speech = SpeechToText();
  bool _initialized = false;
  bool _available = false;
  String? _localeId;

  bool get isInitialized => _initialized;
  bool get isAvailable => _available;
  bool get isListening => _speech.isListening;
  String? get localeId => _localeId;

  Future<bool> initialize({
    required void Function(String error) onError,
    required void Function(String status) onStatus,
  }) async {
    if (_initialized) return _available;
    try {
      _available = await _speech.initialize(
        onError: (SpeechRecognitionError error) {
          onError(_friendlyError(error.errorMsg));
        },
        onStatus: onStatus,
      );
      _initialized = true;
      if (_available) {
        try {
          final locales = await _speech.locales();
          final spanish = locales.where((l) => l.localeId.toLowerCase().startsWith('es_mx'));
          final anySpanish = locales.where((l) => l.localeId.toLowerCase().startsWith('es'));
          if (spanish.isNotEmpty) {
            _localeId = spanish.first.localeId;
          } else if (anySpanish.isNotEmpty) {
            _localeId = anySpanish.first.localeId;
          } else {
            _localeId = 'es_MX';
          }
        } catch (_) {
          _localeId = 'es_MX';
        }
      }
    } catch (e) {
      _available = false;
      _initialized = true;
      onError('El reconocimiento de voz no está disponible en este dispositivo.');
    }
    return _available;
  }

  Future<bool> hasPermission() async {
    try {
      return await _speech.hasPermission;
    } catch (_) {
      return false;
    }
  }

  Future<bool> startListening({
    required void Function(String text, bool isFinal) onResult,
    required void Function(String error) onError,
    Duration listenFor = const Duration(seconds: 25),
    Duration pauseFor = const Duration(seconds: 4),
  }) async {
    if (!_initialized) return false;
    try {
      await _speech.listen(
        onResult: (SpeechRecognitionResult result) {
          onResult(result.recognizedWords, result.finalResult);
        },
        listenOptions: SpeechListenOptions(
          localeId: _localeId ?? 'es_MX',
          partialResults: true,
          cancelOnError: true,
          listenMode: ListenMode.confirmation,
          listenFor: listenFor,
          pauseFor: pauseFor,
        ),
      );
      return true;
    } catch (e) {
      onError('No se pudo iniciar el micrófono. Revisa el permiso de voz.');
      return false;
    }
  }

  Future<void> stop() async {
    try {
      if (_speech.isListening) await _speech.stop();
    } catch (_) {
      // Ignore.
    }
  }

  Future<void> cancel() async {
    try {
      if (_speech.isListening) await _speech.cancel();
    } catch (_) {
      // Ignore.
    }
  }

  static String _friendlyError(String code) {
    final normalized = code.toLowerCase();
    if (normalized.contains('permission')) {
      return 'TikePay necesita permiso de micrófono para dictar ventas.';
    }
    if (normalized.contains('no_match') || normalized.contains('speech_timeout')) {
      return 'No escuché una orden clara. Intenta de nuevo.';
    }
    if (normalized.contains('network')) {
      return 'El reconocimiento de voz necesita conexión en este dispositivo.';
    }
    if (normalized.contains('busy')) {
      return 'El micrófono está ocupado. Intenta de nuevo en un momento.';
    }
    return 'Error de voz: $code';
  }
}
