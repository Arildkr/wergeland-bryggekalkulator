import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/backup.dart';
import '../models/batch.dart';

class BatchProvider extends ChangeNotifier {
  static const _activeKey = 'active_batch_id';
  static const _waterKey = 'source_water';

  List<Batch> _batches = [];
  int _startNumber = 1;
  bool _loadDamaged = false;
  String? _activeId;

  /// True når deler av loggen ikke kunne leses ved oppstart.
  bool get loadDamaged => _loadDamaged;

  List<Batch> get batches => List.unmodifiable(_batches);
  int get startNumber => _startNumber;

  /// Brygget som kalkulatorene og timeren henter tall fra.
  Batch? get active => byId(_activeId);

  Batch? byId(String? id) {
    for (final b in _batches) {
      if (b.id == id) return b;
    }
    return null;
  }

  int get nextBatchNumber {
    if (_batches.isEmpty) return _startNumber;
    final maxNum = _batches.map((b) => b.number).reduce((a, b) => a > b ? a : b);
    return maxNum + 1;
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _startNumber = prefs.getInt('batch_start_number') ?? 1;
    _activeId = prefs.getString(_activeKey);
    final jsonStr = prefs.getString('batches');
    if (jsonStr != null) {
      final result = Batch.listFromJson(jsonStr);
      _batches = result.batches..sort(_newestFirst);
      _loadDamaged = result.damaged;
      // Ta vare på originalen før neste lagring skriver over den.
      // Aldri overskriv en eldre kopi.
      if (result.damaged && prefs.getString('batches_backup') == null) {
        await prefs.setString('batches_backup', jsonStr);
      }
    }
  }

  static int _newestFirst(Batch a, Batch b) => b.date.compareTo(a.date);

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('batches', Batch.listToJson(_batches));
  }

  Future<void> addBatch(Batch batch) async {
    _batches.insert(0, batch);
    notifyListeners();
    await _save();
  }

  /// Oppretter et brygg og tar det i bruk i kalkulatorene.
  Future<Batch> createBrew({
    required String name,
    required String style,
    required double volumeL,
    required double og,
  }) async {
    final now = DateTime.now();
    final number = nextBatchNumber;
    final batch = Batch(
      id: now.microsecondsSinceEpoch.toString(),
      number: number,
      name: name.isEmpty ? 'Brygg #$number' : name,
      date: now,
      og: og,
      style: style,
      volumeL: volumeL,
    );
    await addBatch(batch);
    await setActive(batch.id);
    return batch;
  }

  Future<void> updateBatch(Batch updated) async {
    final idx = _batches.indexWhere((b) => b.id == updated.id);
    if (idx >= 0) {
      _batches[idx] = updated;
      notifyListeners();
      await _save();
    }
  }

  /// Endrer den nyeste utgaven av brygget, så endringer fra flere skjermer ikke
  /// skriver over hverandre.
  Future<void> change(String id, Batch Function(Batch) edit) async {
    final current = byId(id);
    if (current != null) await updateBatch(edit(current));
  }

  Future<void> deleteBatch(String id) async {
    _batches.removeWhere((b) => b.id == id);
    if (_activeId == id) await setActive(null);
    notifyListeners();
    await _save();
  }

  Future<void> setActive(String? id) async {
    _activeId = id;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    if (id == null) {
      await prefs.remove(_activeKey);
    } else {
      await prefs.setString(_activeKey, id);
    }
  }

  Future<void> setStartNumber(int n) async {
    _startNumber = n;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('batch_start_number', n);
  }

  // ── Sikkerhetskopi ─────────────────────────────────────────────────────────

  Future<String> exportBackup() async {
    final prefs = await SharedPreferences.getInstance();
    return Backup(
      batches: _batches,
      startNumber: _startNumber,
      sourceWater: prefs.getStringList(_waterKey),
    ).encode(DateTime.now());
  }

  /// Brygg i kopien som mangler i loggen, og brygg som er annerledes der.
  ({List<Batch> added, List<Batch> changed}) compare(Backup backup) {
    final added = <Batch>[], changed = <Batch>[];
    for (final b in backup.batches) {
      final mine = byId(b.id);
      if (mine == null) {
        added.add(b);
      } else if (jsonEncode(mine.toJson()) != jsonEncode(b.toJson())) {
        changed.add(b);
      }
    }
    return (added: added, changed: changed);
  }

  /// Legger til brygg som mangler. Brygg som alt finnes, byttes bare ut når
  /// [replaceChanged] er true. Ingenting slettes.
  Future<void> restore(Backup backup, {bool replaceChanged = false}) async {
    final wasEmpty = _batches.isEmpty;
    final diff = compare(backup);
    for (final b in diff.added) {
      if (byId(b.id) == null) _batches.add(b);
    }
    if (replaceChanged) {
      for (final b in diff.changed) {
        _batches[_batches.indexWhere((m) => m.id == b.id)] = b;
      }
    }
    _batches.sort(_newestFirst);
    notifyListeners();
    await _save();

    final prefs = await SharedPreferences.getInstance();
    if (wasEmpty) await setStartNumber(backup.startNumber);
    final water = backup.sourceWater;
    if (water != null && prefs.getStringList(_waterKey) == null) {
      await prefs.setStringList(_waterKey, water);
    }
  }
}
