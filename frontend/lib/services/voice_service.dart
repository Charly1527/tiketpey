import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Result of trying to initialize the speech recognition engine.
class VoiceInitResult {
  final bool available;
  final String? message;

  const VoiceInitResult({required this.available, this.message});
}

/// Wrapper around speech_to_text configured for Spanish (Mexico).
///
/// It surfaces actionable diagnostics when the platform has no speech
/// recognition service (unsupported browser, insecure web origin, missing
/// Google speech service on an Android emulator, denied permission, etc.).
class VoiceRecognitionService {
  final SpeechToText _speech = SpeechToText();
  bool _initialized = false;
  bool _available = false;
  String? _localeId;

  bool get isInitialized => _initialized;
  bool get isAvailable => _available;
  bool get isListening => _speech.isListening;
  String? get localeId => _localeId;

  /// Whether the current web page runs in a secure context (HTTPS or localhost).
  /// On non-web platforms this is always true.
  static bool isSecureWebOrigin(Uri baseUri) {
    if (baseUri.scheme == 'https') return true;
    final host = baseUri.host.toLowerCase();
    return host == 'localhost' || host == '127.0.0.1' || host == '::1';
  }

  /// Builds an actionable message for the reason speech recognition is unavailable.
  static String describeUnavailable({
    required bool isWeb,
    required bool secureWebOrigin,
    String? code,
  }) {
    final normalized = (code ?? '').toLowerCase();
    final permissionDenied = normalized.contains('permission') ||
        normalized.contains('not-allowed') ||
        normalized.contains('not_allowed');

    if (isWeb) {
      if (!secureWebOrigin) {
        return 'El micrófono solo funciona en HTTPS o en localhost. '
            'Abre TikePay en https://… (o en http://localhost) y vuelve a intentar. '
            'Mientras tanto, usa “Escribir orden”.';
      }
      if (permissionDenied) {
        return 'El navegador bloqueó el micrófono. Permite el acceso al micrófono '
            'para este sitio (icono del candado en la barra de direcciones) y vuelve a intentar.';
      }
      if (normalized.contains('not supported') ||
          normalized.contains('not_supported') ||
          normalized.contains('not-supported') ||
          normalized.contains('speech_not_supported') ||
          normalized.contains('not available') ||
          normalized.contains('not_available')) {
        return 'Tu navegador no soporta reconocimiento de voz. '
            'Usa Google Chrome o Microsoft Edge actualizado, o escribe la orden con “Escribir orden”.';
      }
      return 'No se pudo iniciar el reconocimiento de voz del navegador. '
          'Verifica que el sitio use HTTPS o localhost, que el micrófono esté permitido '
          'y que uses Chrome o Edge. También puedes usar “Escribir orden”.';
    }

    if (permissionDenied) {
      return 'TikePay necesita permiso de micrófono. Actívalo en '
          'Ajustes de Android → Aplicaciones → TikePay → Permisos → Micrófono, '
          'y toca de nuevo el micrófono.';
    }
    if (normalized.contains('not supported') ||
        normalized.contains('not_supported') ||
        normalized.contains('not-supported') ||
        normalized.contains('speech_not_supported') ||
        normalized.contains('not available') ||
        normalized.contains('not_available') ||
        normalized.contains('service') ||
        normalized.contains('not found') ||
        normalized.isEmpty) {
      return 'No se encontró un servicio de reconocimiento de voz en este dispositivo. '
          'En Android activa o actualiza “Servicios de voz de Google” '
          '(en un emulador usa una imagen con Google Play) o instala un motor de voz. '
          'Mientras tanto, usa “Escribir orden”.';
    }
    if (normalized.contains('network')) {
      return 'El servicio de voz del dispositivo no está disponible o necesita conexión. '
          'Revisa tu conexión e intenta de nuevo, o usa “Escribir orden”.';
    }
    return 'El reconocimiento de voz no está disponible en este dispositivo. '
        'Usa “Escribir orden” o agrega los productos manualmente.';
  }

  Future<VoiceInitResult> initialize({
    required void Function(String error) onError,
    required void Function(String status) onStatus,
  }) async {
    if (_initialized && _available) {
      return const VoiceInitResult(available: true);
    }
    // Never cache a failed initialization: allow retrying after fixing
    // permissions, connecting HTTPS or installing a speech service.
    _initialized = false;
    _available = false;
    _localeId = null;

    if (kIsWeb && !isSecureWebOrigin(Uri.base)) {
      final message = describeUnavailable(
        isWeb: true,
        secureWebOrigin: false,
      );
      return VoiceInitResult(available: false, message: message);
    }

    String? initError;
    try {
      _available = await _speech.initialize(
        onError: (SpeechRecognitionError error) {
          initError = error.errorMsg;
          // During initialize, failures are reported through the result below
          // instead of prematurely replacing the UI message.
          if (_available) onError(friendlyError(error.errorMsg));
        },
        onStatus: onStatus,
      );
    } catch (e) {
      _available = false;
      initError = e.toString();
    }

    if (!_available) {
      final message = describeUnavailable(
        isWeb: kIsWeb,
        secureWebOrigin: !kIsWeb || isSecureWebOrigin(Uri.base),
        code: initError,
      );
      return VoiceInitResult(available: false, message: message);
    }

    _initialized = true;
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
    return const VoiceInitResult(available: true);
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
      onError(
        'No se pudo iniciar el micrófono. Revisa el permiso de voz en Ajustes '
        'o usa “Escribir orden”.',
      );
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

  /// Maps runtime speech errors (after a successful initialize) to Spanish hints.
  static String friendlyError(String code) {
    final normalized = code.toLowerCase();
    if (normalized.contains('permission') ||
        normalized.contains('not-allowed') ||
        normalized.contains('not_allowed')) {
      return 'TikePay necesita permiso de micrófono para dictar ventas. '
          'Actívalo en Ajustes de Android → Aplicaciones → TikePay → Permisos → Micrófono.';
    }
    if (normalized.contains('language_not_supported') ||
        normalized.contains('language_unavailable') ||
        normalized.contains('language not supported')) {
      return 'El motor de voz no tiene español disponible. '
          'Instala el paquete de idioma español o usa “Escribir orden”.';
    }
    if (normalized.contains('no_match') ||
        normalized.contains('no match') ||
        normalized.contains('speech_timeout') ||
        normalized.contains('speech timeout')) {
      return 'No escuché una orden clara. Intenta de nuevo.';
    }
    if (normalized.contains('network')) {
      return 'El reconocimiento de voz necesita conexión en este dispositivo.';
    }
    if (normalized.contains('busy')) {
      return 'El micrófono está ocupado. Intenta de nuevo en un momento.';
    }
    if (normalized.contains('not supported') ||
        normalized.contains('not_supported') ||
        normalized.contains('speech_not_supported') ||
        normalized.contains('service')) {
      return 'No se encontró un servicio de reconocimiento de voz. '
          'Usa “Escribir orden” o instala/activa los servicios de voz del sistema.';
    }
    return 'Error de voz: $code';
  }
}
