import 'package:flutter/material.dart';
import '../models/batch.dart';
import '../theme.dart';
import '../utils/calculations.dart';
import '../widgets/number_dialog.dart';
import '../widgets/brew_link.dart';
import '../widgets/stepper_input.dart';

class IbuScreen extends StatefulWidget {
  /// Brygget tallene hører til. Null gir brygget som er i bruk.
  final String? brewId;

  const IbuScreen({super.key, this.brewId});

  @override
  State<IbuScreen> createState() => _IbuScreenState();
}

class _IbuScreenState extends State<IbuScreen>
    with BrewLinked {
  @override
  String? get requestedBrewId => widget.brewId;

  @override
  void readBrew(Batch b) {
    _volumeL = (b.volumeL ?? _volumeL).clamp(5, 200);
    _ogSG = b.og.clamp(1.020, 1.120);
    _evapL = (b.evapL ?? _evapL).clamp(0, 15);
    if (b.hops.isNotEmpty) {
      _hops
        ..clear()
        ..addAll(b.hops.map(_HopAddition.from));
    }
    _useWhirlpool = b.useWhirlpool;
    _wpTempC = (b.whirlpoolTempC ?? _wpTempC).clamp(71, 99);
    _wpStandMinutes = (b.whirlpoolMinutes ?? _wpStandMinutes).clamp(5, 60);
    _wpHops
      ..clear()
      ..addAll(b.whirlpoolHops.map(_HopAddition.from));
  }

  @override
  Batch writeBrew(Batch b) => b.copyWith(
        volumeL: _volumeL,
        og: _ogSG == b.og.clamp(1.020, 1.120) ? null : _ogSG,
        evapL: _evapL,
        hops: [for (final h in _hops) h.toHop()],
        useWhirlpool: _useWhirlpool,
        whirlpoolTempC: _wpTempC,
        whirlpoolMinutes: _wpStandMinutes,
        whirlpoolHops: [for (final h in _wpHops) h.toHop()],
      );

  double _volumeL = 20.0;
  double _ogSG = 1.050;
  double _evapL = 3.0;
  final List<_HopAddition> _hops = [
    _HopAddition(name: 'Humle 1', grams: 30, aa: 10.0, minutes: 60),
  ];

  // Whirlpool
  bool _useWhirlpool = false;
  double _wpTempC = 85.0;
  double _wpStandMinutes = 20.0;
  final List<_HopAddition> _wpHops = [];

  double get _boilSG => averageBoilSG(
      ogSG: _ogSG, postBoilLiters: _volumeL, evaporationLiters: _evapL);

  double get _boilIbu => _hops.fold(0.0, (sum, h) => sum + ibuContribution(
        grams: h.grams,
        aa: h.aa,
        timeMins: h.minutes.toDouble(),
        wortSG: _boilSG,
        volumeLiters: _volumeL,
      ));

  double get _wpIbu => _useWhirlpool
      ? _wpHops.fold(0.0, (sum, h) => sum + whirlpoolIbu(
            grams: h.grams,
            aa: h.aa,
            wortSG: _ogSG,
            volumeLiters: _volumeL,
            tempC: _wpTempC,
            standMinutes: _wpStandMinutes,
          ))
      : 0.0;

  double get _totalIbu => _boilIbu + _wpIbu;

  double get _buGu => _ogSG > 1.0
      ? _totalIbu / ((_ogSG - 1) * 1000)
      : 0.0;

  @override
  Widget build(BuildContext context) {
    return brewGuard(Scaffold(
      bottomNavigationBar: brewBar(),
      appBar: AppBar(
        title: const Text('IBU-kalkulator'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => resetValues(() {
              _volumeL = 20.0;
              _ogSG = 1.050;
              _evapL = 3.0;
              _hops
                ..clear()
                ..add(_HopAddition(
                    name: 'Humle 1', grams: 30, aa: 10.0, minutes: 60));
              _useWhirlpool = false;
              _wpTempC = 85.0;
              _wpStandMinutes = 20.0;
              _wpHops.clear();
            }),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Vørterinnstillinger
            StepperInput(
              label: 'VOLUM ETTER KOK',
              value: _volumeL,
              step: 1.0,
              min: 5.0,
              max: 200.0,
              unit: 'liter',
              decimals: 0,
              presets: const [20, 25, 30, 40, 50, 65, 100],
              onChanged: (v) => setState(() => _volumeL = v),
            ),
            const SizedBox(height: 16),
            StepperInput(
              label: 'OG (etter kok)',
              value: _ogSG,
              step: 0.001,
              min: 1.020,
              max: 1.120,
              unit: 'SG',
              decimals: 3,
              presets: const [1.040, 1.050, 1.060, 1.070, 1.080],
              onChanged: (v) => setState(() => _ogSG = v),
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
            const SizedBox(height: 24),

            // Tilsetninger
            Row(
              children: [
                const Text('HUMLETILSETNINGER',
                    style: TextStyle(
                        color: Colors.white38,
                        fontSize: 11,
                        letterSpacing: 1.5)),
                const Spacer(),
                GestureDetector(
                  onTap: () => setState(() => _hops.add(_HopAddition(
                        name: 'Humle ${_hops.length + 1}',
                        grams: 20,
                        aa: 10.0,
                        minutes: 15,
                      ))),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppTheme.amber.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.add, size: 14, color: AppTheme.amber),
                        SizedBox(width: 4),
                        Text('Legg til',
                            style: TextStyle(
                                color: AppTheme.amber, fontSize: 12)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ..._hops.asMap().entries.map((e) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _HopRow(
                    hop: e.value,
                    index: e.key,
                    ibu: ibuContribution(
                      grams: e.value.grams,
                      aa: e.value.aa,
                      timeMins: e.value.minutes.toDouble(),
                      wortSG: _boilSG,
                      volumeLiters: _volumeL,
                    ),
                    canDelete: _hops.length > 1,
                    onDelete: () => setState(() => _hops.removeAt(e.key)),
                    onChanged: () => setState(() {}),
                  ),
                )),
            const SizedBox(height: 20),

            // ── Whirlpool / Hop Stand ─────────────────────────────────────
            Container(
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                    color: _useWhirlpool
                        ? const Color(0xFF80CBC4).withValues(alpha: 0.4)
                        : Colors.white10),
              ),
              child: Column(
                children: [
                  InkWell(
                    borderRadius: _useWhirlpool
                        ? const BorderRadius.vertical(top: Radius.circular(14))
                        : BorderRadius.circular(14),
                    onTap: () => setState(() {
                      _useWhirlpool = !_useWhirlpool;
                      if (_useWhirlpool && _wpHops.isEmpty) {
                        _wpHops.add(_HopAddition(
                            name: 'Whirlpoolhumle 1', grams: 50, aa: 10.0, minutes: 0));
                      }
                    }),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                      child: Row(
                        children: [
                          const Icon(Icons.water,
                              color: Color(0xFF80CBC4), size: 16),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text('Humle i whirlpool',
                                style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold)),
                          ),
                          Switch(
                            value: _useWhirlpool,
                            onChanged: (v) => setState(() {
                              _useWhirlpool = v;
                              if (v && _wpHops.isEmpty) {
                                _wpHops.add(_HopAddition(
                                    name: 'Whirlpoolhumle 1',
                                    grams: 50,
                                    aa: 10.0,
                                    minutes: 0));
                              }
                            }),
                            activeThumbColor: const Color(0xFF80CBC4),
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_useWhirlpool) ...[
                    Divider(
                        height: 1,
                        color: const Color(0xFF80CBC4).withValues(alpha: 0.2)),
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: _WpParam(
                                  label: 'TEMP °C',
                                  value: _wpTempC,
                                  step: 5,
                                  min: 71,
                                  max: 99,
                                  decimals: 0,
                                  onChanged: (v) =>
                                      setState(() => _wpTempC = v),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _WpParam(
                                  label: 'TREKKTID (MIN)',
                                  value: _wpStandMinutes,
                                  step: 5,
                                  min: 5,
                                  max: 60,
                                  decimals: 0,
                                  onChanged: (v) =>
                                      setState(() => _wpStandMinutes = v),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${_wpStandMinutes.toStringAsFixed(0)} min ved ${_wpTempC.toStringAsFixed(0)} °C gir like mye bitterhet som '
                            '${(_wpStandMinutes * whirlpoolTempFactor(_wpTempC)).toStringAsFixed(0)} min koking',
                            style: const TextStyle(
                                color: Colors.white38, fontSize: 11),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              const Text('HUMLE I WHIRLPOOL',
                                  style: TextStyle(
                                      color: Colors.white38,
                                      fontSize: 11,
                                      letterSpacing: 1.2)),
                              const Spacer(),
                              GestureDetector(
                                onTap: () => setState(() =>
                                    _wpHops.add(_HopAddition(
                                        name:
                                            'Whirlpoolhumle ${_wpHops.length + 1}',
                                        grams: 30,
                                        aa: 10.0,
                                        minutes: 0))),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF80CBC4)
                                        .withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Row(
                                    children: [
                                      Icon(Icons.add,
                                          size: 14,
                                          color: Color(0xFF80CBC4)),
                                      SizedBox(width: 4),
                                      Text('Legg til',
                                          style: TextStyle(
                                              color: Color(0xFF80CBC4),
                                              fontSize: 12)),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          ..._wpHops.asMap().entries.map((e) => Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: _WpHopRow(
                                  hop: e.value,
                                  ibu: whirlpoolIbu(
                                    grams: e.value.grams,
                                    aa: e.value.aa,
                                    wortSG: _ogSG,
                                    volumeLiters: _volumeL,
                                    tempC: _wpTempC,
                                    standMinutes: _wpStandMinutes,
                                  ),
                                  canDelete: _wpHops.length > 1,
                                  onDelete: () => setState(
                                      () => _wpHops.removeAt(e.key)),
                                  onChanged: () => setState(() {}),
                                ),
                              )),
                          if (_wpIbu > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: const Color(0xFF80CBC4)
                                    .withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text('Whirlpool IBU:',
                                      style: TextStyle(
                                          color: Colors.white54,
                                          fontSize: 13)),
                                  Text(
                                    '+${_wpIbu.toStringAsFixed(1)} IBU',
                                    style: const TextStyle(
                                        color: Color(0xFF80CBC4),
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Resultat
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                    color: const Color(0xFF80CBC4).withValues(alpha: 0.4),
                    width: 1.5),
              ),
              child: Column(
                children: [
                  const Text('TOTAL IBU',
                      style: TextStyle(
                          color: Colors.white38,
                          fontSize: 11,
                          letterSpacing: 2)),
                  const SizedBox(height: 8),
                  Text(_totalIbu.toStringAsFixed(1),
                      style: const TextStyle(
                          color: Color(0xFF80CBC4),
                          fontSize: 64,
                          fontWeight: FontWeight.bold,
                          height: 1)),
                  const SizedBox(height: 8),
                  Text(
                    _ibuDesc(_totalIbu),
                    style: const TextStyle(
                        color: Colors.white38, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceVariant,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'BU:GU = ${_buGu.toStringAsFixed(2)}'
                      '  ·  ${_buGuDesc(_buGu)}',
                      style: const TextStyle(
                          color: Colors.white38, fontSize: 12),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _IbuBar(ibu: _totalIbu),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _StyleReferenceTable(),
          ],
        ),
      ),
    ));
  }

  String _ibuDesc(double ibu) {
    if (ibu < 10) return 'Nesten ingen bitterhet';
    if (ibu < 20) return 'Mild, lett bitter';
    if (ibu < 35) return 'Moderat bitter';
    if (ibu < 50) return 'Markert bitter';
    if (ibu < 70) return 'Svært bitter';
    return 'Ekstremt bitter';
  }

  String _buGuDesc(double buGu) {
    if (buGu < 0.4) return 'Søtlig, maltfokusert';
    if (buGu < 0.6) return 'Balansert';
    if (buGu < 0.8) return 'Tørr, bitter';
    return 'Svært tørr og bitter';
  }
}

// ── Whirlpool-param mini-kontroll ─────────────────────────────────────────────

class _WpParam extends StatelessWidget {
  final String label;
  final double value;
  final double step;
  final double min;
  final double max;
  final int decimals;
  final ValueChanged<double> onChanged;

  const _WpParam({
    required this.label,
    required this.value,
    required this.step,
    required this.min,
    required this.max,
    required this.decimals,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.surfaceVariant,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          Text(label,
              style: const TextStyle(
                  color: Colors.white38, fontSize: 10, letterSpacing: 0.5)),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              GestureDetector(
                onTap: () {
                  final v = (value - step).clamp(min, max);
                  if (v != value) onChanged(v);
                },
                child: const Icon(Icons.remove, size: 16, color: Colors.white38),
              ),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () async {
                    final v = await askNumber(context,
                        label: label,
                        value: value,
                        min: min,
                        max: max,
                        decimals: decimals);
                    if (v != null) onChanged(v);
                  },
                  child: Text(
                    decimals == 0
                        ? value.toInt().toString()
                        : value.toStringAsFixed(decimals),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: Color(0xFF80CBC4),
                        fontSize: 15,
                        fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              GestureDetector(
                onTap: () {
                  final v = (value + step).clamp(min, max);
                  if (v != value) onChanged(v);
                },
                child: const Icon(Icons.add, size: 16, color: Colors.white38),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Whirlpool hop-rad ─────────────────────────────────────────────────────────

class _WpHopRow extends StatelessWidget {
  final _HopAddition hop;
  final double ibu;
  final bool canDelete;
  final VoidCallback onDelete;
  final VoidCallback onChanged;

  const _WpHopRow({
    required this.hop,
    required this.ibu,
    required this.canDelete,
    required this.onDelete,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surfaceVariant,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(Icons.water, size: 13, color: Color(0xFF80CBC4)),
              const SizedBox(width: 6),
              Expanded(
                child: GestureDetector(
                  onTap: () => _rename(context),
                  child: Row(
                    children: [
                      Text(hop.name,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.bold)),
                      const SizedBox(width: 4),
                      const Icon(Icons.edit_outlined,
                          size: 10, color: Colors.white24),
                    ],
                  ),
                ),
              ),
              Text('${ibu.toStringAsFixed(1)} IBU',
                  style: const TextStyle(
                      color: Color(0xFF80CBC4),
                      fontSize: 12,
                      fontWeight: FontWeight.bold)),
              if (canDelete) ...[
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: onDelete,
                  child: const Icon(Icons.close, size: 15, color: Colors.white24),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _MiniStepper(
                  label: 'GRAM',
                  value: hop.grams,
                  step: 5,
                  min: 1,
                  max: 500,
                  decimals: 0,
                  onChanged: (v) {
                    hop.grams = v;
                    onChanged();
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MiniStepper(
                  label: 'AA %',
                  value: hop.aa,
                  step: 0.5,
                  min: 1.0,
                  max: 25.0,
                  decimals: 1,
                  onChanged: (v) {
                    hop.aa = v;
                    onChanged();
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _rename(BuildContext context) {
    final ctrl = TextEditingController(text: hop.name);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Text('Navn på humle',
            style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            contentPadding:
                EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Avbryt',
                style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            onPressed: () {
              if (ctrl.text.trim().isNotEmpty) {
                hop.name = ctrl.text.trim();
                onChanged();
              }
              Navigator.pop(ctx);
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }
}

// ── Hop-tilsetning modell ──────────────────────────────────────────────────────

class _HopAddition {
  String name;
  double grams;
  double aa;
  int minutes;

  _HopAddition({
    required this.name,
    required this.grams,
    required this.aa,
    required this.minutes,
  });

  factory _HopAddition.from(Hop h) => _HopAddition(
      name: h.name, grams: h.grams, aa: h.aa, minutes: h.minutes);

  Hop toHop() => Hop(name: name, grams: grams, aa: aa, minutes: minutes);
}

// ── Hop-rad widget ─────────────────────────────────────────────────────────────

class _HopRow extends StatelessWidget {
  final _HopAddition hop;
  final int index;
  final double ibu;
  final bool canDelete;
  final VoidCallback onDelete;
  final VoidCallback onChanged;

  const _HopRow({
    required this.hop,
    required this.index,
    required this.ibu,
    required this.canDelete,
    required this.onDelete,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => _rename(context),
                  child: Row(
                    children: [
                      const Icon(Icons.grass_outlined,
                          size: 14,
                          color: Color(0xFF80CBC4)),
                      const SizedBox(width: 6),
                      Text(hop.name,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.bold)),
                      const SizedBox(width: 4),
                      const Icon(Icons.edit_outlined,
                          size: 11, color: Colors.white24),
                    ],
                  ),
                ),
              ),
              Text('${ibu.toStringAsFixed(1)} IBU',
                  style: const TextStyle(
                      color: Color(0xFF80CBC4),
                      fontSize: 13,
                      fontWeight: FontWeight.bold)),
              if (canDelete) ...[
                const SizedBox(width: 10),
                GestureDetector(
                  onTap: onDelete,
                  child: const Icon(Icons.close,
                      size: 16, color: Colors.white24),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _MiniStepper(
                  label: 'GRAM',
                  value: hop.grams,
                  step: 5,
                  min: 1,
                  max: 500,
                  decimals: 0,
                  onChanged: (v) {
                    hop.grams = v;
                    onChanged();
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MiniStepper(
                  label: 'AA %',
                  value: hop.aa,
                  step: 0.5,
                  min: 1.0,
                  max: 25.0,
                  decimals: 1,
                  onChanged: (v) {
                    hop.aa = v;
                    onChanged();
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MiniStepper(
                  label: 'MIN',
                  value: hop.minutes.toDouble(),
                  step: 5,
                  min: 0,
                  max: 90,
                  decimals: 0,
                  onChanged: (v) {
                    hop.minutes = v.round();
                    onChanged();
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _rename(BuildContext context) {
    final ctrl = TextEditingController(text: hop.name);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Text('Navn på humle',
            style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            contentPadding:
                EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Avbryt',
                style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            onPressed: () {
              if (ctrl.text.trim().isNotEmpty) {
                hop.name = ctrl.text.trim();
                onChanged();
              }
              Navigator.pop(ctx);
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }
}

// ── Mini stepper ───────────────────────────────────────────────────────────────

class _MiniStepper extends StatelessWidget {
  final String label;
  final double value;
  final double step;
  final double min;
  final double max;
  final int decimals;
  final ValueChanged<double> onChanged;

  const _MiniStepper({
    required this.label,
    required this.value,
    required this.step,
    required this.min,
    required this.max,
    required this.decimals,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.surfaceVariant,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          Text(label,
              style: const TextStyle(
                  color: Colors.white38, fontSize: 10, letterSpacing: 0.5)),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              GestureDetector(
                onTap: () {
                  final v = (value - step).clamp(min, max);
                  if (v != value) onChanged(v);
                },
                child: const Icon(Icons.remove, size: 16, color: Colors.white38),
              ),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () async {
                    final v = await askNumber(context,
                        label: label,
                        value: value,
                        min: min,
                        max: max,
                        decimals: decimals);
                    if (v != null) onChanged(v);
                  },
                  child: Text(
                    decimals == 0
                        ? value.toInt().toString()
                        : value.toStringAsFixed(decimals),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              GestureDetector(
                onTap: () {
                  final v = (value + step).clamp(min, max);
                  if (v != value) onChanged(v);
                },
                child: const Icon(Icons.add, size: 16, color: Colors.white38),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── IBU bar ────────────────────────────────────────────────────────────────────

class _IbuBar extends StatelessWidget {
  final double ibu;

  const _IbuBar({required this.ibu});

  @override
  Widget build(BuildContext context) {
    final ranges = [
      ('Lett', 0.0, 20.0, Colors.green[300]!),
      ('Moderat', 20.0, 40.0, Colors.yellow[600]!),
      ('Bitter', 40.0, 60.0, Colors.orange),
      ('Svært bitter', 60.0, 100.0, Colors.red[400]!),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: Row(
            children: ranges.map((r) {
              final filled = ibu.clamp(r.$2, r.$3);
              final fraction = (filled - r.$2) / (r.$3 - r.$2);
              return Expanded(
                child: Container(
                  height: 6,
                  color: r.$4.withValues(
                      alpha: fraction > 0 ? 0.3 + fraction * 0.7 : 0.15),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: ranges
              .map((r) => Expanded(
                    child: Text(r.$1,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: Colors.white24, fontSize: 9)),
                  ))
              .toList(),
        ),
      ],
    );
  }
}

// ── Referansetabell ────────────────────────────────────────────────────────────

class _StyleReferenceTable extends StatefulWidget {
  @override
  State<_StyleReferenceTable> createState() => _StyleReferenceTableState();
}

class _StyleReferenceTableState extends State<_StyleReferenceTable> {
  bool _expanded = false;

  static const _rows = [
    ('Witbier / Hveteøl', '8–20'),
    ('Pale Ale', '20–40'),
    ('IPA', '40–70'),
    ('Double IPA', '60–100+'),
    ('Stout / Porter', '25–45'),
    ('Lager / Pilsner', '15–40'),
    ('Belgisk ale', '20–35'),
    ('Barleywine', '35–70'),
  ];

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
                  child: Text('IBU-referanse per ølstil',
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
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceVariant,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    children: _rows
                        .map((r) => Padding(
                              padding:
                                  const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                children: [
                                  Expanded(
                                      child: Text(r.$1,
                                          style: const TextStyle(
                                              color: Colors.white60,
                                              fontSize: 12))),
                                  Text('${r.$2} IBU',
                                      style: const TextStyle(
                                          color: AppTheme.amber,
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold)),
                                ],
                              ),
                            ))
                        .toList(),
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}
