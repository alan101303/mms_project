part of 'main.dart';

class EvaluationPage extends StatelessWidget {
  const EvaluationPage({super.key});

  static String _percent(int part, int whole) =>
      whole == 0 ? '–' : '${(100 * part / whole).round()} %';

  static String _time(DateTime time) => [
    time.hour,
    time.minute,
    time.second,
  ].map((part) => part.toString().padLeft(2, '0')).join(':');

  Future<void> _export(BuildContext context, KitchenController kitchen) async {
    final messenger = ScaffoldMessenger.of(context);
    final path = await kitchen.exportVoiceLog();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          path == null ? 'Export fehlgeschlagen.' : 'Gespeichert unter $path',
        ),
      ),
    );
  }

  Future<void> _confirmClear(
    BuildContext context,
    KitchenController kitchen,
  ) async {
    final clear = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Protokoll löschen?'),
        content: const Text(
          'Alle aufgezeichneten Spracheingaben gehen verloren.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Löschen'),
          ),
        ],
      ),
    );
    if (clear ?? false) kitchen.clearVoiceLog();
  }

  @override
  Widget build(BuildContext context) => Consumer<KitchenController>(
    builder: (context, kitchen, _) {
      final summary = VoiceLogSummary.of(kitchen.voiceLog);
      final rows = <(String, String)>[
        ('Spracheingaben', '${summary.total}'),
        (
          'Direkt ausgeführt',
          '${summary.executed} (${_percent(summary.executed, summary.total)})',
        ),
        (
          'Rückfragen',
          '${summary.questions} (${_percent(summary.questions, summary.total)})',
        ),
        (
          'Nicht verstanden',
          '${summary.notUnderstood} '
              '(${_percent(summary.notUnderstood, summary.total)})',
        ),
        (
          'Erkennungsrate (markiert)',
          '${summary.markedCorrect} von ${summary.marked} '
              '(${_percent(summary.markedCorrect, summary.marked)})',
        ),
        (
          'Rückmeldung unter 1 s',
          '${summary.underOneSecond} von ${summary.timed} '
              '(${_percent(summary.underOneSecond, summary.timed)})',
        ),
        (
          'Rückmeldezeit Median / Max',
          summary.medianMs == null
              ? '–'
              : '${summary.medianMs} ms / ${summary.maxMs} ms',
        ),
      ];

      return Scaffold(
        appBar: AppBar(
          title: const Text('Auswertung'),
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
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(17),
              ),
              child: Column(
                children: [
                  for (final (label, value) in rows)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              label,
                              style: const TextStyle(
                                color: Color(0xFF59645A),
                                fontSize: 13,
                              ),
                            ),
                          ),
                          Text(
                            value,
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Markiere jede Eingabe als richtig (✓) oder falsch (✗) erkannt, '
              'um die Erkennungsrate zu berechnen. Die Rückmeldezeit misst '
              'vom letzten erkannten Wort bis zum Bestätigungston.',
              style: TextStyle(
                color: Color(0xFF59645A),
                fontSize: 12,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: kitchen.voiceLog.isEmpty
                        ? null
                        : () => _export(context, kitchen),
                    icon: const Icon(Icons.download_rounded),
                    label: const Text('CSV exportieren'),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: kitchen.voiceLog.isEmpty
                      ? null
                      : () => _confirmClear(context, kitchen),
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text('Löschen'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (kitchen.voiceLog.isEmpty)
              const Text(
                'Noch keine Spracheingaben. Schalte in der Kochansicht das '
                'Mikrofon ein und sprich Befehle.',
                style: TextStyle(color: Color(0xFF59645A), fontSize: 13),
              ),
            for (final entry in kitchen.voiceLog.reversed)
              Card(
                elevation: 0,
                color: Colors.white,
                margin: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '„${entry.text}“',
                              style: const TextStyle(
                                color: _ink,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              [
                                _time(entry.time),
                                entry.detail.isEmpty
                                    ? entry.outcome.label
                                    : '${entry.outcome.label}: ${entry.detail}',
                                if (entry.feedbackMs != null)
                                  '${entry.feedbackMs} ms',
                                if (entry.confidence >= 0)
                                  'Konfidenz ${entry.confidence.toStringAsFixed(2)}',
                              ].join(' · '),
                              style: const TextStyle(
                                color: Color(0xFF59645A),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Richtig erkannt',
                        onPressed: () => kitchen.markLogEntry(entry, true),
                        icon: const Icon(Icons.check_rounded),
                        color: entry.correct == true ? Colors.white : _ink,
                        style: IconButton.styleFrom(
                          backgroundColor: entry.correct == true
                              ? _micOn
                              : null,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Falsch erkannt',
                        onPressed: () => kitchen.markLogEntry(entry, false),
                        icon: const Icon(Icons.close_rounded),
                        color: entry.correct == false ? Colors.white : _ink,
                        style: IconButton.styleFrom(
                          backgroundColor: entry.correct == false
                              ? const Color(0xFFB0412E)
                              : null,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}
