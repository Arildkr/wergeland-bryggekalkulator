import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/batch.dart';

class BatchProvider extends ChangeNotifier {
  List<Batch> _batches = [];
  int _startNumber = 1;
  bool _loadDamaged = false;

  /// True når deler av loggen ikke kunne leses ved oppstart.
  bool get loadDamaged => _loadDamaged;

  List<Batch> get batches => List.unmodifiable(_batches);
  int get startNumber => _startNumber;

  int get nextBatchNumber {
    if (_batches.isEmpty) return _startNumber;
    final maxNum = _batches.map((b) => b.number).reduce((a, b) => a > b ? a : b);
    return maxNum + 1;
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _startNumber = prefs.getInt('batch_start_number') ?? 1;
    final jsonStr = prefs.getString('batches');
    if (jsonStr != null) {
      final result = Batch.listFromJson(jsonStr);
      _batches = result.batches..sort((a, b) => b.date.compareTo(a.date));
      _loadDamaged = result.damaged;
      // Ta vare på originalen før neste lagring skriver over den.
      // Aldri overskriv en eldre kopi.
      if (result.damaged && prefs.getString('batches_backup') == null) {
        await prefs.setString('batches_backup', jsonStr);
      }
    }
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('batches', Batch.listToJson(_batches));
  }

  Future<void> addBatch(Batch batch) async {
    _batches.insert(0, batch);
    notifyListeners();
    await _save();
  }

  Future<void> updateBatch(Batch updated) async {
    final idx = _batches.indexWhere((b) => b.id == updated.id);
    if (idx >= 0) {
      _batches[idx] = updated;
      notifyListeners();
      await _save();
    }
  }

  Future<void> deleteBatch(String id) async {
    _batches.removeWhere((b) => b.id == id);
    notifyListeners();
    await _save();
  }

  Future<void> setStartNumber(int n) async {
    _startNumber = n;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('batch_start_number', n);
  }
}
