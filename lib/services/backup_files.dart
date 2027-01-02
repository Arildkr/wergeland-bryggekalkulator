import 'package:flutter/services.dart';

/// Androids egen filvelger. Brukeren velger selv sted, så appen trenger ingen
/// tilgang til filene på telefonen.
class BackupFiles {
  static const _channel = MethodChannel('wergeland/filer');

  /// True når filen er lagret, false når brukeren avbrøt.
  static Future<bool> save(String name, String text) async =>
      await _channel
          .invokeMethod<bool>('save', {'name': name, 'text': text}) ??
      false;

  /// Innholdet i filen brukeren valgte, eller null når det ble avbrutt.
  static Future<String?> open() => _channel.invokeMethod<String>('open');
}
