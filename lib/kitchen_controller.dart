part of 'main.dart';

class KitchenController extends ChangeNotifier {
  KitchenController({
    SoundEffects? sounds,
    MicPermission? permission,
    EvaluationStorage? storage,
  }) : _sounds = sounds ?? SoundEffects(),
       _permission = permission ?? MicPermission(),
       _storage = storage ?? EvaluationStorage();

  static const homeHint = 'Tippe auf das Mikrofon und nenne ein Rezept.';
  static const _minConfidence = 0.35;
  static const _yesWords = {'ja', 'jawohl', 'genau', 'richtig', 'okay', 'ok'};
  static const _noWords = {'nein', 'nee', 'ne', 'nö', 'falsch'};
  static const _fuzzyKeywords = [
    'weiter',
    'nächster',
    'zurück',
    'wiederholen',
    'nochmal',
    'zutaten',
    'timer',
    'pause',
    'stopp',
    'fortsetzen',
    'rückgängig',
    'hilfe',
  ];
  static const _negations = {'nicht', 'kein', 'keine', 'nie'};

  /// Whole words, word stems ending in `*`, or phrases with spaces.
  /// Checked in this order, so earlier commands win.
  static const _commandPatterns = <_VoiceCommand, List<String>>{
    _VoiceCommand.undo: ['rückgängig', 'rueckgaengig', 'undo'],
    _VoiceCommand.help: ['hilfe', 'befehle', 'was kann ich sagen'],
    _VoiceCommand.previous: ['zurück', 'zurueck', 'vorher', 'vorherig*'],
    _VoiceCommand.repeat: [
      'wiederhol*',
      'nochmal',
      'nochmals',
      'noch einmal',
      'noch mal',
    ],
    _VoiceCommand.ingredients: ['zutat*', 'einkauf*', 'was brauche'],
    _VoiceCommand.timer: ['timer', 'wecker'],
    _VoiceCommand.pause: ['pause', 'pausier*', 'stopp*', 'stop', 'anhalten'],
    _VoiceCommand.next: [
      'weiter',
      'fortsetzen',
      'nächst*',
      'naechst*',
      'was kommt danach',
      'was kommt jetzt',
      'und dann',
    ],
  };
  static const _closePatterns = [
    'schließen',
    'schliessen',
    'ausblenden',
    'weg',
    'verstecken',
  ];
  static const _timerPausePatterns = ['pause', 'pausier*', 'anhalten'];
  static const _timerResumePatterns = ['weiter', 'fortsetzen', 'fortfahren'];
  static const _timerStopPatterns = [
    'stopp*',
    'stop',
    'abbrechen',
    'aus',
    'ausschalten',
    'löschen',
    'beenden',
  ];
  static const _helpText =
      'Du kannst sagen: „Weiter“, „Zurück“, „Wiederholen“, „Zutaten“, '
      '„Timer fünf Minuten“, „Timer pausieren“, „Timer stoppen“, „Pause“ '
      'oder „Rückgängig“.';
  static const _maxTimer = Duration(hours: 4);

  final SpeechToText _speech = SpeechToText();
  final FlutterTts _tts = FlutterTts();
  final SoundEffects _sounds;
  final MicPermission _permission;
  final EvaluationStorage _storage;
  final List<Recipe> recipes = [];
  final List<VoiceLogEntry> voiceLog = [];
  Timer? _timer;
  Timer? _restartTimer;
  Timer? _alarmTimeout;
  Timer? _highlightTimer;
  _Utterance? _utterance;
  // True while the timer is paused only because „Pause“ paused the guide.
  bool _timerPausedWithGuide = false;
  Completer<void>? _speechDone;
  Future<void> Function(String text, double confidence)? _resultHandler;
  // Reverts the most recent action; each undoable action sets it.
  Future<void> Function()? _undoAction;
  // Last step per recipe, so reopening a recipe continues where it was left.
  final Map<int, int> _progress = {};
  bool _speechInitialized = false;
  bool _ttsConfigured = false;
  bool _heardFeedback = false;
  bool _handlingCommand = false;
  int _speechToken = 0;
  String? _pendingCommand;
  int _recipeIndex = 0;
  int stepIndex = 0;
  int timerSeconds = 0;
  bool timerPaused = false;
  bool handsFree = false;
  bool alarmRinging = false;
  VoiceState voiceState = VoiceState.idle;
  bool isPaused = false;
  bool isLoading = true;
  String recognizedText = '';
  String feedback = homeHint;
  String? pendingLabel;
  CookingControl? highlightedControl;
  // Null until checked at startup.
  PermissionStatus? micStatus;
  bool voiceSkipped = false;

  Recipe? get recipe => recipes.isEmpty ? null : recipes[_recipeIndex];
  bool get needsPermissionScreen =>
      !voiceSkipped && micStatus != null && !micStatus!.isGranted;
  bool get canUndo => _undoAction != null;
  bool get isListening => voiceState == VoiceState.listening;

  String get voiceStatus => switch (voiceState) {
    VoiceState.listening => 'Ich höre zu …',
    VoiceState.processing => 'Verarbeite …',
    VoiceState.speaking => 'Ich spreche …',
    VoiceState.idle => handsFree ? 'Gleich wieder bereit …' : 'Mikrofon aus',
  };

  Future<void> checkMicPermission() async {
    try {
      micStatus = await _permission.status();
    } catch (_) {
      micStatus = PermissionStatus.denied;
    }
    notifyListeners();
  }

  Future<void> requestMicPermission() async {
    try {
      micStatus = await _permission.request();
    } catch (_) {
      micStatus = PermissionStatus.denied;
    }
    if (micStatus!.isPermanentlyDenied) {
      feedback =
          'Mikrofonzugriff fehlt. Bitte erlaube ihn in den Einstellungen.';
    }
    notifyListeners();
  }

  Future<void> openMicSettings() async {
    try {
      await _permission.openSettings();
    } catch (_) {
      // Without a settings app there's nothing more to offer.
    }
  }

  /// Uses the app by touch only; the mic can still be allowed later.
  void skipVoiceSetup() {
    voiceSkipped = true;
    notifyListeners();
  }

  Future<void> loadVoiceLog() async {
    voiceLog
      ..clear()
      ..addAll(await _storage.load());
    notifyListeners();
  }

  /// Marks an entry as correctly or wrongly recognized; the same mark again
  /// removes it.
  void markLogEntry(VoiceLogEntry entry, bool correct) {
    entry.correct = entry.correct == correct ? null : correct;
    notifyListeners();
    unawaited(_storage.save(voiceLog));
  }

  void clearVoiceLog() {
    voiceLog.clear();
    notifyListeners();
    unawaited(_storage.save(voiceLog));
  }

  Future<String?> exportVoiceLog() => _storage.exportCsv(voiceLog);

  /// Plays the confirmation sound for a voice input and records how it was
  /// handled and how quickly, for the evaluation log.
  void _confirmInput(UiSound sound, VoiceOutcome outcome, String detail) {
    unawaited(_sounds.play(sound));
    final utterance = _utterance;
    if (utterance == null || utterance.outcome != null) return;
    utterance
      ..outcome = outcome
      ..detail = detail
      ..feedbackMs = DateTime.now()
          .difference(utterance.lastChangeAt)
          .inMilliseconds;
  }

  void _logUtterance(_Utterance utterance) {
    final outcome = utterance.outcome;
    if (outcome == null) return;
    voiceLog.add(
      VoiceLogEntry(
        time: utterance.startedAt,
        text: utterance.text,
        confidence: utterance.confidence,
        outcome: outcome,
        detail: utterance.detail,
        feedbackMs: utterance.feedbackMs,
      ),
    );
    unawaited(_storage.save(voiceLog));
  }

  void _highlight(CookingControl control) {
    highlightedControl = control;
    _highlightTimer?.cancel();
    _highlightTimer = Timer(const Duration(milliseconds: 800), () {
      highlightedControl = null;
      notifyListeners();
    });
  }

  Future<void> loadRecipes() async {
    try {
      final json = await rootBundle.loadString('assets/recipes.json');
      final decoded = jsonDecode(json) as List<dynamic>;
      recipes
        ..clear()
        ..addAll(
          decoded.map((item) => Recipe.fromJson(item as Map<String, dynamic>)),
        );
      if (recipes.isEmpty) {
        feedback = 'Keine Rezepte gefunden.';
      }
    } on FormatException catch (error) {
      feedback = 'Die Rezeptdaten sind ungültig: ${error.message}';
    } on FlutterError catch (error) {
      feedback =
          'Die Rezeptdaten konnten nicht geladen werden: ${error.message}';
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> _configureSpeech() async {
    if (_speechInitialized) return;

    PermissionStatus granted;
    try {
      granted = await _permission.request();
    } catch (_) {
      granted = PermissionStatus.denied;
    }
    // Keep the status in sync, without showing the permission screen again.
    micStatus = granted;
    voiceSkipped = true;
    if (!granted.isGranted) {
      feedback = granted.isPermanentlyDenied
          ? 'Mikrofonzugriff fehlt. Bitte erlaube ihn in den Einstellungen.'
          : 'Für die Sprachsteuerung wird Mikrofonzugriff benötigt.';
      notifyListeners();
      return;
    }

    _speechInitialized = await _speech.initialize(
      onStatus: _onSpeechStatus,
      onError: _onSpeechError,
    );
    if (!_speechInitialized) {
      feedback = 'Spracherkennung nicht verfügbar. Bitte prüfe die Spracheinstellungen.';
      notifyListeners();
    }
  }

  /// Turns hands-free mode on or off. While it is on, the app keeps listening
  /// for commands until the mic is tapped again or the cooking page closes.
  Future<void> toggleListening({
    Future<void> Function(String text, double confidence)? onFinalResult,
  }) async {
    if (handsFree) {
      await stopVoice();
      return;
    }

    await _configureSpeech();
    if (!_speechInitialized) return;
    _resultHandler = onFinalResult;
    handsFree = true;
    feedback = 'Sprachsteuerung ist an.';
    notifyListeners();
    await _tts.stop();
    await _startListening();
  }

  Future<void> stopVoice() async {
    if (!handsFree && voiceState == VoiceState.idle) return;
    handsFree = false;
    _restartTimer?.cancel();
    _clearPending();
    voiceState = VoiceState.idle;
    notifyListeners();
    if (_speechInitialized) await _speech.cancel();
  }

  /// Called when the cooking page closes: silence the app and reset the hint.
  Future<void> leaveRecipe() async {
    await stopVoice();
    recognizedText = '';
    feedback = homeHint;
    notifyListeners();
    await _tts.stop();
  }

  Future<void> _startListening() async {
    if (!handsFree || voiceState != VoiceState.idle) return;
    _heardFeedback = false;
    _utterance = null;
    voiceState = VoiceState.listening;
    notifyListeners();
    try {
      await _speech.listen(
        listenOptions: SpeechListenOptions(
          localeId: 'de_DE',
          listenFor: const Duration(seconds: 20),
          pauseFor: const Duration(seconds: 3),
        ),
        onResult: _onSpeechResult,
      );
    } on ListenFailedException catch (error) {
      voiceState = VoiceState.idle;
      feedback = 'Spracherkennung konnte nicht starten: ${error.message}';
      notifyListeners();
      _scheduleRestart(const Duration(seconds: 1));
    }
  }

  void _scheduleRestart([Duration delay = const Duration(milliseconds: 300)]) {
    _restartTimer?.cancel();
    if (!handsFree) return;
    _restartTimer = Timer(delay, () => unawaited(_startListening()));
  }

  void _onSpeechResult(SpeechRecognitionResult result) {
    // Results that arrive while the app is talking or busy are stale.
    if (!handsFree ||
        (voiceState != VoiceState.listening && voiceState != VoiceState.idle)) {
      return;
    }
    if (result.recognizedWords.trim().isEmpty) return;
    recognizedText = result.recognizedWords;
    final now = DateTime.now();
    final utterance = _utterance ??= _Utterance(now);
    if (utterance.text != recognizedText) {
      utterance
        ..text = recognizedText
        ..lastChangeAt = now;
    }
    if (!_heardFeedback) {
      _heardFeedback = true;
      unawaited(_sounds.play(UiSound.heard));
    }
    if (result.finalResult) {
      utterance.confidence = result.confidence;
      _restartTimer?.cancel();
      voiceState = VoiceState.processing;
      unawaited(_processResult(recognizedText, result.confidence));
    }
    notifyListeners();
  }

  Future<void> _processResult(String text, double confidence) async {
    _handlingCommand = true;
    try {
      await (_resultHandler ?? handleCommand)(text, confidence);
    } finally {
      _handlingCommand = false;
      final utterance = _utterance;
      _utterance = null;
      if (utterance != null) _logUtterance(utterance);
      if (voiceState == VoiceState.processing) voiceState = VoiceState.idle;
      notifyListeners();
      _scheduleRestart();
    }
  }

  void _onSpeechStatus(String status) {
    if (status != SpeechToText.doneStatus ||
        voiceState != VoiceState.listening) {
      return;
    }
    if (_processHeardWords()) return;
    // A session that ends without any words (silence) starts over.
    voiceState = VoiceState.idle;
    notifyListeners();
    _scheduleRestart();
  }

  /// Handles the session's last partial result as the command.
  ///
  /// Some recognizers (Google's on Android 13+, e.g. on Samsung phones) send
  /// the words only as partial results and end with an empty final result,
  /// reporting „done" before it. Without this, the words would be dropped and
  /// the mic would simply restart. Returns whether there was anything to run.
  bool _processHeardWords() {
    final text = _utterance?.text.trim() ?? '';
    if (text.isEmpty) return false;
    _restartTimer?.cancel();
    voiceState = VoiceState.processing;
    notifyListeners();
    // Partial results carry no usable confidence.
    unawaited(_processResult(text, -1));
    return true;
  }

  void _onSpeechError(SpeechRecognitionError error) {
    // Errors from cancelling the mic for speech output don't matter.
    if (voiceState != VoiceState.listening && voiceState != VoiceState.idle) {
      return;
    }
    switch (error.errorMsg) {
      case 'error_no_match' ||
          'error_speech_timeout' ||
          'error_client' ||
          'error_busy':
        // Words already heard still count, even if the final result failed.
        if (voiceState == VoiceState.listening && _processHeardWords()) {
          return;
        }
        // Silence or a busy recognizer: just listen again.
        voiceState = VoiceState.idle;
        notifyListeners();
        _scheduleRestart(const Duration(seconds: 1));
        return;
    }
    handsFree = false;
    _restartTimer?.cancel();
    voiceState = VoiceState.idle;
    feedback = _describeSpeechError(error.errorMsg);
    notifyListeners();
    unawaited(_sounds.play(UiSound.error));
  }

  static String _describeSpeechError(String code) => switch (code) {
    'error_network' ||
    'error_network_timeout' ||
    'error_server' ||
    'error_server_disconnected' =>
      'Die Spracherkennung braucht eine Internetverbindung. '
          'Tippe auf das Mikrofon, um es erneut zu versuchen.',
    'error_permission' || 'error_insufficient_permissions' =>
      'Mikrofonzugriff fehlt. Bitte erlaube ihn in den Einstellungen.',
    'error_language_not_supported' || 'error_language_unavailable' =>
      'Deutsche Spracherkennung ist auf diesem Gerät nicht verfügbar.',
    _ =>
      'Die Spracherkennung wurde unterbrochen. '
          'Tippe auf das Mikrofon, um sie neu zu starten.',
  };

  Future<bool> selectRecipeFromSpeech(String text, double confidence) async {
    recognizedText = text;
    final normalized = text.toLowerCase().trim();

    if (confidence > 0 && confidence < _minConfidence) {
      _confirmInput(UiSound.question, VoiceOutcome.question, 'Rezeptname');
      feedback =
          'Ich bin nicht sicher. Bitte sage den Rezeptnamen noch einmal.';
      notifyListeners();
      await _speak(feedback);
      return false;
    }

    final index = _findRecipeIndex(normalized);
    if (index == null) {
      _confirmInput(UiSound.error, VoiceOutcome.notUnderstood, '');
      feedback = 'Ich habe das Rezept nicht erkannt. Sage zum Beispiel „Cremige Tomatenpasta“.';
      notifyListeners();
      await _speak(feedback);
      return false;
    }

    _confirmInput(UiSound.success, VoiceOutcome.recipe, recipes[index].name);
    openRecipe(index);
    feedback = '${recipes[index].name} ausgewählt.';
    notifyListeners();
    return true;
  }

  /// Spoken confirmation after a recipe was chosen by voice.
  Future<void> announceRecipe() async {
    final current = recipe;
    if (current == null) return;
    final resumeHint = stepIndex > 0
        ? ' Du warst bei Schritt ${stepIndex + 1}.'
        : '';
    await _speak(
      '${current.name}.$resumeHint Sag „Weiter“, wenn du bereit bist.',
    );
  }

  Future<void> undo() async {
    _highlight(CookingControl.undo);
    final action = _undoAction;
    if (action == null) {
      feedback = 'Es gibt nichts rückgängig zu machen.';
      notifyListeners();
      await _speak(feedback);
      return;
    }
    _undoAction = null;
    await action();
  }

  /// Remembers the recipe and step, so undo can return to them.
  void _saveStepUndo() {
    final recipeIndex = _recipeIndex;
    final step = stepIndex;
    final paused = isPaused;
    _undoAction = () async {
      _recipeIndex = recipeIndex;
      stepIndex = step;
      isPaused = paused;
      feedback = 'Letzte Aktion rückgängig gemacht.';
      notifyListeners();
      if (isPaused) {
        await _tts.stop();
      } else {
        await _readCurrentStep();
      }
    };
  }

  /// Remembers the timer, so undo can bring it back. A running timer is
  /// restored with the time it would have left by now.
  void _saveTimerUndo() {
    final seconds = timerSeconds;
    final paused = timerPaused;
    final savedAt = DateTime.now();
    _undoAction = () async {
      final elapsed = paused ? 0 : DateTime.now().difference(savedAt).inSeconds;
      _setTimer(max(0, seconds - elapsed), paused: paused);
      feedback = timerSeconds > 0
          ? 'Vorheriger Timer wiederhergestellt.'
          : 'Timer entfernt.';
      notifyListeners();
    };
  }

  /// Switches recipes, keeping each recipe's last step.
  void _switchRecipe(int index) {
    _progress[_recipeIndex] = stepIndex;
    _recipeIndex = index;
    stepIndex = _progress[index] ?? 0;
    ingredientsVisible = false;
  }

  /// Continues the guide and a timer that „Pause“ stopped together with it.
  /// A timer paused on its own („Timer pausieren“) stays paused.
  void _resumeGuide() {
    isPaused = false;
    if (timerPaused && _timerPausedWithGuide) _setTimer(timerSeconds);
  }

  Future<void> selectRecipe(int index) async {
    if (index < 0 || index >= recipes.length || index == _recipeIndex) return;
    _saveStepUndo();
    _switchRecipe(index);
    _resumeGuide();
    feedback = '${recipes[index].name} ausgewählt.';
    notifyListeners();
    await _readCurrentStep();
  }

  void openRecipe(int index) {
    if (index < 0 || index >= recipes.length) return;
    _switchRecipe(index);
    isPaused = true;
    // A freshly opened recipe has nothing to undo yet.
    _undoAction = null;
    // From here on, voice input is handled as cooking commands.
    _resultHandler = null;
    feedback = stepIndex > 0
        ? 'Du warst bei Schritt ${stepIndex + 1}. Sag „Weiter“ oder tippe '
              'auf Start, um dort weiterzumachen.'
        : 'Sag „Weiter“ oder tippe auf Start, wenn du bereit bist.';
    notifyListeners();
  }

  Future<void> nextStep() async {
    final current = recipe;
    if (current == null) return;
    _highlight(CookingControl.next);
    if (stepIndex >= current.steps.length - 1) {
      feedback = 'Das war der letzte Schritt. Guten Appetit!';
      notifyListeners();
      await _speak(feedback);
      return;
    }
    _saveStepUndo();
    stepIndex++;
    _resumeGuide();
    feedback = 'Schritt ${stepIndex + 1} von ${current.steps.length}';
    notifyListeners();
    await _readCurrentStep();
  }

  Future<void> previousStep() async {
    _highlight(CookingControl.previous);
    if (stepIndex == 0) {
      feedback = 'Du bist schon beim ersten Schritt.';
      notifyListeners();
      return;
    }
    _saveStepUndo();
    stepIndex--;
    _resumeGuide();
    feedback = 'Schritt ${stepIndex + 1} von ${recipe!.steps.length}';
    notifyListeners();
    await _readCurrentStep();
  }

  Future<void> repeatStep() async {
    _highlight(CookingControl.repeat);
    _resumeGuide();
    feedback = 'Ich wiederhole den Schritt.';
    notifyListeners();
    await _readCurrentStep();
  }

  /// „Pause“ stops both the reading and a running timer; „Weiter“ resumes both.
  Future<void> togglePause() async {
    _highlight(CookingControl.pause);
    final wasPaused = isPaused;
    _undoAction = () => _setPaused(wasPaused);
    await _setPaused(!wasPaused);
  }

  Future<void> _setPaused(bool paused) async {
    if (paused) {
      isPaused = true;
      if (timerSeconds > 0 && !timerPaused) {
        _setTimer(timerSeconds, paused: true);
        _timerPausedWithGuide = true;
      }
      feedback = timerPaused
          ? 'Anleitung und Timer pausiert.'
          : 'Anleitung pausiert.';
      notifyListeners();
      await _tts.stop();
    } else {
      _resumeGuide();
      feedback = 'Weiter geht’s.';
      notifyListeners();
      await _readCurrentStep();
    }
  }

  void showIngredients() {
    _highlight(CookingControl.ingredients);
    ingredientsVisible = true;
    feedback = 'Zutaten für ${recipe?.name ?? 'das Rezept'}';
    notifyListeners();
  }

  void hideIngredients() {
    _highlight(CookingControl.ingredients);
    ingredientsVisible = false;
    feedback = 'Zutaten ausgeblendet.';
    notifyListeners();
  }

  bool ingredientsVisible = false;

  Future<void> startTimer(Duration duration) async {
    if (duration < const Duration(seconds: 1) || duration > _maxTimer) {
      feedback =
          'Bitte nenne eine Zeit zwischen einer Sekunde und vier Stunden.';
      notifyListeners();
      await _speak(feedback);
      return;
    }
    await stopAlarm();
    _highlight(CookingControl.timer);
    _saveTimerUndo();
    _setTimer(duration.inSeconds);
    feedback = 'Timer auf ${_describeDuration(duration)} gestellt.';
    notifyListeners();
    await _speak(feedback);
  }

  Future<void> cancelTimer() async {
    if (timerSeconds == 0) {
      feedback = 'Es läuft gerade kein Timer.';
      notifyListeners();
      await _speak(feedback);
      return;
    }
    _highlight(CookingControl.timer);
    _saveTimerUndo();
    _setTimer(0);
    feedback = 'Timer gestoppt.';
    notifyListeners();
    await _speak(feedback);
  }

  Future<void> toggleTimerPause() => timerPaused ? resumeTimer() : pauseTimer();

  /// Pauses only the timer; the guide keeps going.
  Future<void> pauseTimer() async {
    if (timerSeconds == 0 || timerPaused) {
      feedback = timerSeconds == 0
          ? 'Es läuft gerade kein Timer.'
          : 'Der Timer ist schon pausiert.';
      notifyListeners();
      await _speak(feedback);
      return;
    }
    _highlight(CookingControl.timer);
    _saveTimerUndo();
    _setTimer(timerSeconds, paused: true);
    feedback = 'Timer pausiert bei $formattedTimer.';
    notifyListeners();
    await _speak('Timer pausiert.');
  }

  Future<void> resumeTimer() async {
    if (!timerPaused) {
      feedback = timerSeconds == 0
          ? 'Es läuft gerade kein Timer.'
          : 'Der Timer läuft bereits.';
      notifyListeners();
      await _speak(feedback);
      return;
    }
    _highlight(CookingControl.timer);
    _saveTimerUndo();
    _setTimer(timerSeconds);
    feedback = 'Timer läuft weiter.';
    notifyListeners();
    await _speak(feedback);
  }

  void _setTimer(int seconds, {bool paused = false}) {
    _timer?.cancel();
    _timerPausedWithGuide = false;
    timerSeconds = seconds;
    timerPaused = seconds > 0 && paused;
    if (seconds > 0 && !paused) _startTimerTicker();
  }

  void _startTimerTicker() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (timerSeconds <= 1) {
        timerSeconds = 0;
        timer.cancel();
        _ringAlarm();
      } else {
        timerSeconds--;
      }
      notifyListeners();
    });
  }

  void _ringAlarm() {
    alarmRinging = true;
    feedback =
        'Der Timer ist abgelaufen. Sag „Stopp“ oder tippe auf „Alarm aus“.';
    unawaited(_sounds.startAlarm());
    _alarmTimeout?.cancel();
    _alarmTimeout = Timer(
      const Duration(minutes: 2),
      () => unawaited(stopAlarm()),
    );
  }

  Future<void> stopAlarm() async {
    if (!alarmRinging) return;
    alarmRinging = false;
    _alarmTimeout?.cancel();
    feedback = 'Alarm aus.';
    notifyListeners();
    await _sounds.stopAlarm();
  }

  Future<void> _readCurrentStep() async {
    final current = recipe;
    if (current == null || current.steps.isEmpty) return;
    await _speak('Schritt ${stepIndex + 1}. ${current.steps[stepIndex]}');
  }

  Future<void> _configureTts() async {
    if (_ttsConfigured) return;
    _ttsConfigured = true;
    // These handlers also fire when speech is stopped or interrupted.
    // awaitSpeakCompletion(true) can't be used: on Android, a stopped
    // utterance never completes the awaited speak() call.
    _tts
      ..setCompletionHandler(_finishSpeaking)
      ..setCancelHandler(_finishSpeaking)
      ..setErrorHandler((_) => _finishSpeaking());
    await _tts.setLanguage('de-DE');
    await _tts.setSpeechRate(0.48);
  }

  void _finishSpeaking() {
    final done = _speechDone;
    _speechDone = null;
    if (done != null && !done.isCompleted) done.complete();
  }

  Future<void> _speak(String text) async {
    await _configureTts();
    if (!handsFree) {
      await _tts.speak(text);
      return;
    }

    // In hands-free mode the mic is closed while the app talks, so it can't
    // hear itself, and reopened once the speech has finished.
    final token = ++_speechToken;
    _restartTimer?.cancel();
    voiceState = VoiceState.speaking;
    notifyListeners();
    if (_speechInitialized) await _speech.cancel();
    _finishSpeaking();
    final done = _speechDone = Completer<void>();
    final started = await _tts.speak(text);
    if (started != 1) _finishSpeaking();
    // Fallback in case the engine never reports the end of the utterance.
    await done.future.timeout(const Duration(minutes: 2), onTimeout: () {});

    // A newer utterance took over and will reopen the mic itself.
    if (token != _speechToken) return;
    if (voiceState == VoiceState.speaking) {
      voiceState = _handlingCommand ? VoiceState.processing : VoiceState.idle;
      notifyListeners();
    }
    if (!_handlingCommand) _scheduleRestart();
  }

  Future<void> handleCommand(String text, double confidence) async {
    final command = text.toLowerCase().trim();
    if (command.isEmpty) return;
    recognizedText = text;

    if (alarmRinging) {
      // Whatever is said while the alarm rings switches it off.
      _confirmInput(UiSound.success, VoiceOutcome.command, 'Alarm aus');
      await stopAlarm();
      return;
    }

    if (_pendingCommand != null) {
      if (_words(command).any(_yesWords.contains)) {
        _confirmInput(UiSound.success, VoiceOutcome.answer, 'Ja');
        return answerPending(yes: true);
      }
      if (_words(command).any(_noWords.contains)) {
        _confirmInput(UiSound.success, VoiceOutcome.answer, 'Nein');
        return answerPending(yes: false);
      }
      // Anything else is treated as a new command.
      _clearPending();
    }

    await _dispatch(
      command,
      lowConfidence: confidence > 0 && confidence < _minConfidence,
    );
  }

  /// Answers the open „Meintest du …?“ question, by voice or by touch.
  Future<void> answerPending({required bool yes}) async {
    final pending = _pendingCommand;
    if (pending == null) return;
    _clearPending();
    if (yes) {
      await _dispatch(pending, lowConfidence: false);
      return;
    }
    feedback = 'Okay. Sag den Befehl bitte noch einmal.';
    notifyListeners();
    await _speak(feedback);
  }

  Future<void> _dispatch(String command, {required bool lowConfidence}) async {
    final type = _detectCommand(command);
    if (type != null) {
      final label = _commandLabel(type, command);
      if (lowConfidence) return _askToConfirm(command, label);
      _confirmInput(UiSound.success, VoiceOutcome.command, label);
      return _runCommand(type, command);
    }

    final recipeIndex = _findRecipeIndex(command);
    if (recipeIndex != null) {
      final name = recipes[recipeIndex].name;
      if (lowConfidence) return _askToConfirm(command, name);
      _confirmInput(UiSound.success, VoiceOutcome.recipe, name);
      return selectRecipe(recipeIndex);
    }

    final corrected = _fuzzyCorrect(command);
    if (corrected != null) {
      final guess = _detectCommand(corrected);
      if (guess != null) {
        return _askToConfirm(corrected, _commandLabel(guess, corrected));
      }
    }

    _confirmInput(UiSound.error, VoiceOutcome.notUnderstood, '');
    feedback =
        'Das habe ich nicht verstanden. Sag zum Beispiel „Weiter“, '
        '„Timer fünf Minuten“ oder „Hilfe“ für alle Befehle.';
    notifyListeners();
    await _speak(feedback);
  }

  Future<void> _askToConfirm(String command, String label) async {
    _pendingCommand = command;
    pendingLabel = label;
    _confirmInput(UiSound.question, VoiceOutcome.question, label);
    feedback = 'Meintest du „$label“? Sag „Ja“ oder „Nein“.';
    notifyListeners();
    await _speak(feedback);
  }

  void _clearPending() {
    _pendingCommand = null;
    pendingLabel = null;
  }

  static _VoiceCommand? _detectCommand(String command) {
    final words = _words(command).toList();
    final timerPatterns = _commandPatterns[_VoiceCommand.timer]!;
    if (_mentions(words, timerPatterns)) {
      if (_mentions(words, _timerStopPatterns)) {
        return _VoiceCommand.cancelTimer;
      }
      if (_mentions(words, _timerPausePatterns)) {
        return _VoiceCommand.pauseTimer;
      }
      // „Timer weiter“ resumes; „Timer weiter auf 5 Minuten“ sets a new time.
      if (_mentions(words, _timerResumePatterns) &&
          _parseDuration(command) == null) {
        return _VoiceCommand.resumeTimer;
      }
    }
    if (_mentions(words, _commandPatterns[_VoiceCommand.ingredients]!) &&
        _mentions(words, _closePatterns)) {
      return _VoiceCommand.hideIngredients;
    }
    for (final MapEntry(key: type, value: patterns)
        in _commandPatterns.entries) {
      if (_mentions(words, patterns)) return type;
    }
    return null;
  }

  /// Whether a pattern from [_commandPatterns] occurs as a whole word.
  /// A negated word („nicht weiter“) doesn't count.
  static bool _mentions(List<String> words, List<String> patterns) {
    final text = ' ${words.join(' ')} ';
    for (final pattern in patterns) {
      if (pattern.contains(' ')) {
        if (text.contains(' $pattern ')) return true;
        continue;
      }
      final isStem = pattern.endsWith('*');
      final key = isStem ? pattern.substring(0, pattern.length - 1) : pattern;
      for (var i = 0; i < words.length; i++) {
        final matches = isStem ? words[i].startsWith(key) : words[i] == key;
        if (matches && (i == 0 || !_negations.contains(words[i - 1]))) {
          return true;
        }
      }
    }
    return false;
  }

  String _commandLabel(_VoiceCommand type, String command) => switch (type) {
    _VoiceCommand.undo => 'Rückgängig',
    _VoiceCommand.help => 'Hilfe',
    _VoiceCommand.previous => 'Zurück',
    _VoiceCommand.repeat => 'Wiederholen',
    _VoiceCommand.ingredients => 'Zutaten',
    _VoiceCommand.hideIngredients => 'Zutaten schließen',
    _VoiceCommand.cancelTimer => 'Timer stoppen',
    _VoiceCommand.pauseTimer => 'Timer pausieren',
    _VoiceCommand.resumeTimer => 'Timer fortsetzen',
    _VoiceCommand.timer => switch (_parseDuration(command)) {
      final duration? => 'Timer ${_describeDuration(duration)}',
      null => 'Timer',
    },
    _VoiceCommand.pause => 'Pause',
    _VoiceCommand.next => 'Weiter',
  };

  Future<void> _runCommand(_VoiceCommand type, String command) async {
    switch (type) {
      case _VoiceCommand.undo:
        await undo();
      case _VoiceCommand.help:
        feedback = _helpText;
        notifyListeners();
        await _speak(feedback);
      case _VoiceCommand.cancelTimer:
        await cancelTimer();
      case _VoiceCommand.pauseTimer:
        await pauseTimer();
      case _VoiceCommand.resumeTimer:
        await resumeTimer();
      case _VoiceCommand.hideIngredients:
        hideIngredients();
      case _VoiceCommand.previous:
        await previousStep();
      case _VoiceCommand.repeat:
        await repeatStep();
      case _VoiceCommand.ingredients:
        showIngredients();
        final ingredients = recipe?.ingredients.join(', ');
        if (ingredients != null) {
          await _speak('Die Zutaten sind: $ingredients.');
        }
      case _VoiceCommand.timer:
        final duration = _parseDuration(command);
        if (duration == null) {
          feedback =
              'Wie lange soll der Timer laufen? '
              'Sag zum Beispiel „Timer fünf Minuten“.';
          notifyListeners();
          await _speak(feedback);
        } else {
          await startTimer(duration);
        }
      case _VoiceCommand.pause:
        if (!isPaused) await togglePause();
      case _VoiceCommand.next:
        if (isPaused) {
          await togglePause();
        } else {
          await nextStep();
        }
    }
  }

  static Iterable<String> _words(String command) =>
      command.split(RegExp(r'[^a-zäöüß0-9]+')).where((word) => word.isNotEmpty);

  /// Replaces a word that is close to a command keyword, e.g. „leiter“ with
  /// „weiter“, so the app can ask whether that command was meant.
  static String? _fuzzyCorrect(String command) {
    final words = _words(command).toList();
    String? best;
    var bestIndex = -1;
    var bestDistance = 3;
    for (var i = 0; i < words.length; i++) {
      if (words[i].length < 4) continue;
      for (final keyword in _fuzzyKeywords) {
        final allowed = keyword.length <= 5 ? 1 : 2;
        final distance = _editDistance(words[i], keyword);
        if (distance <= allowed && distance < bestDistance) {
          best = keyword;
          bestIndex = i;
          bestDistance = distance;
        }
      }
    }
    if (best == null) return null;
    words[bestIndex] = best;
    return words.join(' ');
  }

  static int _editDistance(String a, String b) {
    var previous = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final current = List<int>.filled(b.length + 1, i);
      for (var j = 1; j <= b.length; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        current[j] = [
          current[j - 1] + 1,
          previous[j] + 1,
          previous[j - 1] + cost,
        ].reduce(min);
      }
      previous = current;
    }
    return previous[b.length];
  }

  static const _ordinals = {
    'eins': 1,
    'erste': 1,
    'erstes': 1,
    'ersten': 1,
    'zwei': 2,
    'zweite': 2,
    'zweites': 2,
    'zweiten': 2,
    'drei': 3,
    'dritte': 3,
    'drittes': 3,
    'dritten': 3,
  };

  /// Finds a recipe by number („Rezept zwei“, „das dritte Rezept“) or by its
  /// name or part of it („Tomatenpasta“, „Pfannkuchen“).
  int? _findRecipeIndex(String command) {
    final words = _words(command).toList();
    for (var i = 0; i < words.length; i++) {
      final number = int.tryParse(words[i]) ?? _ordinals[words[i]];
      if (number == null || number < 1 || number > recipes.length) continue;
      final before = i > 0 ? words[i - 1] : '';
      final after = i + 1 < words.length ? words[i + 1] : '';
      if (before == 'rezept' || before == 'nummer' || after == 'rezept') {
        return number - 1;
      }
    }

    // Score each recipe by how much of the spoken text appears in its name;
    // short words like „die“ or „ofen“ are too ambiguous to count.
    int? best;
    var bestScore = 0;
    var tied = false;
    for (var index = 0; index < recipes.length; index++) {
      final nameWords = _words(recipes[index].name.toLowerCase()).toList();
      var score = 0;
      for (final word in words) {
        if (word.length >= 5 && nameWords.any((name) => name.contains(word))) {
          score += word.length;
        }
      }
      if (score > bestScore) {
        best = index;
        bestScore = score;
        tied = false;
      } else if (score > 0 && score == bestScore) {
        tied = true;
      }
    }
    return tied ? null : best;
  }

  static const _durationUnits = {
    'sekunde': 1,
    'sekunden': 1,
    'sek': 1,
    'minute': 60,
    'minuten': 60,
    'min': 60,
    'stunde': 3600,
    'stunden': 3600,
    'std': 3600,
  };
  static const _halfWords = {'halb', 'halbe', 'halben'};
  // Articles count as „one“ before a unit („eine Stunde“), but not alone:
  // „Stell einen Timer“ has no duration.
  static const _articles = {'ein', 'eine', 'einen', 'einer'};
  static const _ones = {
    'ein': 1,
    'eins': 1,
    'eine': 1,
    'einen': 1,
    'einer': 1,
    'zwei': 2,
    'zwo': 2,
    'drei': 3,
    'vier': 4,
    'fünf': 5,
    'fuenf': 5,
    'sechs': 6,
    'sieben': 7,
    'acht': 8,
    'neun': 9,
  };
  static const _teens = {
    'zehn': 10,
    'elf': 11,
    'zwölf': 12,
    'zwoelf': 12,
    'dreizehn': 13,
    'vierzehn': 14,
    'fünfzehn': 15,
    'fuenfzehn': 15,
    'sechzehn': 16,
    'siebzehn': 17,
    'achtzehn': 18,
    'neunzehn': 19,
  };
  static const _tens = {
    'zwanzig': 20,
    'dreißig': 30,
    'dreissig': 30,
    'vierzig': 40,
    'fünfzig': 50,
    'fuenfzig': 50,
    'sechzig': 60,
    'siebzig': 70,
    'achtzig': 80,
    'neunzig': 90,
  };

  /// Reads a duration such as „fünf Minuten“, „eine halbe Stunde“,
  /// „1 Minute 30 Sekunden“, „anderthalb Stunden“ or just „zehn“ (minutes).
  static Duration? _parseDuration(String command) {
    final tokens = RegExp(r'\d+(?:[.,]\d+)?|[a-zäöüß]+')
        .allMatches(command)
        .map((match) => match.group(0)!)
        .toList();
    var seconds = 0.0;
    var hasUnit = false;
    double? looseNumber;
    for (var i = 0; i < tokens.length; i++) {
      final unit = _durationUnits[tokens[i]];
      if (unit == null) {
        if (!_articles.contains(tokens[i])) {
          looseNumber = _parseNumber(tokens[i]) ?? looseNumber;
        }
        continue;
      }
      final before = i > 0 ? tokens[i - 1] : '';
      final amount = _halfWords.contains(before) ? 0.5 : _parseNumber(before);
      if (amount != null) {
        seconds += amount * unit;
        hasUnit = true;
      }
    }
    if (!hasUnit && looseNumber != null) seconds = looseNumber * 60;
    final total = seconds.round();
    return total > 0 ? Duration(seconds: total) : null;
  }

  static double? _parseNumber(String word) {
    final digits = double.tryParse(word.replaceAll(',', '.'));
    if (digits != null) return digits;
    if (word == 'anderthalb') return 1.5;
    if (word.endsWith('einhalb') && word.length > 'einhalb'.length) {
      final whole = _parseInteger(word.substring(0, word.length - 7));
      return whole == null ? null : whole + 0.5;
    }
    return _parseInteger(word)?.toDouble();
  }

  /// German number words up to 999, e.g. „fünfundzwanzig“, „hundertzwanzig“.
  static int? _parseInteger(String word) {
    var rest = word;
    var total = 0;
    final hundred = rest.indexOf('hundert');
    if (hundred >= 0) {
      final prefix = rest.substring(0, hundred);
      final hundreds = prefix.isEmpty ? 1 : _ones[prefix];
      if (hundreds == null) return null;
      total = hundreds * 100;
      rest = rest.substring(hundred + 'hundert'.length);
      if (rest.startsWith('und')) rest = rest.substring(3);
      if (rest.isEmpty) return total;
    }
    final direct = _ones[rest] ?? _teens[rest] ?? _tens[rest];
    if (direct != null) return total + direct;
    final und = rest.indexOf('und');
    if (und > 0) {
      final one = _ones[rest.substring(0, und)];
      final ten = _tens[rest.substring(und + 3)];
      if (one != null && ten != null) return total + one + ten;
    }
    return null;
  }

  static String _describeDuration(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes % 60;
    final seconds = duration.inSeconds % 60;
    return [
      if (hours > 0) '$hours ${hours == 1 ? 'Stunde' : 'Stunden'}',
      if (minutes > 0) '$minutes ${minutes == 1 ? 'Minute' : 'Minuten'}',
      if (seconds > 0) '$seconds ${seconds == 1 ? 'Sekunde' : 'Sekunden'}',
    ].join(' ');
  }

  String get formattedTimer {
    final hours = timerSeconds ~/ 3600;
    final minutes = (timerSeconds ~/ 60 % 60).toString().padLeft(2, '0');
    final seconds = (timerSeconds % 60).toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }

  @override
  void dispose() {
    _timer?.cancel();
    _restartTimer?.cancel();
    _alarmTimeout?.cancel();
    _highlightTimer?.cancel();
    unawaited(_speech.cancel());
    unawaited(_tts.stop());
    _sounds.dispose();
    super.dispose();
  }
}
