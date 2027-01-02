import 'package:flutter/material.dart';
import '../theme.dart';
import '../utils/calculations.dart';
import '../widgets/stepper_input.dart';
import '../widgets/gravity_drum_picker.dart';

class EmergencyScreen extends StatefulWidget {
  const EmergencyScreen({super.key});

  @override
  State<EmergencyScreen> createState() => _EmergencyScreenState();
}

class _EmergencyScreenState extends State<EmergencyScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nødhjelp'),
        bottom: TabBar(
          controller: _tabs,
          indicatorColor: AppTheme.amber,
          labelColor: AppTheme.amber,
          unselectedLabelColor: Colors.white38,
          labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
          tabs: const [
            Tab(text: 'Vørter-\njustering'),
            Tab(text: 'Strike-\nvann'),
            Tab(text: 'Hydrometer-\ntemp'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: const [
          _WortAdjustTab(),
          _StrikeWaterTab(),
          _HydrometerTempTab(),
        ],
      ),
    );
  }
}

// ── Tab 1: Vørter-/OG-justering ───────────────────────────────────────────────

class _WortAdjustTab extends StatefulWidget {
  const _WortAdjustTab();

  @override
  State<_WortAdjustTab> createState() => _WortAdjustTabState();
}

class _WortAdjustTabState extends State<_WortAdjustTab> {
  double _currentOG = 1.040;
  double _targetOG = 1.050;
  double _volumeL = 20.0;

  double get _dmeG => dmeNeededGrams(
      currentOG: _currentOG, targetOG: _targetOG, volumeLiters: _volumeL);
  double get _sugarG => sugarNeededGrams(
      currentOG: _currentOG, targetOG: _targetOG, volumeLiters: _volumeL);
  bool get _hasResult => _targetOG > _currentOG;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _InfoBox(
            text:
                'OG er for lav? Legg til spraymalt (DME) eller sukker for å nå målet.',
          ),
          const SizedBox(height: 20),
          GravityDrumPicker(
            key: const ValueKey('wort_cur'),
            label: 'MÅLT OG (NÅ)',
            initialValue: _currentOG,
            isSG: true,
            onChanged: (v) => setState(() => _currentOG = v),
          ),
          const SizedBox(height: 16),
          GravityDrumPicker(
            key: const ValueKey('wort_tgt'),
            label: 'ØNSKET OG (MÅL)',
            initialValue: _targetOG,
            isSG: true,
            onChanged: (v) => setState(() => _targetOG = v),
          ),
          const SizedBox(height: 16),
          StepperInput(
            label: 'VØRTERVOLUM',
            value: _volumeL,
            step: 1.0,
            min: 1.0,
            max: 200.0,
            unit: 'liter',
            decimals: 0,
            presets: const [20, 25, 30, 40, 50, 65, 100],
            onChanged: (v) => setState(() => _volumeL = v),
          ),
          const SizedBox(height: 24),
          if (_hasResult) ...[
            _ResultTile(
              label: 'Spraymalt (DME)',
              value: '${_dmeG.toStringAsFixed(0)} g',
              sub: '(${(_dmeG / 1000).toStringAsFixed(2)} kg)',
              icon: Icons.grain,
              color: AppTheme.amber,
            ),
            const SizedBox(height: 10),
            _ResultTile(
              label: 'Sukrose (vanlig sukker)',
              value: '${_sugarG.toStringAsFixed(0)} g',
              sub: 'Alternativ til DME',
              icon: Icons.science_outlined,
              color: const Color(0xFFFFB74D),
            ),
          ] else
            _WarningBox(
              text: _targetOG <= _currentOG
                  ? 'Mål-OG må være høyere enn målt OG'
                  : 'Juster verdiene',
            ),
        ],
      ),
    );
  }
}

// ── Tab 2: Strike water ───────────────────────────────────────────────────────

class _StrikeWaterTab extends StatefulWidget {
  const _StrikeWaterTab();

  @override
  State<_StrikeWaterTab> createState() => _StrikeWaterTabState();
}

class _StrikeWaterTabState extends State<_StrikeWaterTab> {
  double _ratio = 2.5;
  double _targetMash = 67.0;
  double _grainTemp = 20.0;

  double get _strikeTemp => strikeWaterTemp(
        ratio: _ratio,
        targetMashTemp: _targetMash,
        grainTemp: _grainTemp,
      );

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _InfoBox(
            text:
                'Hva skal strikevanntemperaturen være for å treffe ønsket mesketemperatur?',
          ),
          const SizedBox(height: 20),
          StepperInput(
            label: 'ØNSKET MESKETEMPERATUR',
            value: _targetMash,
            step: 0.5,
            min: 60.0,
            max: 75.0,
            unit: '°C',
            decimals: 1,
            presets: const [63, 65, 67, 68, 70, 72],
            onChanged: (v) => setState(() => _targetMash = v),
          ),
          const SizedBox(height: 16),
          StepperInput(
            label: 'KORNTEMPERATUR (romtemp)',
            value: _grainTemp,
            step: 1.0,
            min: 5.0,
            max: 35.0,
            unit: '°C',
            decimals: 0,
            presets: const [15, 18, 20, 22, 25],
            onChanged: (v) => setState(() => _grainTemp = v),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.surfaceVariant,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('VANN PER KILO MALT',
                    style: TextStyle(
                        color: Colors.white54,
                        fontSize: 12,
                        letterSpacing: 0.5)),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('2.0 L/kg',
                        style:
                            TextStyle(color: Colors.white30, fontSize: 11)),
                    Text('${_ratio.toStringAsFixed(1)} L/kg',
                        style: const TextStyle(
                            color: AppTheme.amber,
                            fontWeight: FontWeight.bold,
                            fontSize: 15)),
                    const Text('4.0 L/kg',
                        style:
                            TextStyle(color: Colors.white30, fontSize: 11)),
                  ],
                ),
                Slider(
                  value: _ratio,
                  min: 2.0,
                  max: 4.0,
                  divisions: 8,
                  activeColor: AppTheme.amber,
                  inactiveColor: AppTheme.surface,
                  onChanged: (v) => setState(() => _ratio = v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 24),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                  color: AppTheme.amber.withValues(alpha: 0.35), width: 1.5),
            ),
            child: Column(
              children: [
                const Text('STRIKEVANNTEMPERATUR',
                    style: TextStyle(
                        color: Colors.white38, fontSize: 11, letterSpacing: 2)),
                const SizedBox(height: 10),
                Text('${_strikeTemp.toStringAsFixed(1)} °C',
                    style: const TextStyle(
                        color: AppTheme.amber,
                        fontSize: 56,
                        fontWeight: FontWeight.bold,
                        height: 1)),
                const SizedBox(height: 6),
                Text(
                  'Varm vannet til ${_strikeTemp.toStringAsFixed(1)} °C\nfør du mesker inn malten',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white30, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Tab 3: Hydrometer-temperaturkorreksjon ────────────────────────────────────

class _HydrometerTempTab extends StatefulWidget {
  const _HydrometerTempTab();

  @override
  State<_HydrometerTempTab> createState() => _HydrometerTempTabState();
}

class _HydrometerTempTabState extends State<_HydrometerTempTab> {
  double _measuredOG = 1.050;
  double _tempC = 30.0;

  double get _corrected =>
      hydrometerTempCorrection(_measuredOG, _tempC);
  double get _diff => (_corrected - _measuredOG) * 1000;

  @override
  Widget build(BuildContext context) {
    final higher = _corrected > _measuredOG;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _InfoBox(
            text:
                'Hydrometre er kalibrert for 20 °C. Måler du varm vørter, viser den feil — juster her.',
          ),
          const SizedBox(height: 20),
          GravityDrumPicker(
            key: const ValueKey('hydro_sg'),
            label: 'AVLEST SG (på hydrometeret)',
            initialValue: _measuredOG,
            isSG: true,
            onChanged: (v) => setState(() => _measuredOG = v),
          ),
          const SizedBox(height: 16),
          StepperInput(
            label: 'VØRTERTEMPERATUR VED MÅLING',
            value: _tempC,
            step: 1.0,
            min: 0.0,
            max: 100.0,
            unit: '°C',
            decimals: 0,
            presets: const [10, 15, 20, 25, 30, 40, 50, 60, 70],
            onChanged: (v) => setState(() => _tempC = v),
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 24),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                  color: AppTheme.amber.withValues(alpha: 0.35), width: 1.5),
            ),
            child: Column(
              children: [
                const Text('KORRIGERT SG',
                    style: TextStyle(
                        color: Colors.white38, fontSize: 11, letterSpacing: 2)),
                const SizedBox(height: 10),
                Text(_corrected.toStringAsFixed(3),
                    style: const TextStyle(
                        color: AppTheme.amber,
                        fontSize: 56,
                        fontWeight: FontWeight.bold,
                        height: 1)),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceVariant,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${higher ? '+' : ''}${_diff.toStringAsFixed(1)} poeng '
                    '(${_tempC == 20 ? 'ingen korreksjon nødvendig' : higher ? 'vørter var varm' : 'vørter var kald'})',
                    style: TextStyle(
                      color: _tempC == 20
                          ? Colors.white38
                          : higher
                              ? Colors.orange
                              : const Color(0xFF4FC3F7),
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Delte widgets ─────────────────────────────────────────────────────────────

class _InfoBox extends StatelessWidget {
  final String text;

  const _InfoBox({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.amber.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border:
            Border.all(color: AppTheme.amber.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          const Icon(Icons.tips_and_updates_outlined,
              color: AppTheme.amber, size: 16),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                style: const TextStyle(
                    color: Colors.white60, fontSize: 13, height: 1.4)),
          ),
        ],
      ),
    );
  }
}

class _WarningBox extends StatelessWidget {
  final String text;

  const _WarningBox({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber, color: Colors.orange, size: 16),
          const SizedBox(width: 10),
          Text(text,
              style: const TextStyle(color: Colors.orange, fontSize: 13)),
        ],
      ),
    );
  }
}

class _ResultTile extends StatelessWidget {
  final String label;
  final String value;
  final String sub;
  final IconData icon;
  final Color color;

  const _ResultTile({
    required this.label,
    required this.value,
    required this.sub,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border:
            Border.all(color: color.withValues(alpha: 0.3), width: 1.5),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(
                        color: Colors.white60, fontSize: 13)),
                Text(sub,
                    style: const TextStyle(
                        color: Colors.white30, fontSize: 11)),
              ],
            ),
          ),
          Text(value,
              style: TextStyle(
                  color: color,
                  fontSize: 20,
                  fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}
