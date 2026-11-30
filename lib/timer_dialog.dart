part of 'main.dart';

Future<void> _showTimerDialog(
  BuildContext context,
  KitchenController kitchen,
) async {
  final minutes = await showDialog<int>(
    context: context,
    builder: (_) => const _TimerDialog(),
  );
  if (minutes != null) await kitchen.startTimer(Duration(minutes: minutes));
}

class _TimerDialog extends StatefulWidget {
  const _TimerDialog();

  @override
  State<_TimerDialog> createState() => _TimerDialogState();
}

class _TimerDialogState extends State<_TimerDialog> {
  final TextEditingController _minutesController = TextEditingController();
  String? _errorText;

  void _startTimer() {
    final minutes = int.tryParse(_minutesController.text);
    if (minutes == null || minutes < 1 || minutes > 240) {
      setState(() {
        _errorText = 'Bitte gib eine Zeit zwischen 1 und 240 Minuten ein.';
      });
      return;
    }
    Navigator.of(context).pop(minutes);
  }

  @override
  void dispose() {
    _minutesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Timer einstellen'),
    content: TextField(
      controller: _minutesController,
      autofocus: true,
      keyboardType: TextInputType.number,
      onChanged: (_) {
        if (_errorText != null) setState(() => _errorText = null);
      },
      decoration: InputDecoration(
        labelText: 'Minuten',
        hintText: 'z. B. 5',
        suffixText: 'Min.',
        errorText: _errorText,
      ),
    ),
    actions: [
      IconButton(
        tooltip: 'Abbrechen',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.close_rounded),
      ),
      IconButton.filled(
        tooltip: 'Timer starten',
        onPressed: _startTimer,
        icon: const Icon(Icons.play_arrow_rounded),
      ),
    ],
  );
}

/// Screen 1 of the proposal: explains the mic before Android asks for it.
