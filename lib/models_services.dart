part of 'main.dart';

class Recipe {
  const Recipe({
    required this.name,
    required this.description,
    required this.duration,
    required this.icon,
    required this.ingredients,
    required this.steps,
  });

  final String name;
  final String description;
  final int duration;
  final String icon;
  final List<String> ingredients;
  final List<String> steps;

  factory Recipe.fromJson(Map<String, dynamic> json) => Recipe(
    name: json['name'] as String,
    description: json['description'] as String,
    duration: json['duration'] as int,
    icon: json['icon'] as String,
    ingredients: (json['ingredients'] as List<dynamic>).cast<String>(),
    steps: (json['steps'] as List<dynamic>).cast<String>(),
  );
}

/// Where the hands-free voice loop currently is.
enum VoiceState { idle, listening, processing, speaking }

/// Non-speech sounds that confirm voice input.
enum UiSound { heard, success, question, error }

enum _VoiceCommand {
  undo,
  help,
  previous,
  repeat,
  hideIngredients,
  ingredients,
  cancelTimer,
  pauseTimer,
  resumeTimer,
  timer,
  pause,
  next,
}

/// Cooking-page buttons that briefly turn green when used by touch or voice.
enum CookingControl { previous, pause, next, repeat, timer, ingredients, undo }

/// Wraps permission_handler, so tests can replace it.
class MicPermission {
  Future<PermissionStatus> status() => Permission.microphone.status;

  Future<PermissionStatus> request() => Permission.microphone.request();

  Future<bool> openSettings() => openAppSettings();
}

/// A voice input while it is being handled, for the evaluation log.
class _Utterance {
  _Utterance(this.startedAt) : lastChangeAt = startedAt;

  final DateTime startedAt;
  DateTime lastChangeAt;
  String text = '';
  double confidence = -1;
  VoiceOutcome? outcome;
  String detail = '';
  int? feedbackMs;
}

/// Plays the bundled UI sounds and the looping timer alarm.
class SoundEffects {
  AudioPlayer? _effects;
  AudioPlayer? _alarm;

  Future<void> play(UiSound sound) async {
    try {
      // Media usage, like the spoken replies: the system/notification streams
      // that assistanceSonification maps to are muted in silent/vibrate mode.
      final player = _effects ??= await _createPlayer(
        AndroidUsageType.media,
        AndroidAudioFocus.none,
      );
      await player.stop();
      await player.play(
        AssetSource('sounds/${sound.name}.wav'),
        mode: PlayerMode.lowLatency,
      );
    } catch (_) {
      // A missing sound must never break voice control.
    }
  }

  Future<void> startAlarm() async {
    try {
      final player = _alarm ??= await _createPlayer(
        AndroidUsageType.alarm,
        AndroidAudioFocus.gainTransientMayDuck,
      );
      await player.setReleaseMode(ReleaseMode.loop);
      await player.play(AssetSource('sounds/alarm.wav'));
    } catch (_) {
      // The visual alarm still works without sound.
    }
  }

  Future<void> stopAlarm() async {
    try {
      await _alarm?.stop();
    } catch (_) {
      // Nothing left to stop.
    }
  }

  Future<AudioPlayer> _createPlayer(
    AndroidUsageType usage,
    AndroidAudioFocus focus,
  ) async {
    final player = AudioPlayer();
    await player.setAudioContext(
      AudioContext(
        android: AudioContextAndroid(
          usageType: usage,
          contentType: AndroidContentType.sonification,
          audioFocus: focus,
        ),
      ),
    );
    return player;
  }

  void dispose() {
    unawaited(_effects?.dispose());
    unawaited(_alarm?.dispose());
  }
}
