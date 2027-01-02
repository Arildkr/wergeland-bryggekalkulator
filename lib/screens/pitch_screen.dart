import 'package:flutter/material.dart';
import '../models/batch.dart';
import '../theme.dart';
import '../utils/calculations.dart';
import '../widgets/brew_link.dart';
import '../widgets/stepper_input.dart';

class PitchScreen extends StatefulWidget {
  /// Brygget tallene hører til. Null gir brygget som er i bruk.
  final String? brewId;

  const PitchScreen({super.key, this.brewId});

  /// Gjærceller i millioner per ml og °P.
  static const rates = {'ale': 0.75, 'lager': 1.5, 'kveik': 0.35};
  static const labels = {
    'ale': 'Ale',
    'lager': 'Lager',
    'kveik': 'Kveik',
  };

  @override
  State<PitchScreen> createState() => _PitchScreenState();
}

class _PitchScreenState extends State<PitchScreen>
    with BrewLinked {
  @override
  String? get requestedBrewId => widget.brewId;

  @override
  void readBrew(Batch b) {
    _og = b.og.clamp(1.020, 1.120);
    _volumeL = (b.volumeL ?? _volumeL).clamp(5, 200);
    if (PitchScreen.rates.containsKey(b.yeastType)) _yeastType = b.yeastType!;
  }

  @override
  Batch writeBrew(Batch b) => b.copyWith(
        // Et OG utenfor området her skal ikke rettes inn uten at noen ba om det
        og: _og == b.og.clamp(1.020, 1.120) ? null : _og,
        volumeL: _volumeL,
        yeastType: _yeastType,
      );

  double _og = 1.050;
  double _volumeL = 20.0;
  String _yeastType = 'ale';

  static const _sublabels = {
    'ale': '0.75 mill./ml/°P',
    'lager': '1.5 mill./ml/°P',
    'kveik': '0.35 mill./ml/°P',
  };

  double get _cells =>
      pitchCellsBillions(_og, _volumeL, pitchRate: PitchScreen.rates[_yeastType]!);

  @override
  Widget build(BuildContext context) {
    final cells = _cells;
    final dryPacks = (cells / 200).ceil(); // ~200B per 11g pakke
    final liquidPacks = (cells / 100).ceil(); // ~100B per fersk pakke

    return brewGuard(Scaffold(
      bottomNavigationBar: brewBar(),
      appBar: AppBar(
        title: const Text('Gjærmengde'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => resetValues(() {
              _og = 1.050;
              _volumeL = 20.0;
              _yeastType = 'ale';
            }),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _YeastTypeToggle(
              selected: _yeastType,
              labels: PitchScreen.labels,
              sublabels: _sublabels,
              onChanged: (v) => setState(() => _yeastType = v),
            ),
            const SizedBox(height: 16),
            StepperInput(
              label: 'OG (før gjæring)',
              value: _og,
              step: 0.001,
              min: 1.020,
              max: 1.120,
              unit: 'SG',
              decimals: 3,
              presets: const [1.040, 1.050, 1.060, 1.070, 1.080, 1.100],
              onChanged: (v) => setState(() => _og = v),
            ),
            const SizedBox(height: 16),
            StepperInput(
              label: 'VOLUM',
              value: _volumeL,
              step: 1.0,
              min: 5.0,
              max: 200.0,
              unit: 'liter',
              decimals: 0,
              presets: const [20, 25, 30, 40, 50, 65, 100],
              onChanged: (v) => setState(() => _volumeL = v),
            ),
            const SizedBox(height: 28),
            _PitchResult(
              cells: cells,
              dryPacks: dryPacks,
              liquidPacks: liquidPacks,
              yeastType: _yeastType,
              og: _og,
            ),
            const SizedBox(height: 16),
            _PitchInfo(yeastType: _yeastType),
          ],
        ),
      ),
    ));
  }
}

// ── Gjærtype-toggle ────────────────────────────────────────────────────────────

class _YeastTypeToggle extends StatelessWidget {
  final String selected;
  final Map<String, String> labels;
  final Map<String, String> sublabels;
  final ValueChanged<String> onChanged;

  const _YeastTypeToggle({
    required this.selected,
    required this.labels,
    required this.sublabels,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surfaceVariant,
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: labels.entries.map((e) {
          final sel = selected == e.key;
          return Expanded(
            child: GestureDetector(
              onTap: () => onChanged(e.key),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: sel ? AppTheme.amber : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                ),
                alignment: Alignment.center,
                child: Column(
                  children: [
                    Text(e.value,
                        style: TextStyle(
                            color: sel ? Colors.black87 : Colors.white60,
                            fontWeight: FontWeight.bold,
                            fontSize: 13)),
                    Text(sublabels[e.key]!,
                        style: TextStyle(
                            color: sel ? Colors.black54 : Colors.white30,
                            fontSize: 10)),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

// ── Resultat ───────────────────────────────────────────────────────────────────

class _PitchResult extends StatelessWidget {
  final double cells;
  final int dryPacks;
  final int liquidPacks;
  final String yeastType;
  final double og;

  const _PitchResult({
    required this.cells,
    required this.dryPacks,
    required this.liquidPacks,
    required this.yeastType,
    required this.og,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
            color: AppTheme.amber.withValues(alpha: 0.35), width: 1.5),
      ),
      child: Column(
        children: [
          const Text('NØDVENDIGE GJÆRCELLER',
              style: TextStyle(
                  color: Colors.white38, fontSize: 11, letterSpacing: 2)),
          const SizedBox(height: 8),
          Text('${cells.toStringAsFixed(0)} milliarder',
              style: const TextStyle(
                  color: AppTheme.amber,
                  fontSize: 36,
                  fontWeight: FontWeight.bold,
                  height: 1)),
          const SizedBox(height: 4),
          Text('(${(cells / 1000).toStringAsFixed(2)} × 10¹²)',
              style: const TextStyle(color: Colors.white24, fontSize: 12)),
          const SizedBox(height: 20),
          Row(
            children: [
              _PackCard(
                label: 'Tørrgjær',
                sublabel: '11g pose (~200B)',
                count: dryPacks,
                icon: Icons.inventory_2_outlined,
                color: const Color(0xFF80CBC4),
              ),
              const SizedBox(width: 12),
              _PackCard(
                label: 'Flytende gjær',
                sublabel: 'Fersk pakke (~100B)',
                count: liquidPacks,
                icon: Icons.water_drop_outlined,
                color: const Color(0xFF4FC3F7),
              ),
            ],
          ),
          if (yeastType == 'kveik') ...[
            const SizedBox(height: 14),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppTheme.surfaceVariant,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline, size: 14, color: Colors.orange),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Kveik klarer seg med lite gjær. Mange bruker bare ¼–1 teskje tørr kveik.',
                      style: TextStyle(color: Colors.white54, fontSize: 11),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (og > 1.075 && yeastType != 'kveik') ...[
            const SizedBox(height: 14),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppTheme.surfaceVariant,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Row(
                children: [
                  Icon(Icons.warning_amber_outlined,
                      size: 14, color: Colors.orange),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Høy OG — vurder gjærstarter for flytende gjær for best gjæring.',
                      style: TextStyle(color: Colors.white54, fontSize: 11),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PackCard extends StatelessWidget {
  final String label;
  final String sublabel;
  final int count;
  final IconData icon;
  final Color color;

  const _PackCard({
    required this.label,
    required this.sublabel,
    required this.count,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.surfaceVariant,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 8),
            Text(count.toString(),
                style: TextStyle(
                    color: color,
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                    height: 1)),
            Text(count == 1 ? 'pakke' : 'pakker',
                style:
                    const TextStyle(color: Colors.white38, fontSize: 12)),
            const SizedBox(height: 4),
            Text(label,
                style: const TextStyle(
                    color: Colors.white60,
                    fontSize: 12,
                    fontWeight: FontWeight.bold)),
            Text(sublabel,
                textAlign: TextAlign.center,
                style:
                    const TextStyle(color: Colors.white24, fontSize: 10)),
          ],
        ),
      ),
    );
  }
}

// ── Info-seksjon ───────────────────────────────────────────────────────────────

class _PitchInfo extends StatefulWidget {
  final String yeastType;
  const _PitchInfo({required this.yeastType});

  @override
  State<_PitchInfo> createState() => _PitchInfoState();
}

class _PitchInfoState extends State<_PitchInfo> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        GestureDetector(
          onTap: () => setState(() => _expanded = !_expanded),
          child: Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppTheme.surfaceVariant,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                const Icon(Icons.format_list_bulleted,
                    size: 13, color: Colors.white38),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('Vanlige gjærmengder',
                      style:
                          TextStyle(color: Colors.white38, fontSize: 12)),
                ),
                Icon(_expanded ? Icons.expand_less : Icons.expand_more,
                    size: 16, color: Colors.white24),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeInOut,
          child: _expanded
              ? Container(
                  margin: const EdgeInsets.only(top: 4),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceVariant,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Column(
                    children: [
                      _InfoRow('Ale (normal)', '0.75 mill./ml/°P'),
                      _InfoRow('Ale (høy OG)', '1.0 mill./ml/°P'),
                      _InfoRow('Lager', '1.5 mill./ml/°P'),
                      _InfoRow('Kveik', '0.25–0.75 mill./ml/°P'),
                      _InfoRow('Tørrgjær 11g pose', '~200 mrd. celler'),
                      _InfoRow('Flytende gjær (fersk)', '~100 mrd. celler'),
                    ],
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  const _InfoRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
              child: Text(label,
                  style: const TextStyle(
                      color: Colors.white60, fontSize: 12))),
          Text(value,
              style: const TextStyle(
                  color: AppTheme.amber,
                  fontSize: 12,
                  fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}
