import 'package:flutter/material.dart';
import '../models/batch.dart';
import '../theme.dart';
import '../utils/calculations.dart';
import '../widgets/brew_link.dart';
import '../widgets/stepper_input.dart';

class CarbonationScreen extends StatefulWidget {
  /// Brygget tallene hører til. Null gir brygget som er i bruk.
  final String? brewId;

  const CarbonationScreen({super.key, this.brewId});

  @override
  State<CarbonationScreen> createState() => _CarbonationScreenState();
}

class _CarbonationScreenState extends State<CarbonationScreen>
    with SingleTickerProviderStateMixin, BrewLinked {
  @override
  String? get requestedBrewId => widget.brewId;

  /// Felles for de to fanene.
  final _v = _CarbValues();

  @override
  void readBrew(Batch b) {
    _v
      ..volumes = (b.co2Volumes ?? _v.volumes).clamp(1, 4.5)
      ..tempC = (b.kegTempC ?? _v.tempC).clamp(0, 20)
      ..days = (b.kegDays ?? _v.days).clamp(1, 14)
      ..fermentTempC = (b.fermentTempC ?? _v.fermentTempC).clamp(5, 30)
      ..batchL = (b.volumeL ?? _v.batchL).clamp(1, 200);
  }

  @override
  Batch writeBrew(Batch b) => b.copyWith(
        co2Volumes: _v.volumes,
        kegTempC: _v.tempC,
        kegDays: _v.days,
        fermentTempC: _v.fermentTempC,
        volumeL: _v.batchL,
      );

  late TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return brewGuard(Scaffold(
      bottomNavigationBar: brewBar(),
      appBar: AppBar(
        title: const Text('Karbonering'),
        bottom: TabBar(
          controller: _tabs,
          indicatorColor: AppTheme.amber,
          labelColor: AppTheme.amber,
          unselectedLabelColor: Colors.white38,
          labelStyle:
              const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
          tabs: const [
            Tab(text: 'Trykk\n(CO₂-gass)'),
            Tab(text: 'Sukker\n(på flaske)'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _ForcedCarbTab(_v, () => setState(() {})),
          _PrimingTab(_v, () => setState(() {})),
        ],
      ),
    ));
  }
}

class _CarbValues {
  double volumes = 2.4;
  double tempC = 4.0;
  int days = 14;
  double fermentTempC = 20.0;
  double batchL = 20.0;
}

// ── Tab 1: Trykk-karbonering ──────────────────────────────────────────────────

class _ForcedCarbTab extends StatelessWidget {
  final _CarbValues v;
  final VoidCallback onChanged;

  const _ForcedCarbTab(this.v, this.onChanged);

  double get _tempC => v.tempC;
  double get _volumes => v.volumes;
  int get _days => v.days;

  double get _psi => timedCarbPSI(_tempC, _volumes, _days);
  double get _bar => timedCarbBar(_tempC, _volumes, _days);
  bool get _isBurst => _days <= 3;
  bool get _needsAgitation => _days < 14;

  @override
  Widget build(BuildContext context) {
    final eqPSI = forcedCarbPSI(_tempC, _volumes).clamp(0.0, 99.0);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _InfoBox(
            _isBurst
                ? 'Hurtigkarbonering: høyt trykk i kort tid. Rist/rull fatet flere ganger daglig.'
                : _needsAgitation
                    ? 'Høyere trykk kompenserer for kortere tid. Rull fatet litt daglig.'
                    : 'Den rolige måten: sett ønsket trykk og la fatet stå i 10–14 dager.',
          ),
          const SizedBox(height: 20),
          StepperInput(
            label: 'ØNSKET CO₂ (volumer)',
            value: _volumes,
            step: 0.1,
            min: 1.0,
            max: 4.5,
            unit: 'vol',
            decimals: 1,
            presets: const [1.8, 2.0, 2.2, 2.5, 2.7, 3.0, 3.5],
            onChanged: (n) {
              v.volumes = n;
              onChanged();
            },
          ),
          const SizedBox(height: 8),
          _StyleGuide(volumes: _volumes),
          const SizedBox(height: 16),
          StepperInput(
            label: 'KJØLESKAPSTEMPERATUR',
            value: _tempC,
            step: 0.5,
            min: 0.0,
            max: 20.0,
            unit: '°C',
            decimals: 1,
            presets: const [0, 2, 4, 6, 8, 10, 12],
            onChanged: (n) {
              v.tempC = n;
              onChanged();
            },
          ),
          const SizedBox(height: 16),
          StepperInput(
            label: 'KARBONERINGSTID',
            value: _days.toDouble(),
            step: 1,
            min: 1,
            max: 14,
            unit: _days == 1 ? 'dag' : 'dager',
            decimals: 0,
            presets: const [1, 2, 3, 5, 7, 10, 14],
            onChanged: (n) {
              v.days = n.round();
              onChanged();
            },
          ),
          const SizedBox(height: 28),
          // Resultat
          Container(
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 24),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                  color: AppTheme.amber.withValues(alpha: 0.35), width: 1.5),
            ),
            child: Column(
              children: [
                const Text('NØDVENDIG TRYKK',
                    style: TextStyle(
                        color: Colors.white38,
                        fontSize: 11,
                        letterSpacing: 2)),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _PressureDisplay(
                        value: _psi.toStringAsFixed(1),
                        unit: 'PSI',
                        color: AppTheme.amber),
                    Container(width: 1, height: 60, color: Colors.white12),
                    _PressureDisplay(
                        value: _bar.toStringAsFixed(2),
                        unit: 'BAR',
                        color: AppTheme.amber),
                  ],
                ),
                if (_days < 14) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceVariant,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Likevektstrykk: ${eqPSI.toStringAsFixed(1)} PSI  /  '
                      '${(eqPSI * 0.0689476).toStringAsFixed(2)} BAR (14 dager)',
                      style: const TextStyle(
                          color: Colors.white38, fontSize: 11),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Text(
                  _isBurst
                      ? 'Rist fatet grundig 2–3 ganger per dag'
                      : _needsAgitation
                          ? 'Rull fatet forsiktig 1 gang per dag'
                          : 'Hold stabilt — ikke rør fatet',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _isBurst ? Colors.orange : Colors.white30,
                    fontSize: 12,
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

// ── Tab 2: Sukkerpriming ──────────────────────────────────────────────────────

class _PrimingTab extends StatelessWidget {
  final _CarbValues v;
  final VoidCallback onChanged;

  const _PrimingTab(this.v, this.onChanged);

  double get _batchL => v.batchL;
  double get _volumes => v.volumes;
  double get _fermentTempC => v.fermentTempC;

  double get _sucrose => primingSucroseGrams(
      targetVolumes: _volumes,
      fermentTempC: _fermentTempC,
      batchLiters: _batchL);

  double get _dextrose => primingDextroseGrams(
      targetVolumes: _volumes,
      fermentTempC: _fermentTempC,
      batchLiters: _batchL);

  double get _residual => residualCO2(_fermentTempC);

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _InfoBox(
            'Sukkermengden tar hensyn til CO₂ som er igjen etter gjæringen. '
            'Bruk gjæringstemperaturen — ikke kjøleskapstemperaturen.',
          ),
          const SizedBox(height: 20),
          StepperInput(
            label: 'ØNSKET CO₂ (volumer)',
            value: _volumes,
            step: 0.1,
            min: 1.0,
            max: 4.5,
            unit: 'vol',
            decimals: 1,
            presets: const [1.8, 2.0, 2.2, 2.5, 2.7, 3.0, 3.5],
            onChanged: (n) {
              v.volumes = n;
              onChanged();
            },
          ),
          const SizedBox(height: 8),
          _StyleGuide(volumes: _volumes),
          const SizedBox(height: 16),
          StepperInput(
            label: 'GJÆRINGSTEMPERATUR',
            value: _fermentTempC,
            step: 1.0,
            min: 5.0,
            max: 30.0,
            unit: '°C',
            decimals: 0,
            presets: const [10, 12, 15, 18, 20, 22],
            onChanged: (n) {
              v.fermentTempC = n;
              onChanged();
            },
          ),
          const SizedBox(height: 16),
          StepperInput(
            label: 'VOLUM',
            value: _batchL,
            step: 1.0,
            min: 1.0,
            max: 200.0,
            unit: 'liter',
            decimals: 0,
            presets: const [20, 25, 30, 40, 50, 65, 100],
            onChanged: (n) {
              v.batchL = n;
              onChanged();
            },
          ),
          const SizedBox(height: 24),
          // Resterende CO2
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppTheme.surfaceVariant,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                const Icon(Icons.info_outline,
                    size: 14, color: Colors.white30),
                const SizedBox(width: 8),
                Text(
                  'Resterende CO₂ ved ${_fermentTempC.toStringAsFixed(0)} °C: '
                  '${_residual.toStringAsFixed(2)} vol — '
                  'må tilføre ${(_volumes - _residual).clamp(0, 10).toStringAsFixed(2)} vol',
                  style:
                      const TextStyle(color: Colors.white38, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // Batch-resultater
          _SugarResult(
            label: 'Sukrose (vanlig sukker)',
            batchG: _sucrose,
            icon: Icons.grain,
            color: AppTheme.amber,
            batchL: _batchL,
          ),
          const SizedBox(height: 10),
          _SugarResult(
            label: 'Dextrose (druesukker)',
            batchG: _dextrose,
            icon: Icons.science_outlined,
            color: const Color(0xFFFFB74D),
            batchL: _batchL,
          ),
        ],
      ),
    );
  }
}

// ── Delte widgets ─────────────────────────────────────────────────────────────

class _PressureDisplay extends StatelessWidget {
  final String value;
  final String unit;
  final Color color;

  const _PressureDisplay(
      {required this.value, required this.unit, required this.color});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value,
            style: TextStyle(
                color: color,
                fontSize: 52,
                fontWeight: FontWeight.bold,
                height: 1)),
        const SizedBox(height: 4),
        Text(unit,
            style: const TextStyle(
                color: Colors.white38,
                fontSize: 13,
                letterSpacing: 2)),
      ],
    );
  }
}

class _SugarResult extends StatelessWidget {
  final String label;
  final double batchG;
  final IconData icon;
  final Color color;
  final double batchL;

  const _SugarResult({
    required this.label,
    required this.batchG,
    required this.icon,
    required this.color,
    required this.batchL,
  });

  @override
  Widget build(BuildContext context) {
    final gPerL = batchL > 0 ? batchG / batchL : 0.0;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.25), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, color: color, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(label,
                    style: const TextStyle(
                        color: Colors.white70, fontSize: 13)),
              ),
              Text('${batchG.toStringAsFixed(0)} g',
                  style: TextStyle(
                      color: color,
                      fontSize: 22,
                      fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(color: Colors.white10, height: 1),
          const SizedBox(height: 12),
          // Per flaske
          Row(
            children: [
              const Text('Per flaske:',
                  style: TextStyle(
                      color: Colors.white38, fontSize: 11, letterSpacing: 0.5)),
              const Spacer(),
              _BottleChip(
                  label: '0,33 L',
                  value: gPerL * 0.33,
                  color: color),
              const SizedBox(width: 8),
              _BottleChip(
                  label: '0,5 L',
                  value: gPerL * 0.5,
                  color: color),
              const SizedBox(width: 8),
              _BottleChip(
                  label: '0,75 L',
                  value: gPerL * 0.75,
                  color: color),
            ],
          ),
        ],
      ),
    );
  }
}

class _BottleChip extends StatelessWidget {
  final String label;
  final double value;
  final Color color;

  const _BottleChip(
      {required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: AppTheme.surfaceVariant,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Text('${value.toStringAsFixed(1)} g',
              style: TextStyle(
                  color: color,
                  fontSize: 13,
                  fontWeight: FontWeight.bold)),
          Text(label,
              style:
                  const TextStyle(color: Colors.white30, fontSize: 10)),
        ],
      ),
    );
  }
}

class _StyleGuide extends StatelessWidget {
  final double volumes;

  const _StyleGuide({required this.volumes});

  @override
  Widget build(BuildContext context) {
    final style = _styleForVolumes(volumes);
    if (style == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          const Icon(Icons.sports_bar_outlined,
              size: 13, color: Colors.white24),
          const SizedBox(width: 6),
          Text(style,
              style:
                  const TextStyle(color: Colors.white30, fontSize: 11)),
        ],
      ),
    );
  }

  String? _styleForVolumes(double v) {
    if (v < 1.5) return 'Lavkarbonert (cask ale, porter)';
    if (v < 2.0) return 'British ale, stout';
    if (v < 2.3) return 'Amerikansk ale, IPA';
    if (v < 2.7) return 'Lager, pilsner';
    if (v < 3.2) return 'Hveteøl, belgisk ale';
    return 'Høykarbonert (witbier, gueuze)';
  }
}

class _InfoBox extends StatelessWidget {
  final String text;

  const _InfoBox(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.amber.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.amber.withValues(alpha: 0.2)),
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
