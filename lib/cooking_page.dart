part of 'main.dart';

class RecipeCookingPage extends StatefulWidget {
  const RecipeCookingPage({super.key});

  @override
  State<RecipeCookingPage> createState() => _RecipeCookingPageState();
}

class _RecipeCookingPageState extends State<RecipeCookingPage> {
  @override
  void initState() {
    super.initState();
    // Keep the screen on while cooking; hands are often wet or busy.
    unawaited(_setWakelock(true));
  }

  @override
  void dispose() {
    unawaited(_setWakelock(false));
    super.dispose();
  }

  Future<void> _setWakelock(bool enabled) async {
    try {
      await WakelockPlus.toggle(enable: enabled);
    } catch (_) {
      // Not available (for example in tests); the app works without it.
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) unawaited(context.read<KitchenController>().leaveRecipe());
    },
    child: _buildPage(),
  );

  Widget _buildPage() => Consumer<KitchenController>(
    builder: (context, kitchen, _) {
      final recipe = kitchen.recipe;
      if (recipe == null) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }

      return Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 18, 8),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Zur Rezeptliste',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.arrow_back_rounded),
                      color: _ink,
                    ),
                    Expanded(
                      child: Text(
                        recipe.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Letzte Aktion rückgängig',
                      onPressed: kitchen.canUndo ? kitchen.undo : null,
                      icon: const Icon(Icons.undo_rounded),
                      color: _green,
                      style: kitchen.highlightedControl == CookingControl.undo
                          ? IconButton.styleFrom(
                              backgroundColor: _micOn,
                              foregroundColor: Colors.white,
                            )
                          : null,
                    ),
                    IconButton(
                      tooltip: 'Hilfe und Sprachbefehle',
                      onPressed: () {
                        unawaited(kitchen.stopVoice());
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const SpeechHelpPage(),
                          ),
                        );
                      },
                      icon: const Icon(Icons.help_outline_rounded),
                      color: _green,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                  children: [
                    Row(
                      children: [
                        Text(
                          'SCHRITT ${kitchen.stepIndex + 1}',
                          style: const TextStyle(
                            color: _green,
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.3,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${kitchen.stepIndex + 1} / ${recipe.steps.length}',
                          style: const TextStyle(
                            color: Color(0xFF888C83),
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: LinearProgressIndicator(
                        value: (kitchen.stepIndex + 1) / recipe.steps.length,
                        minHeight: 5,
                        backgroundColor: const Color(0xFFE6E8E1),
                        color: _green,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x0C27362D),
                            blurRadius: 18,
                            offset: Offset(0, 7),
                          ),
                        ],
                      ),
                      child: Text(
                        recipe.steps[kitchen.stepIndex],
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 20,
                          height: 1.55,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    if (kitchen.timerSeconds > 0 || kitchen.alarmRinging) ...[
                      const SizedBox(height: 16),
                      _TimerCard(kitchen: kitchen),
                    ],
                    if (kitchen.ingredientsVisible) ...[
                      const SizedBox(height: 16),
                      _InlineIngredients(
                        recipe: recipe,
                        onClose: kitchen.hideIngredients,
                      ),
                    ],
                    const SizedBox(height: 26),
                    _CookingControls(kitchen: kitchen),
                  ],
                ),
              ),
              _MicrophoneDock(kitchen: kitchen),
            ],
          ),
        ),
      );
    },
  );
}

class _CookingControls extends StatelessWidget {
  const _CookingControls({required this.kitchen});

  final KitchenController kitchen;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      _IconControl(
        icon: Icons.arrow_back_rounded,
        label: 'Vorheriger Schritt',
        onPressed: kitchen.previousStep,
        highlighted: kitchen.highlightedControl == CookingControl.previous,
      ),
      _IconControl(
        icon: kitchen.isPaused ? Icons.play_arrow_rounded : Icons.stop_rounded,
        label: kitchen.isPaused ? 'Anleitung starten' : 'Anleitung stoppen',
        prominent: true,
        onPressed: kitchen.togglePause,
        highlighted: kitchen.highlightedControl == CookingControl.pause,
      ),
      _IconControl(
        icon: Icons.arrow_forward_rounded,
        label: 'Nächster Schritt',
        onPressed: kitchen.nextStep,
        highlighted: kitchen.highlightedControl == CookingControl.next,
      ),
      _IconControl(
        icon: Icons.replay_rounded,
        label: 'Schritt wiederholen',
        onPressed: kitchen.repeatStep,
        highlighted: kitchen.highlightedControl == CookingControl.repeat,
      ),
      _IconControl(
        icon: Icons.timer_outlined,
        label: 'Timer einstellen',
        onPressed: () => _showTimerDialog(context, kitchen),
        highlighted: kitchen.highlightedControl == CookingControl.timer,
      ),
      _IconControl(
        icon: Icons.menu_book_rounded,
        label: kitchen.ingredientsVisible
            ? 'Zutaten ausblenden'
            : 'Zutaten anzeigen',
        onPressed: kitchen.ingredientsVisible
            ? kitchen.hideIngredients
            : kitchen.showIngredients,
        highlighted: kitchen.highlightedControl == CookingControl.ingredients,
      ),
    ],
  );
}

class _IconControl extends StatelessWidget {
  const _IconControl({
    required this.icon,
    required this.label,
    required this.onPressed,
    required this.highlighted,
    this.prominent = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool prominent;

  /// Briefly true after the action ran, by touch or by voice.
  final bool highlighted;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: IconButton(
        tooltip: label,
        onPressed: onPressed,
        icon: Icon(icon),
        iconSize: 21,
        style: IconButton.styleFrom(
          backgroundColor: highlighted
              ? _micOn
              : prominent
              ? _green
              : Colors.white,
          foregroundColor: highlighted || prominent ? Colors.white : _ink,
          minimumSize: const Size(44, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
        ),
      ),
    ),
  );
}

class _MicrophoneDock extends StatelessWidget {
  const _MicrophoneDock({required this.kitchen});

  final KitchenController kitchen;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
    decoration: const BoxDecoration(
      color: _cream,
      border: Border(top: BorderSide(color: Color(0xFFE9E7DF))),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (kitchen.recognizedText.isNotEmpty)
          Text(
            'Erkannt: „${kitchen.recognizedText}“',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _ink,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        Text(
          kitchen.feedback,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Color(0xFF59645A),
            fontSize: 13,
            height: 1.35,
          ),
        ),
        if (kitchen.pendingLabel != null) ...[
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              OutlinedButton(
                onPressed: () => kitchen.answerPending(yes: false),
                child: const Text('Nein'),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: () => kitchen.answerPending(yes: true),
                child: Text('Ja, ${kitchen.pendingLabel}'),
              ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        _MicButton(
          kitchen: kitchen,
          idleTooltip: 'Sprachbefehl geben',
          onPressed: kitchen.toggleListening,
          size: 62,
        ),
        const SizedBox(height: 4),
        Text(
          kitchen.voiceStatus,
          style: const TextStyle(
            color: Color(0xFF59645A),
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        _SettingsLink(kitchen: kitchen),
      ],
    ),
  );
}

class _InlineIngredients extends StatelessWidget {
  const _InlineIngredients({required this.recipe, required this.onClose});

  final Recipe recipe;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(18, 8, 8, 18),
    decoration: BoxDecoration(
      color: const Color(0xFFE9EDE3),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Zutaten für ${recipe.name}',
                style: const TextStyle(
                  color: _ink,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Zutaten schließen',
              onPressed: onClose,
              icon: const Icon(Icons.close_rounded),
              color: _ink,
            ),
          ],
        ),
        ...recipe.ingredients.map(
          (ingredient) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Text(
              '·  $ingredient',
              style: const TextStyle(color: Color(0xFF59645A), fontSize: 13),
            ),
          ),
        ),
      ],
    ),
  );
}

class _TimerCard extends StatelessWidget {
  const _TimerCard({required this.kitchen});

  final KitchenController kitchen;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 14),
    decoration: BoxDecoration(
      color: kitchen.alarmRinging
          ? const Color(0xFFF6D7CF)
          : const Color(0xFFF4E9DD),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Row(
      children: [
        Icon(
          kitchen.alarmRinging ? Icons.alarm_rounded : Icons.timer_outlined,
          color: kitchen.alarmRinging
              ? const Color(0xFFB0412E)
              : const Color(0xFFAA7043),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Text(
            kitchen.alarmRinging
                ? 'Timer abgelaufen'
                : kitchen.timerPaused
                ? 'Küchentimer (pausiert)'
                : 'Küchentimer',
            style: const TextStyle(
              color: _ink,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (kitchen.alarmRinging)
          FilledButton(
            onPressed: kitchen.stopAlarm,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFB0412E),
            ),
            child: const Text('Alarm aus'),
          )
        else ...[
          Text(
            kitchen.formattedTimer,
            style: const TextStyle(
              color: _ink,
              fontFeatures: [FontFeature.tabularFigures()],
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(width: 6),
          IconButton(
            tooltip: kitchen.timerPaused
                ? 'Timer fortsetzen'
                : 'Timer pausieren',
            onPressed: kitchen.toggleTimerPause,
            icon: Icon(
              kitchen.timerPaused
                  ? Icons.play_arrow_rounded
                  : Icons.pause_rounded,
            ),
            color: _ink,
          ),
          IconButton(
            tooltip: 'Timer stoppen',
            onPressed: kitchen.cancelTimer,
            icon: const Icon(Icons.stop_rounded),
            color: _ink,
          ),
        ],
      ],
    ),
  );
}
