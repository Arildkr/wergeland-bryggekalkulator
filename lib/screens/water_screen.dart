import 'package:flutter/material.dart';
import '../models/batch.dart';
import '../theme.dart';
import '../utils/calculations.dart';
import '../widgets/brew_link.dart';
import '../widgets/stepper_input.dart';

class WaterScreen extends StatefulWidget {
  /// Brygget tallene hører til. Null gir brygget som er i bruk.
  final String? brewId;

  const WaterScreen({super.key, this.brewId});

  @override
  State<WaterScreen> createState() => _WaterScreenState();
}

class _WaterScreenState extends State<WaterScreen>
    with BrewLinked {
  @override
  String? get requestedBrewId => widget.brewId;

  @override
  void readBrew(Batch b) {
    _maltKg = (b.maltKg ?? _maltKg).clamp(1, 60);
    _batchL = (b.volumeL ?? _batchL).clamp(5, 200);
    _ratio = (b.mashRatio ?? _ratio).clamp(2, 4);
    _evapL = (b.evapL ?? _evapL).clamp(0, 15);
    _absorptionPerKg = (b.absorptionPerKg ?? _absorptionPerKg).clamp(0.5, 1.2);
    _trubL = (b.trubL ?? _trubL).clamp(0, 5);
  }

  @override
  Batch writeBrew(Batch b) => b.copyWith(
        maltKg: _maltKg,
        volumeL: _batchL,
        mashRatio: _ratio,
        evapL: _evapL,
        absorptionPerKg: _absorptionPerKg,
        trubL: _trubL,
      );

  double _maltKg = 5.0;
  double _batchL = 20.0;
  double _ratio = 2.5;
  double _evapL = 3.0;
  double _absorptionPerKg = 0.8;
  double _trubL = 1.5;

  double get _mashL => mashWater(_maltKg, ratio: _ratio);
  double get _spargeL => spargeWater(_batchL, _maltKg,
      ratio: _ratio,
      absorptionPerKg: _absorptionPerKg,
      evaporationLiters: _evapL,
      trubLoss: _trubL);
  double get _totalL => _mashL + _spargeL;
  // Pre-boil: kompenserer for ~4% krymping ved kjøling (vørter er varm i kjelen)
  double get _preBoilL => (_batchL + _trubL) * 1.04 + _evapL;

  @override
  Widget build(BuildContext context) {
    return brewGuard(Scaffold(
      bottomNavigationBar: brewBar(),
      appBar: AppBar(
        title: const Text('Meskevann og skyllevann'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => resetValues(() {
              _maltKg = 5.0;
              _batchL = 20.0;
              _ratio = 2.5;
              _evapL = 3.0;
              _absorptionPerKg = 0.8;
              _trubL = 1.5;
            }),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            StepperInput(
              label: 'MALTMENGDE',
              value: _maltKg,
              step: 0.5,
              min: 1.0,
              max: 60.0,
              unit: 'kg',
              decimals: 1,
              presets: const [5, 6, 7, 8, 10, 12, 14, 16, 20, 25],
              onChanged: (v) => setState(() => _maltKg = v),
            ),
            const SizedBox(height: 16),
            StepperInput(
              label: 'VOLUM ETTER KOK',
              value: _batchL,
              step: 1.0,
              min: 5.0,
              max: 200.0,
              unit: 'liter',
              decimals: 0,
              presets: const [20, 25, 30, 40, 50, 65, 100],
              onChanged: (v) => setState(() => _batchL = v),
            ),
            const SizedBox(height: 16),
            StepperInput(
              label: 'TAP I KJELEN (bunnfall)',
              value: _trubL,
              step: 0.5,
              min: 0.0,
              max: 5.0,
              unit: 'liter',
              decimals: 1,
              presets: const [0.5, 1, 1.5, 2, 3],
              onChanged: (v) => setState(() => _trubL = v),
            ),
            const SizedBox(height: 16),
            StepperInput(
              label: 'KOKEFORDAMPNING',
              value: _evapL,
              step: 0.5,
              min: 0.0,
              max: 15.0,
              unit: 'liter',
              decimals: 1,
              presets: const [2, 3, 4, 5, 6, 8],
              onChanged: (v) => setState(() => _evapL = v),
            ),
            const SizedBox(height: 20),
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
                  const Text(
                    'VANN PER KILO MALT',
                    style: TextStyle(
                        color: Colors.white54,
                        fontSize: 12,
                        letterSpacing: 0.5),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('2.0 L/kg',
                          style: TextStyle(
                              color: Colors.white30, fontSize: 11)),
                      Text(
                        '${_ratio.toStringAsFixed(1)} L/kg',
                        style: const TextStyle(
                            color: AppTheme.amber,
                            fontWeight: FontWeight.bold,
                            fontSize: 15),
                      ),
                      const Text('4.0 L/kg',
                          style: TextStyle(
                              color: Colors.white30, fontSize: 11)),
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
                  const Text(
                    'KORNABSORPSJON',
                    style: TextStyle(
                        color: Colors.white54,
                        fontSize: 12,
                        letterSpacing: 0.5),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('0.5 L/kg',
                          style: TextStyle(
                              color: Colors.white30, fontSize: 11)),
                      Text(
                        '${_absorptionPerKg.toStringAsFixed(1)} L/kg',
                        style: const TextStyle(
                            color: AppTheme.amber,
                            fontWeight: FontWeight.bold,
                            fontSize: 15),
                      ),
                      const Text('1.2 L/kg',
                          style: TextStyle(
                              color: Colors.white30, fontSize: 11)),
                    ],
                  ),
                  Slider(
                    value: _absorptionPerKg,
                    min: 0.5,
                    max: 1.2,
                    divisions: 7,
                    activeColor: AppTheme.amber,
                    inactiveColor: AppTheme.surface,
                    onChanged: (v) =>
                        setState(() => _absorptionPerKg = v),
                  ),
                  const Text(
                    'Typisk 0.8 L/kg for godt modifisert malt · 1.0 L/kg for råkorn',
                    style: TextStyle(color: Colors.white24, fontSize: 11),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            _WaterResult(
              label: 'Meskevann',
              value: _mashL,
              icon: Icons.thermostat_outlined,
              description: 'Blandes direkte med malten',
              color: const Color(0xFF4FC3F7),
            ),
            const SizedBox(height: 12),
            _WaterResult(
              label: 'Skyllevann',
              value: _spargeL,
              icon: Icons.water_drop_outlined,
              description: 'Skyller restekstrakt fra malten',
              color: const Color(0xFF81C784),
            ),
            const SizedBox(height: 12),
            _WaterResult(
              label: 'Volum før kok',
              value: _preBoilL,
              icon: Icons.local_fire_department_outlined,
              description: 'Varm vørter i kjelen (inkl. 4% krymping)',
              color: const Color(0xFFFF8A65),
            ),
            const SizedBox(height: 12),
            _WaterResult(
              label: 'Totalt vannbehov',
              value: _totalL,
              icon: Icons.summarize_outlined,
              description: 'Meskevann + skyllevann',
              color: AppTheme.amber,
              highlight: true,
            ),
          ],
        ),
      ),
    ));
  }
}

class _WaterResult extends StatelessWidget {
  final String label;
  final double value;
  final IconData icon;
  final String description;
  final Color color;
  final bool highlight;

  const _WaterResult({
    required this.label,
    required this.value,
    required this.icon,
    required this.description,
    required this.color,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: highlight
            ? Border.all(color: color.withValues(alpha: 0.4), width: 1.5)
            : null,
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style:
                        const TextStyle(color: Colors.white70, fontSize: 14)),
                Text(description,
                    style: const TextStyle(
                        color: Colors.white30, fontSize: 11)),
              ],
            ),
          ),
          Text(
            '${value.toStringAsFixed(1)} L',
            style: TextStyle(
              color: color,
              fontSize: highlight ? 22 : 20,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}
