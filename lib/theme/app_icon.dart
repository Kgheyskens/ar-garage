import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'season.dart';

/// Wisselt het app-icoon op Android (kerst/halloween/pasen) via activity-aliassen in
/// AndroidManifest.xml en een MethodChannel in MainActivity.kt
/// (zie tools/android/thema_icoon_installeren.ps1).
///
/// Enkel in een release-build: `flutter run` start de app via het standaardicoon, en dat zou
/// mislukken als dat net uitgezet is. Een debug-build zet daarom altijd het standaardicoon terug.
/// Het wisselen gebeurt pas als de app naar de achtergrond gaat, zodat de launcher de app niet sluit.
class AppIcon {
  static const _channel = MethodChannel('streetforge/icon');
  static String? _applied;

  /// Wisselt het icoon echt mee (release-build op Android).
  static bool get supported => !kIsWeb && Platform.isAndroid && !kDebugMode;

  static Future<void> sync(SeasonState s) async {
    if (kIsWeb || !Platform.isAndroid) return;
    final want = s.icon && supported ? s.season.iconName : 'default';
    try {
      _applied ??= await _channel.invokeMethod<String>('current');
      if (_applied == want) return;
      final ok = await _channel.invokeMethod<bool>('set', {'name': want});
      if (ok == true) _applied = want;
    } on MissingPluginException {
      // MainActivity nog niet aangepast: gewoon niets doen
    } on PlatformException catch (e) {
      debugPrint('[AppIcon] $e');
    }
  }
}
