part of 'main.dart';

class KitchenHomePage extends StatelessWidget {
  const KitchenHomePage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Consumer<KitchenController>(
        builder: (context, kitchen, _) {
          if (kitchen.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }
          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: const Color(0xFFE7EBDD),
                            borderRadius: BorderRadius.circular(15),
                          ),
                          child: const Icon(
                            Icons.restaurant_menu,
                            color: _green,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Text(
                          'Küchenstimme',
                          style: TextStyle(
                            color: _ink,
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          tooltip: 'Auswertung',
                          onPressed: () {
                            unawaited(kitchen.stopVoice());
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const EvaluationPage(),
                              ),
                            );
                          },
                          icon: const Icon(Icons.analytics_outlined),
                          color: _green,
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 8),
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
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.white,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 30),
                    const Text(
                      'Was kochen wir?',
                      style: TextStyle(
                        color: _ink,
                        fontSize: 29,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.8,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Wähle ein Rezept und lass dich Schritt für Schritt begleiten.',
                      style: TextStyle(
                        color: Color(0xFF71766F),
                        fontSize: 14,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 18),
                    _HomeVoiceCard(
                      kitchen: kitchen,
                      onFinalResult: (text, confidence) async {
                        final selected = await kitchen.selectRecipeFromSpeech(
                          text,
                          confidence,
                        );
                        if (!selected || !context.mounted) return;
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const RecipeCookingPage(),
                          ),
                        );
                        await kitchen.announceRecipe();
                      },
                    ),
                    if (kitchen.timerSeconds > 0 || kitchen.alarmRinging) ...[
                      const SizedBox(height: 12),
                      _TimerCard(kitchen: kitchen),
                    ],
                    const SizedBox(height: 22),
                    ...List.generate(
                      kitchen.recipes.length,
                      (index) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _RecipeListTile(
                          recipe: kitchen.recipes[index],
                          onTap: () {
                            kitchen.openRecipe(index);
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const RecipeCookingPage(),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class _HomeVoiceCard extends StatelessWidget {
  const _HomeVoiceCard({required this.kitchen, required this.onFinalResult});

  final KitchenController kitchen;
  final Future<void> Function(String text, double confidence) onFinalResult;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
    decoration: BoxDecoration(
      color: const Color(0xFFE9EDE3),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                kitchen.handsFree ? kitchen.voiceStatus : 'Rezept ansagen',
                style: const TextStyle(
                  color: _ink,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              if (kitchen.recognizedText.isNotEmpty)
                Text(
                  'Erkannt: „${kitchen.recognizedText}“',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 12,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              Text(
                kitchen.feedback,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF59645A),
                  fontSize: 12,
                  height: 1.35,
                ),
              ),
              _SettingsLink(kitchen: kitchen),
            ],
          ),
        ),
        const SizedBox(width: 8),
        _MicButton(
          kitchen: kitchen,
          idleTooltip: 'Rezept per Sprache auswählen',
          onPressed: () =>
              kitchen.toggleListening(onFinalResult: onFinalResult),
          size: 48,
        ),
      ],
    ),
  );
}

/// Shortcut to the system settings once the mic was permanently denied.
class _SettingsLink extends StatelessWidget {
  const _SettingsLink({required this.kitchen});

  final KitchenController kitchen;

  @override
  Widget build(BuildContext context) =>
      (kitchen.micStatus?.isPermanentlyDenied ?? false)
      ? TextButton.icon(
          onPressed: kitchen.openMicSettings,
          icon: const Icon(Icons.settings_outlined, size: 18),
          label: const Text('Einstellungen öffnen'),
        )
      : const SizedBox.shrink();
}

/// Green while listening, grey otherwise; the icon shows when the app talks.
class _MicButton extends StatelessWidget {
  const _MicButton({
    required this.kitchen,
    required this.idleTooltip,
    required this.onPressed,
    required this.size,
  });

  final KitchenController kitchen;
  final String idleTooltip;
  final VoidCallback onPressed;
  final double size;

  @override
  Widget build(BuildContext context) => IconButton.filled(
    tooltip: kitchen.handsFree ? 'Sprachsteuerung beenden' : idleTooltip,
    onPressed: onPressed,
    icon: Icon(switch (kitchen.voiceState) {
      VoiceState.listening => Icons.mic,
      VoiceState.speaking => Icons.volume_up_rounded,
      _ => kitchen.handsFree ? Icons.mic_none_rounded : Icons.mic_off_rounded,
    }),
    iconSize: size * 0.45,
    style: IconButton.styleFrom(
      backgroundColor: kitchen.isListening ? _micOn : _micOff,
      foregroundColor: Colors.white,
      fixedSize: Size(size, size),
    ),
  );
}

class _RecipeListTile extends StatelessWidget {
  const _RecipeListTile({required this.recipe, required this.onTap});

  final Recipe recipe;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(20),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Row(
          children: [
            Container(
              width: 66,
              height: 66,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFFF4F1E9),
                borderRadius: BorderRadius.circular(17),
              ),
              child: Text(recipe.icon, style: const TextStyle(fontSize: 34)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    recipe.name,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    recipe.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF777D74),
                      fontSize: 12,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    '${recipe.duration} Min. · ${recipe.steps.length} Schritte',
                    style: const TextStyle(
                      color: _green,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right_rounded, color: _green),
          ],
        ),
      ),
    ),
  );
}

class SpeechHelpPage extends StatelessWidget {
  const SpeechHelpPage({super.key});

  static const _commands = <(IconData, String, String)>[
    (
      Icons.restaurant_menu_rounded,
      'Rezept auswählen',
      'Sage den Rezeptnamen oder einen Teil davon, zum Beispiel '
          '„Tomatenpasta“, oder „Rezept zwei“.',
    ),
    (
      Icons.arrow_forward_rounded,
      'Weiter',
      'Zum nächsten Zubereitungsschritt. Auch: „Nächster Schritt“.',
    ),
    (Icons.arrow_back_rounded, 'Zurück', 'Zum vorherigen Zubereitungsschritt.'),
    (
      Icons.replay_rounded,
      'Nochmal',
      'Liest den aktuellen Schritt erneut vor. Auch: „Wiederholen“.',
    ),
    (
      Icons.menu_book_rounded,
      'Zutaten',
      'Zeigt die Zutaten des ausgewählten Rezepts. „Zutaten schließen“ '
          'blendet sie wieder aus.',
    ),
    (
      Icons.timer_outlined,
      'Timer fünf Minuten',
      'Startet einen Timer, auch mit Sekunden oder Stunden, zum Beispiel '
          '„Timer eine halbe Stunde“. Höchstens vier Stunden.',
    ),
    (
      Icons.timer_off_outlined,
      'Timer stoppen',
      'Beendet den laufenden Timer. „Timer pausieren“ hält ihn an, '
          '„Timer fortsetzen“ lässt ihn weiterlaufen.',
    ),
    (
      Icons.pause_rounded,
      'Pause',
      'Pausiert die Anleitung und den Timer. Mit „Weiter“ geht es weiter.',
    ),
    (Icons.undo_rounded, 'Rückgängig', 'Macht die letzte Aktion rückgängig.'),
    (Icons.help_outline_rounded, 'Hilfe', 'Liest die wichtigsten Befehle vor.'),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: IconButton(
        tooltip: 'Zurück',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.arrow_back_rounded),
      ),
      title: const Text('Hilfe und Sprachbefehle'),
      titleTextStyle: const TextStyle(
        color: _ink,
        fontSize: 18,
        fontWeight: FontWeight.w800,
      ),
      backgroundColor: _cream,
    ),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: [
        const Text(
          'Sag einfach, was du brauchst.',
          style: TextStyle(
            color: _ink,
            fontSize: 23,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 7),
        const Text(
          'Tippe auf das Mikrofon und nenne einen Befehl. Auf der Startseite '
          'kannst du ein Rezept per Namen oder Nummer auswählen.',
          style: TextStyle(
            color: Color(0xFF71766F),
            fontSize: 14,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 18),
        ..._commands.map(
          (command) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(17),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(command.$1, color: _green, size: 22),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          command.$2,
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          command.$3,
                          style: const TextStyle(
                            color: Color(0xFF71766F),
                            fontSize: 12,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Mikrofon-Status',
          style: TextStyle(
            color: _ink,
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 10),
        const _MicStatusRow(
          color: _micOn,
          icon: Icons.mic,
          text: 'Grünes Mikrofon: Die App hört zu.',
        ),
        const _MicStatusRow(
          color: _micOff,
          icon: Icons.mic_none_rounded,
          text: 'Graues Mikrofon: Die App hört gerade nicht zu.',
        ),
        const _MicStatusRow(
          color: _micOff,
          icon: Icons.volume_up_rounded,
          text: 'Lautsprecher: Die App spricht und hört danach wieder zu.',
        ),
        const _MicStatusRow(
          color: _micOff,
          icon: Icons.mic_off_rounded,
          text:
              'Durchgestrichen: Sprachsteuerung aus. Tippe auf das Mikrofon, '
              'um sie einzuschalten.',
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: const Color(0xFFE9EDE3),
            borderRadius: BorderRadius.circular(17),
          ),
          child: const Text(
            'Du kannst alle Funktionen auch jederzeit über die Symbole in der '
            'Kochansicht bedienen. Die Spracherkennung benötigt '
            'Mikrofonzugriff und eine deutsche Spracherkennung auf deinem Gerät.',
            style: TextStyle(
              color: Color(0xFF59645A),
              fontSize: 12,
              height: 1.45,
            ),
          ),
        ),
      ],
    ),
  );
}

class _MicStatusRow extends StatelessWidget {
  const _MicStatusRow({
    required this.color,
    required this.icon,
    required this.text,
  });

  final Color color;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        CircleAvatar(
          radius: 17,
          backgroundColor: color,
          foregroundColor: Colors.white,
          child: Icon(icon, size: 18),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(color: _ink, fontSize: 13, height: 1.4),
          ),
        ),
      ],
    ),
  );
}
