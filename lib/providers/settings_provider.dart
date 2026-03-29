import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum GravityUnit { sg, plato }

class SettingsProvider extends ChangeNotifier {
  GravityUnit _unit = GravityUnit.sg;

  GravityUnit get unit => _unit;
  bool get isSG => _unit == GravityUnit.sg;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final unitIndex = prefs.getInt('gravity_unit') ?? 0;
    _unit = GravityUnit.values[unitIndex];
  }

  Future<void> setUnit(GravityUnit unit) async {
    if (_unit == unit) return;
    _unit = unit;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('gravity_unit', unit.index);
  }
}
