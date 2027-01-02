import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/settings_provider.dart';
import '../theme.dart';
import '../utils/calculations.dart';
import '../widgets/gravity_drum_picker.dart';
import '../models/batch.dart';
import '../providers/batch_provider.dart';

class AbvScreen extends StatefulWidget {
  /// Brygget målingene hører til. Null gir brygget som er i bruk.
  final String? brewId;

  const AbvScreen({super.key, this.brewId});

  @override
  State<AbvScreen> createState() => _AbvScreenState();
}

class _AbvScreenState extends State<AbvScreen> {
  String? _brewId;
  double _og = 1.050;
  double _fg = 1.010;
  bool _useRefractometer = false;

  double? _abv;
  double? _aa;
  double? _ra;
  double? _cal;
  double? _correctedFgSG; // bare relevant ved refraktometer
  String? _errorMsg;
  int _resetCount = 0; // tvinger hjulene til å bygges på nytt ved nullstilling

  /// Avlest verdi i Brix. Refraktometeret kan avleses i SG eller Brix/°Plato.
  double _toBrix(double v) =>
      context.read<SettingsProvider>().isSG ? sgToPlato(v) : v;

  double get _ogSG {
    if (_useRefractometer) return brixToSG(_toBrix(_og));
    return context.read<SettingsProvider>().isSG ? _og : platoToSG(_og);
  }

  double get _fgSG {
    if (_useRefractometer) {
      return refractometerFGtoSG(_toBrix(_og), _toBrix(_fg));
    }
    return context.read<SettingsProvider>().isSG ? _fg : platoToSG(_fg);
  }

  @override
  void initState() {
    super.initState();
    final provider = context.read<BatchProvider>();
    final b =
        widget.brewId == null ? provider.active : provider.byId(widget.brewId);
    if (b != null) {
      _brewId = b.id;
      final isSG = context.read<SettingsProvider>().isSG;
      double show(double sg) => isSG ? sg : sgToPlato(sg);
      // Før gjæringen er i gang, er siste måling lik OG og gir ingen ABV
      final last = b.readings.isEmpty ? null : b.readings.last.sg;
      final fg = b.fg ?? (last != null && last < b.og - 0.0015 ? last : 1.010);
      _og = show(b.og.clamp(1.0, 1.299));
      _fg = show(fg.clamp(1.0, 1.299));
    }
    _calculate();
  }

  void _onUnitChanged(GravityUnit newUnit, GravityUnit oldUnit) {
    if (newUnit == oldUnit) return;
    setState(() {
      if (newUnit == GravityUnit.plato) {
        _og = double.parse(sgToPlato(_og).toStringAsFixed(1));
        _fg = double.parse(sgToPlato(_fg).toStringAsFixed(1));
      } else {
        _og = double.parse(platoToSG(_og).toStringAsFixed(3));
        _fg = double.parse(platoToSG(_fg).toStringAsFixed(3));
      }
    });
    _calculate();
  }

  void _calculate() {
    final ogSG = _ogSG;
    final fgSG = _fgSG;
    setState(() => _correctedFgSG = _useRefractometer ? fgSG : null);

    if (ogSG <= fgSG) {
      setState(() {
        _abv = null;
        _errorMsg = 'OG må være høyere enn FG';
      });
      return;
    }

    setState(() {
      _errorMsg = null;
      _abv = calculateABV(ogSG, fgSG);
      _aa = apparentAttenuation(ogSG, fgSG);
      _ra = realAttenuation(ogSG, fgSG);
      _cal = caloriesPer100ml(ogSG, fgSG);
    });
  }

  void _reset() {
    final isSG = context.read<SettingsProvider>().isSG;
    setState(() {
      _og = isSG ? 1.050 : 12.4;
      _fg = isSG ? 1.010 : 2.6;
      _useRefractometer = false;
      _resetCount++;
      _abv = null;
      _correctedFgSG = null;
      _errorMsg = null;
    });
    _calculate();
  }

  void _saveBatch() async {
    if (_abv == null) return;
    final batchProvider = context.read<BatchProvider>();
    final ogSG = _ogSG;
    final fgSG = _fgSG;

    final linked = batchProvider.byId(_brewId);
    if (linked != null) {
      final into = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppTheme.surface,
          title:
              const Text('Lagre målingene', style: TextStyle(color: Colors.white)),
          content: Text(
              'Lagre OG ${ogSG.toStringAsFixed(3)} og FG ${fgSG.toStringAsFixed(3)} '
              'i «${linked.name}»? Da regnes brygget som ferdig gjæret.',
              style: const TextStyle(color: Colors.white70)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Nytt brygg',
                  style: TextStyle(color: Colors.white54)),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Lagre'),
            ),
          ],
        ),
      );
      if (into == null || !mounted) return;
      if (into) {
        final messenger = ScaffoldMessenger.of(context);
        await batchProvider.change(
            linked.id, (b) => b.withGravity(og: ogSG, fg: fgSG));
        messenger.showSnackBar(SnackBar(
          content: Text('Lagret i ${linked.name}'),
          backgroundColor: AppTheme.surface,
          behavior: SnackBarBehavior.floating,
        ));
        return;
      }
    }

    final nextNumber = batchProvider.nextBatchNumber;
    final nameCtrl = TextEditingController(text: 'Brygg #$nextNumber');
    final notesCtrl = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Text('Lagre brygg',
            style: TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'Navn',
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: notesCtrl,
              style: const TextStyle(color: Colors.white),
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Notater (valgfritt)',
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Avbryt',
                style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Lagre'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await context.read<BatchProvider>().addBatch(Batch(
            id: DateTime.now().millisecondsSinceEpoch.toString(),
            number: nextNumber,
            name: nameCtrl.text.trim().isEmpty
                ? 'Brygg #$nextNumber'
                : nameCtrl.text.trim(),
            date: DateTime.now(),
            og: ogSG,
            fg: fgSG,
            abv: _abv!,
            notes: notesCtrl.text.trim(),
          ));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('${nameCtrl.text.trim()} lagret'),
          backgroundColor: AppTheme.surface,
          behavior: SnackBarBehavior.floating,
        ));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final isSG = settings.isSG;
    final drumIsSG = isSG;

    return Scaffold(
      appBar: AppBar(
        title: const Text('ABV-kalkulator'),
        actions: [
          if (_abv != null)
            IconButton(
              icon: const Icon(Icons.save_outlined),
              onPressed: _saveBatch,
              tooltip: 'Lagre brygg',
            ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _reset,
            tooltip: 'Nullstill',
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Enhet + instrument på samme rad
            Row(
              children: [
                Expanded(child: _UnitToggle(onUnitChanged: _onUnitChanged)),
                const SizedBox(width: 10),
                _InstrumentToggle(
                  useRefractometer: _useRefractometer,
                  onChanged: (v) {
                    setState(() {
                      _useRefractometer = v;
                      _correctedFgSG = null;
                    });
                    _calculate();
                  },
                ),
              ],
            ),
            if (_useRefractometer)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline,
                        size: 13, color: Colors.white30),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        isSG
                            ? 'Avles refraktometeret i SG — FG korrigeres automatisk'
                            : 'Avles refraktometeret i Brix/°Plato — FG korrigeres automatisk',
                        style: const TextStyle(
                            color: Colors.white30, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 24),
            GravityDrumPicker(
              key: ValueKey('og_${drumIsSG}_${_useRefractometer}_$_resetCount'),
              label: 'OG (før gjæring)',
              initialValue: _og,
              isSG: drumIsSG,
              unitLabel: null,
              onChanged: (v) {
                _og = v;
                _calculate();
              },
            ),
            const SizedBox(height: 20),
            GravityDrumPicker(
              key: ValueKey('fg_${drumIsSG}_${_useRefractometer}_$_resetCount'),
              label: _useRefractometer
                  ? 'FG (etter gjæring) — avlest ${isSG ? 'SG' : 'Brix'}'
                  : 'FG (etter gjæring)',
              initialValue: _fg,
              isSG: drumIsSG,
              unitLabel: null,
              onChanged: (v) {
                _fg = v;
                _calculate();
              },
            ),
            if (_correctedFgSG != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceVariant,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.auto_fix_high,
                        size: 14, color: AppTheme.amber),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Korrigert FG: ${_correctedFgSG!.toStringAsFixed(3)} SG'
                        '  (${sgToPlato(_correctedFgSG!).toStringAsFixed(1)} °P)',
                        style: const TextStyle(
                            color: AppTheme.amber, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (_errorMsg != null) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(Icons.warning_amber,
                      color: Colors.orange, size: 16),
                  const SizedBox(width: 8),
                  Text(_errorMsg!,
                      style: const TextStyle(
                          color: Colors.orange, fontSize: 13)),
                ],
              ),
            ],
            const SizedBox(height: 28),
            if (_abv != null)
              _ResultsSection(
                abv: _abv!,
                apparentAttenuation: _aa!,
                realAttenuation: _ra!,
                cal100ml: _cal!,
                ogSG: _ogSG,
                fgSG: _fgSG,
              )
            else
              _EmptyState(),
          ],
        ),
      ),
    );
  }
}

// ── Enhet-toggle ──────────────────────────────────────────────────────────────

class _UnitToggle extends StatelessWidget {
  final void Function(GravityUnit, GravityUnit) onUnitChanged;

  const _UnitToggle({required this.onUnitChanged});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surfaceVariant,
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          Expanded(
            child: _Btn(
              label: 'SG',
              selected: settings.isSG,
              onTap: () {
                final old = settings.unit;
                settings.setUnit(GravityUnit.sg);
                onUnitChanged(GravityUnit.sg, old);
              },
            ),
          ),
          Expanded(
            child: _Btn(
              label: '°Plato',
              selected: !settings.isSG,
              onTap: () {
                final old = settings.unit;
                settings.setUnit(GravityUnit.plato);
                onUnitChanged(GravityUnit.plato, old);
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _Btn extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _Btn(
      {required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppTheme.amber : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.black87 : Colors.white60,
            fontWeight: selected ? FontWeight.bold : FontWeight.normal,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}

// ── Instrument-toggle ─────────────────────────────────────────────────────────

class _InstrumentToggle extends StatelessWidget {
  final bool useRefractometer;
  final ValueChanged<bool> onChanged;

  const _InstrumentToggle(
      {required this.useRefractometer, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onChanged(!useRefractometer),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: useRefractometer
              ? const Color(0xFF4FC3F7).withValues(alpha: 0.18)
              : AppTheme.surfaceVariant,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: useRefractometer
                ? const Color(0xFF4FC3F7).withValues(alpha: 0.5)
                : Colors.white10,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.remove_red_eye_outlined,
              size: 15,
              color: useRefractometer
                  ? const Color(0xFF4FC3F7)
                  : Colors.white38,
            ),
            const SizedBox(width: 6),
            Text(
              'Refrakto-\nmeter',
              style: TextStyle(
                color: useRefractometer
                    ? const Color(0xFF4FC3F7)
                    : Colors.white38,
                fontSize: 11,
                fontWeight: useRefractometer
                    ? FontWeight.bold
                    : FontWeight.normal,
                height: 1.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Resultater ────────────────────────────────────────────────────────────────

class _ResultsSection extends StatelessWidget {
  final double abv;
  final double apparentAttenuation;
  final double realAttenuation;
  final double cal100ml;
  final double ogSG;
  final double fgSG;

  const _ResultsSection({
    required this.abv,
    required this.apparentAttenuation,
    required this.realAttenuation,
    required this.cal100ml,
    required this.ogSG,
    required this.fgSG,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Stor ABV
        Container(
          padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 24),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: AppTheme.amber.withValues(alpha: 0.35),
              width: 1.5,
            ),
          ),
          child: Column(
            children: [
              const Text('ALKOHOLPROSENT',
                  style: TextStyle(
                      color: Colors.white38,
                      fontSize: 11,
                      letterSpacing: 2,
                      fontWeight: FontWeight.w600)),
              const SizedBox(height: 10),
              Text('${abv.toStringAsFixed(2)} %',
                  style: const TextStyle(
                      color: AppTheme.amber,
                      fontSize: 64,
                      fontWeight: FontWeight.bold,
                      height: 1)),
              const SizedBox(height: 6),
              Text(_desc(abv),
                  style: const TextStyle(
                      color: Colors.white38, fontSize: 13)),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Gjæringsgrader
        Row(
          children: [
            Expanded(
              child: _StatCard(
                label: 'Tilsynelatende gjæringsgrad',
                value: '${apparentAttenuation.toStringAsFixed(1)} %',
                icon: Icons.trending_down,
                iconColor: const Color(0xFF4FC3F7),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatCard(
                label: 'Reell gjæringsgrad',
                value: '${realAttenuation.toStringAsFixed(1)} %',
                icon: Icons.analytics_outlined,
                iconColor: const Color(0xFF81C784),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Kalorier
        _CaloriesCard(cal100ml: cal100ml),
        const SizedBox(height: 10),

        // Ekstrakt i Plato
        _StatCard(
          label: 'Ekstrakt  OG / FG',
          value:
              '${sgToPlato(ogSG).toStringAsFixed(1)} °P  /  ${sgToPlato(fgSG).toStringAsFixed(1)} °P',
          icon: Icons.straighten_outlined,
          iconColor: AppTheme.amber,
          fullWidth: true,
        ),
      ],
    );
  }

  String _desc(double abv) {
    if (abv < 3.5) return 'Lavalkohol';
    if (abv < 5.0) return 'Lett øl';
    if (abv < 7.0) return 'Standard styrke';
    if (abv < 10.0) return 'Sterk øl';
    return 'Svært sterk';
  }
}

class _CaloriesCard extends StatelessWidget {
  final double cal100ml;

  const _CaloriesCard({required this.cal100ml});

  @override
  Widget build(BuildContext context) {
    final servings = [
      ('100 ml', cal100ml),
      ('0,33 L', cal100ml * 3.3),
      ('0,5 L', cal100ml * 5.0),
      ('0,44 L', cal100ml * 4.4),
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: const Color(0xFFFF8A65).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.local_fire_department_outlined,
                    color: Color(0xFFFF8A65), size: 16),
              ),
              const SizedBox(width: 10),
              const Text('KALORIER PER PORSJON',
                  style: TextStyle(
                      color: Colors.white38,
                      fontSize: 11,
                      letterSpacing: 0.8)),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: _CalChip(label: servings[0].$1, value: servings[0].$2)),
              const SizedBox(width: 10),
              Expanded(child: _CalChip(label: servings[1].$1, value: servings[1].$2)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _CalChip(label: servings[2].$1, value: servings[2].$2)),
              const SizedBox(width: 10),
              Expanded(child: _CalChip(label: servings[3].$1, value: servings[3].$2)),
            ],
          ),
        ],
      ),
    );
  }
}

class _CalChip extends StatelessWidget {
  final String label;
  final double value;

  const _CalChip({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.surfaceVariant,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: const TextStyle(color: Colors.white38, fontSize: 12)),
          Text('${value.toStringAsFixed(0)} kcal',
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color iconColor;
  final bool fullWidth;

  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.iconColor,
    this.fullWidth = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, color: iconColor, size: 17),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(
                        color: Colors.white38, fontSize: 11)),
                const SizedBox(height: 2),
                Text(value,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Column(
        children: [
          Icon(Icons.sports_bar_outlined, size: 52, color: Colors.white12),
          SizedBox(height: 16),
          Text(
            'Skroll til OG og FG\nfor å beregne alkoholprosent',
            textAlign: TextAlign.center,
            style: TextStyle(
                color: Colors.white30, fontSize: 14, height: 1.5),
          ),
        ],
      ),
    );
  }
}
