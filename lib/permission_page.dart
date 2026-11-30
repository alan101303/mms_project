part of 'main.dart';

class PermissionPage extends StatelessWidget {
  const PermissionPage({super.key});

  static const _points = <(IconData, String)>[
    (
      Icons.mic,
      'Das Mikrofon ist nur aktiv, wenn das Mikrofon-Symbol grün ist.',
    ),
    (
      Icons.cloud_outlined,
      'Die Erkennung nutzt die Spracherkennung deines Geräts und braucht '
          'meist eine Internetverbindung.',
    ),
    (Icons.touch_app_outlined, 'Alles lässt sich auch per Touch bedienen.'),
  ];

  @override
  Widget build(BuildContext context) => Consumer<KitchenController>(
    builder: (context, kitchen, _) {
      final denied = kitchen.micStatus?.isPermanentlyDenied ?? false;
      return Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
            children: [
              const CircleAvatar(
                radius: 40,
                backgroundColor: Color(0xFFE7EBDD),
                foregroundColor: _green,
                child: Icon(Icons.mic, size: 40),
              ),
              const SizedBox(height: 24),
              const Text(
                'Sprachsteuerung erlauben',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _ink,
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Küchenstimme hört auf Befehle wie „Weiter“ oder „Timer fünf '
                'Minuten“, damit du das Display mit nassen Händen nicht '
                'berühren musst. Dafür braucht die App Zugriff auf das '
                'Mikrofon.',
                textAlign: TextAlign.center,
                style: TextStyle(color: _ink, fontSize: 15, height: 1.5),
              ),
              const SizedBox(height: 24),
              for (final (icon, text) in _points)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    children: [
                      Icon(icon, color: _green),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          text,
                          style: const TextStyle(
                            color: Color(0xFF59645A),
                            fontSize: 14,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              if (denied) ...[
                const Text(
                  'Der Mikrofonzugriff wurde abgelehnt. Du kannst ihn in den '
                  'Einstellungen unter „Berechtigungen“ erlauben.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFFB0412E), fontSize: 14),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: kitchen.openMicSettings,
                  icon: const Icon(Icons.settings_outlined),
                  label: const Text('Einstellungen öffnen'),
                ),
              ] else
                FilledButton.icon(
                  onPressed: kitchen.requestMicPermission,
                  icon: const Icon(Icons.mic),
                  label: const Text('Mikrofon freigeben'),
                ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: kitchen.skipVoiceSetup,
                child: const Text('Ohne Sprache fortfahren'),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// AP8: recognition rate and feedback times of the logged voice inputs.
