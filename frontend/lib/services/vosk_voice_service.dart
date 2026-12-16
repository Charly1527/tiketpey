import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

class VoskVoiceService {
  final AudioRecorder _recorder = AudioRecorder();

  String? _audioPath;

  static const maxAudioBytes = 1024 * 1024;
  static const maxDuration = Duration(seconds: 20);

  // Verificar permiso e iniciar la grabacion.
  Future<void> start() async {
    if (await _recorder.isRecording()) {
      throw StateError('Ya existe una grabación activa.');
    }

    if (!await _recorder.hasPermission()) {
      throw StateError('Permiso de micrófono denegado.');
    }

    if (!await _recorder.isEncoderSupported(AudioEncoder.wav)) {
      throw StateError('El dispositivo no admite grabación WAV.');
    }

    await _deleteAudio();

    final directory = await getTemporaryDirectory();

    _audioPath =
        '${directory.path}/tikepay_voice_'
        '${DateTime.now().microsecondsSinceEpoch}.wav';

    try {
      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.wav,
          sampleRate: 16000,
          numChannels: 1,
        ),
        path: _audioPath!,
      );
    } catch (_) {
      await _deleteAudio();
      rethrow;
    }
  }

  // Detener y recuperar los bytes del audio.
  Future<List<int>> stop() async {
    try {
      final path = await _recorder.stop();

      if (path == null) {
        throw StateError('No se pudo recuperar la grabación.');
      }

      final archivo = File(path);

      if (!await archivo.exists()) {
        throw StateError('No se encontró el audio.');
      }

      final size = await archivo.length();

      if (size <= 44) {
        throw StateError('La grabación está vacía.');
      }

      if (size > maxAudioBytes) {
        throw StateError('La grabación es demasiado grande.');
      }

      return await archivo.readAsBytes();
    } finally {
      await _deleteAudio();
    }
  }

  // Cancelar sin enviar la grabacion.
  Future<void> cancel() async {
    try {
      await _recorder.cancel();
    } finally {
      await _deleteAudio();
    }
  }

  // Eliminar el archivo temporal.
  Future<void> _deleteAudio() async {
    final path = _audioPath;

    if (path != null) {
      final archivo = File(path);

      if (await archivo.exists()) {
        await archivo.delete();
      }
    }

    _audioPath = null;
  }

  Future<void> dispose() async {
    try {
      await cancel();
    } finally {
      await _recorder.dispose();
    }
  }
}
