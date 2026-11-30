import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mms_project/main.dart';

import 'fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const ttsChannel = MethodChannel('flutter_tts');

  group('stripWakeWord', () {
    test('returns the command after „Hey Koch“', () {
      expect(KitchenController.stripWakeWord('Hey Koch, weiter'), 'weiter');
      expect(KitchenController.stripWakeWord('hey koch weiter'), 'weiter');
      expect(
        KitchenController.stripWakeWord('Hey Koch Timer 1,5 Minuten'),
        'Timer 1,5 Minuten',
      );
    });

    test('accepts the spellings the recognizer produces', () {
      expect(KitchenController.stripWakeWord('hey coach weiter'), 'weiter');
      expect(KitchenController.stripWakeWord('Hallo Koch weiter'), 'weiter');
      expect(KitchenController.stripWakeWord('Okay Koch! Zutaten'), 'Zutaten');
    });

    test('is empty for the wake word alone', () {
      expect(KitchenController.stripWakeWord('Hey Koch'), '');
      expect(KitchenController.stripWakeWord('hey Koch.'), '');
    });

    test('is null without the wake word', () {
      expect(KitchenController.stripWakeWord('weiter'), isNull);
      expect(KitchenController.stripWakeWord('Koch die Nudeln'), isNull);
      expect(KitchenController.stripWakeWord('hey kochen wir'), isNull);
      expect(KitchenController.stripWakeWord('ich sag hey Koch'), isNull);
    });
  });

  group('handleUtterance', () {
    late FakeSoundEffects sounds;
    late KitchenController kitchen;

    setUp(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ttsChannel, (_) async => 1);
      sounds = FakeSoundEffects();
      kitchen = KitchenController(sounds: sounds);
      await kitchen.loadRecipes();
      kitchen
        ..openRecipe(0)
        ..isPaused = false;
    });

    tearDown(() {
      kitchen.dispose();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ttsChannel, null);
    });

    test('ignores a command without the wake word', () async {
      await kitchen.handleUtterance('weiter', 0.9);

      expect(kitchen.stepIndex, 0);
      expect(sounds.played, isEmpty);
      expect(kitchen.feedback, KitchenController.wakeHint);
    });

    test('runs a command that follows „Hey Koch“', () async {
      await kitchen.handleUtterance('Hey Koch, weiter', 0.9);

      expect(kitchen.stepIndex, 1);
      expect(sounds.played.last, UiSound.success);
    });

    test('„Hey Koch“ alone makes the next utterance a command', () async {
      await kitchen.handleUtterance('Hey Koch', 0.9);
      expect(kitchen.awake, isTrue);
      expect(kitchen.stepIndex, 0);

      await kitchen.handleUtterance('weiter', 0.9);
      expect(kitchen.stepIndex, 1);
      expect(kitchen.awake, isFalse);

      // Only once: the next command needs the wake word again.
      await kitchen.handleUtterance('weiter', 0.9);
      expect(kitchen.stepIndex, 1);
    });

    test('a follow-up question can be answered without the wake word',
        () async {
      await kitchen.handleUtterance('Hey Koch, weiter', 0.2);
      expect(kitchen.pendingLabel, 'Weiter');

      await kitchen.handleUtterance('ja', 0.9);
      expect(kitchen.stepIndex, 1);
    });
  });

  testWidgets('„Hey Koch“ alone stops waiting after the timeout',
      (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ttsChannel, (_) async => 1);
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ttsChannel, null),
    );
    final kitchen = KitchenController(sounds: FakeSoundEffects());
    addTearDown(kitchen.dispose);

    await kitchen.handleUtterance('Hey Koch', 0.9);
    expect(kitchen.awake, isTrue);

    await tester.pump(KitchenController.wakeTimeout);
    expect(kitchen.awake, isFalse);
    expect(kitchen.feedback, KitchenController.wakeHint);
  });
}
