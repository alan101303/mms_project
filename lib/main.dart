import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'evaluation_log.dart';

part 'app.dart';
part 'models_services.dart';
part 'kitchen_controller.dart';
part 'home_page.dart';
part 'cooking_page.dart';
part 'timer_dialog.dart';
part 'permission_page.dart';
part 'evaluation_page.dart';

void main() {
  runApp(
    ChangeNotifierProvider(
      create: (_) => KitchenController()
        ..loadRecipes()
        ..loadVoiceLog()
        ..checkMicPermission(),
      child: const KitchenApp(),
    ),
  );
}
