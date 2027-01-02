import 'dart:convert';
import 'batch.dart';

/// Sikkerhetskopi av bryggloggen. Passordet til Home Assistant er ikke med.
class Backup {
  static const _app = 'wergeland-bryggekalkulator';
  static const _format = 1;

  final List<Batch> batches;
  final int startNumber;
  final List<String>? sourceWater;

  /// Antall brygg i filen som ikke lot seg lese.
  final int unreadable;

  const Backup({
    required this.batches,
    required this.startNumber,
    this.sourceWater,
    this.unreadable = 0,
  });

  String encode(DateTime now) => const JsonEncoder.withIndent(' ').convert({
        'app': _app,
        'format': _format,
        'savedAt': now.toIso8601String(),
        'startNumber': startNumber,
        if (sourceWater != null) 'sourceWater': sourceWater,
        'batches': [for (final b in batches) b.toJson()],
      });

  /// Kaster [FormatException] med en tekst som kan vises til brukeren.
  static Backup decode(String source) {
    final Map<String, dynamic> j;
    try {
      j = jsonDecode(source) as Map<String, dynamic>;
    } catch (_) {
      throw const FormatException('Filen er ikke en sikkerhetskopi herfra.');
    }
    if (j['app'] != _app || j['batches'] is! List) {
      throw const FormatException('Filen er ikke en sikkerhetskopi herfra.');
    }
    final format = j['format'];
    if (format is! int || format > _format) {
      throw const FormatException(
          'Filen er laget med en nyere utgave. Oppdater appen først.');
    }
    final list = j['batches'] as List;
    final read = Batch.readList(list).batches;
    final water = j['sourceWater'];
    final start = j['startNumber'];
    return Backup(
      batches: read,
      startNumber: start is int && start > 0 ? start : 1,
      sourceWater: water is List &&
              water.length == 6 &&
              water.every((v) => v is String && double.tryParse(v) != null)
          ? water.cast<String>()
          : null,
      unreadable: list.length - read.length,
    );
  }
}
