import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/batch.dart';
import '../theme.dart';
import '../utils/calculations.dart';
import '../widgets/number_dialog.dart';
import '../widgets/brew_link.dart';
import '../widgets/stepper_input.dart';

// Målprofil per ølstil (Ca, Mg, Na, Cl, SO4, HCO3) — alle i mg/L (ppm).
// Na og HCO3 er øvre grenser, unntatt HCO3 i mørke øl, der den er et mål.
class _StyleTarget {
  final String name;
  final String description;
  final int ca, mg, na, cl, so4, hco3;

  /// Mørkt malt gjør mesken sur, og da trengs natron. I lyse øl gjør det skade.
  final bool darkMalt;

  const _StyleTarget({
    required this.name,
    required this.description,
    required this.ca,
    required this.mg,
    required this.na,
    required this.cl,
    required this.so4,
    required this.hco3,
    this.darkMalt = false,
  });

  WaterProfile get profile => WaterProfile(
        ca: ca.toDouble(),
        mg: mg.toDouble(),
        na: na.toDouble(),
        cl: cl.toDouble(),
        so4: so4.toDouble(),
        hco3: hco3.toDouble(),
      );
}

const _styles = [
  _StyleTarget(
    name: 'NEIPA / Hazy',
    description: 'Myk og fruktig — høy Cl, lav SO₄',
    ca: 75, mg: 5, na: 15, cl: 100, so4: 50, hco3: 50,
  ),
  _StyleTarget(
    name: 'IPA / Bitter',
    description: 'Tørr, bitter — høy SO₄',
    ca: 100, mg: 10, na: 10, cl: 50, so4: 200, hco3: 50,
  ),
  _StyleTarget(
    name: 'Pale Ale',
    description: 'Balansert, lett bitter',
    ca: 75, mg: 10, na: 10, cl: 50, so4: 150, hco3: 50,
  ),
  _StyleTarget(
    name: 'Lager / Pilsner',
    description: 'Ren, lett — lave ioner',
    ca: 50, mg: 5, na: 5, cl: 25, so4: 30, hco3: 50,
  ),
  _StyleTarget(
    name: 'Belgisk ale',
    description: 'Balansert, lett mineral',
    ca: 80, mg: 15, na: 20, cl: 60, so4: 100, hco3: 100,
  ),
  _StyleTarget(
    name: 'Stout / Porter',
    description: 'Mørk, rund — lav sulfat',
    ca: 100, mg: 10, na: 20, cl: 60, so4: 60, hco3: 150, darkMalt: true,
  ),
];

class WaterSaltScreen extends StatefulWidget {
  /// Brygget tallene hører til. Null gir brygget som er i bruk.
  final String? brewId;

  const WaterSaltScreen({super.key, this.brewId});

  @override
  State<WaterSaltScreen> createState() => _WaterSaltScreenState();
}

class _WaterSaltScreenState extends State<WaterSaltScreen>
    with BrewLinked {
  @override
  String? get requestedBrewId => widget.brewId;

  /// True når vannmengden er regnet ut fra malt og volum i brygget.
  bool _volumeFromBrew = false;

  @override
  void readBrew(Batch b) {
    final water = b.water;
    _volumeFromBrew = water != null;
    _volumeL = (water == null
            ? b.volumeL ?? _volumeL
            : (water.mash + water.sparge).roundToDouble())
        .clamp(1, 200);
    final i = _styles.indexWhere((s) => s.name == b.waterStyle);
    _selectedStyle = i >= 0 ? i : _styleFor(b.style);
  }

  // Vannmengden hører til vannkalkulatoren og lagres ikke herfra
  @override
  Batch writeBrew(Batch b) =>
      b.copyWith(waterStyle: _styles[_selectedStyle].name);

  /// Nærmeste vannprofil for et fritt skrevet stilnavn.
  static int _styleFor(String style) {
    final s = style.toLowerCase();
    bool has(List<String> words) => words.any(s.contains);
    if (has(['neipa', 'hazy'])) return 0;
    if (has(['ipa', 'bitter'])) return 1;
    if (has(['pale'])) return 2;
    if (has(['lager', 'pils'])) return 3;
    if (has(['belg', 'saison', 'tripel', 'dubbel'])) return 4;
    if (has(['stout', 'porter'])) return 5;
    return 0;
  }

  int _selectedStyle = 0;
  double _volumeL = 20.0;
  bool _showManual = false;

  // Ditt eget vann i mg/L: Ca, Mg, Na, Cl, SO4, HCO3. Bare nuller = RO-vann.
  static const _prefsKey = 'source_water';
  List<double> _tap = List.filled(6, 0.0);
  bool _showSource = false;

  WaterProfile get _source => WaterProfile(
      ca: _tap[0],
      mg: _tap[1],
      na: _tap[2],
      cl: _tap[3],
      so4: _tap[4],
      hco3: _tap[5]);

  bool get _isRo => _tap.every((v) => v == 0);

  @override
  void initState() {
    super.initState();
    _loadSource();
  }

  Future<void> _loadSource() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList(_prefsKey);
    if (saved == null || saved.length != 6 || !mounted) return;
    setState(() =>
        _tap = [for (final s in saved) double.tryParse(s) ?? 0.0]);
  }

  Future<void> _setSource(List<double> tap) async {
    setState(() {
      _tap = tap;
      _manGypsumG = _manCacl2G = _manMgso4G = _manNahco3G = null;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_prefsKey, [for (final v in tap) '$v']);
  }

  _SaltRecipe _recipe(double vol, _StyleTarget t) {
    final r = saltRecipe(
        volumeL: vol,
        target: t.profile,
        source: _source,
        useBicarbonate: t.darkMalt);
    return _SaltRecipe(
      gypsumG: r.gypsumG,
      cacl2G: r.cacl2G,
      mgso4G: r.mgso4G,
      nahco3G: r.nahco3G,
    );
  }

  // Manuelle overrides (null = bruk anbefalt)
  double? _manGypsumG, _manCacl2G, _manMgso4G, _manNahco3G;

  @override
  Widget build(BuildContext context) {
    final style = _styles[_selectedStyle];
    final rec = _recipe(_volumeL, style);

    final gypsumG = _manGypsumG ?? rec.gypsumG;
    final cacl2G  = _manCacl2G  ?? rec.cacl2G;
    final mgso4G  = _manMgso4G  ?? rec.mgso4G;
    final nahco3G = _manNahco3G ?? rec.nahco3G;

    final profile = calcWaterProfile(
      volumeL: _volumeL,
      gypsumG: gypsumG,
      cacl2G: cacl2G,
      mgso4G: mgso4G,
      nahco3G: nahco3G,
      source: _source,
    );
    final so4cl = profile.cl > 0 ? profile.so4 / profile.cl : (profile.so4 > 0 ? 99.0 : 0.0);

    return brewGuard(Scaffold(
      bottomNavigationBar: brewBar(),
      appBar: AppBar(
        title: const Text('Vannjustering'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => resetValues(() {
              _volumeL = 20.0;
              _volumeFromBrew = false;
              _selectedStyle = 0;
              _manGypsumG = _manCacl2G = _manMgso4G = _manNahco3G = null;
              _showManual = false;
            }),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Ølstil-velger ───────────────────────────────────────────
            const Text('ØLSTIL',
                style: TextStyle(
                    color: Colors.white38, fontSize: 11, letterSpacing: 1.5)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: List.generate(_styles.length, (i) {
                final sel = i == _selectedStyle;
                return GestureDetector(
                  onTap: () => setState(() {
                    _selectedStyle = i;
                    _manGypsumG = _manCacl2G = _manMgso4G = _manNahco3G = null;
                  }),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: sel ? AppTheme.amber : AppTheme.surfaceVariant,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                          color: sel
                              ? AppTheme.amber
                              : Colors.white12),
                    ),
                    child: Text(
                      _styles[i].name,
                      style: TextStyle(
                        color: sel ? Colors.black87 : Colors.white60,
                        fontWeight:
                            sel ? FontWeight.bold : FontWeight.normal,
                        fontSize: 13,
                      ),
                    ),
                  ),
                );
              }),
            ),
            const SizedBox(height: 6),
            Text(
              style.description,
              style: const TextStyle(color: Colors.white38, fontSize: 12),
            ),
            const SizedBox(height: 20),

            // ── Volum ───────────────────────────────────────────────────
            StepperInput(
              label: 'VANNVOLUM',
              value: _volumeL,
              step: 1.0,
              min: 1.0,
              max: 200.0,
              unit: 'liter',
              decimals: 0,
              presets: const [10, 20, 25, 30, 40, 50, 65, 100],
              onChanged: (v) => setState(() {
                _volumeL = v;
                _volumeFromBrew = false;
                _manGypsumG = _manCacl2G = _manMgso4G = _manNahco3G = null;
              }),
            ),
            if (_volumeFromBrew)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text('Meskevann og skyllevann i brygget til sammen',
                    style: TextStyle(color: Colors.white54, fontSize: 12)),
              ),
            const SizedBox(height: 6),
            _SourceWater(
              values: _tap,
              isRo: _isRo,
              open: _showSource,
              onToggle: () => setState(() => _showSource = !_showSource),
              onChanged: _setSource,
            ),
            if (_source.hco3 > style.hco3 * 1.3) ...[
              const SizedBox(height: 8),
              const Text(
                'Vannet ditt har mer bikarbonat enn stilen bør ha. Bland det med '
                'RO-vann, eller senk pH i mesken med melkesyre.',
                style: TextStyle(color: Color(0xFFFFB74D), fontSize: 12),
              ),
            ],
            const SizedBox(height: 24),

            // ── Anbefalt oppskrift ──────────────────────────────────────
            const Text('ANBEFALT SALTTILSETNING',
                style: TextStyle(
                    color: Colors.white38, fontSize: 11, letterSpacing: 1.5)),
            const SizedBox(height: 12),
            _RecipeCard(recipe: rec, actual: _SaltRecipe(
              gypsumG: gypsumG,
              cacl2G: cacl2G,
              mgso4G: mgso4G,
              nahco3G: nahco3G,
            )),
            const SizedBox(height: 16),

            // ── Ioneprofil ──────────────────────────────────────────────
            _IonResult(
              profile: profile,
              target: style,
              so4clRatio: so4cl,
            ),
            const SizedBox(height: 16),

            // ── Manuell justering ───────────────────────────────────────
            GestureDetector(
              onTap: () => setState(() => _showManual = !_showManual),
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceVariant,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.tune,
                        size: 15, color: Colors.white38),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text('Juster saltmengder manuelt',
                          style: TextStyle(
                              color: Colors.white54, fontSize: 13)),
                    ),
                    Icon(
                        _showManual
                            ? Icons.expand_less
                            : Icons.expand_more,
                        size: 16,
                        color: Colors.white24),
                  ],
                ),
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeInOut,
              child: _showManual
                  ? Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Column(
                        children: [
                          _ManualSalt(
                            label: 'Gips (CaSO₄·2H₂O)',
                            note: 'Ca + SO₄ · bitter/tørr',
                            color: const Color(0xFFFFB74D),
                            value: gypsumG,
                            recommended: rec.gypsumG,
                            onChanged: (v) =>
                                setState(() => _manGypsumG = v),
                          ),
                          const SizedBox(height: 8),
                          _ManualSalt(
                            label: 'Kalsiumklorid (CaCl₂·2H₂O)',
                            note: 'Ca + Cl · myk/maltfokusert',
                            color: const Color(0xFF80CBC4),
                            value: cacl2G,
                            recommended: rec.cacl2G,
                            onChanged: (v) =>
                                setState(() => _manCacl2G = v),
                          ),
                          const SizedBox(height: 8),
                          _ManualSalt(
                            label: 'Bittersalt (MgSO₄·7H₂O)',
                            note: 'Mg + SO₄ · bruk sparsomt',
                            color: const Color(0xFF81C784),
                            value: mgso4G,
                            recommended: rec.mgso4G,
                            onChanged: (v) =>
                                setState(() => _manMgso4G = v),
                          ),
                          const SizedBox(height: 8),
                          _ManualSalt(
                            label: 'Natronbikarbonat (NaHCO₃)',
                            note: 'Na + HCO₃ · alkalitet for mørke øl',
                            color: const Color(0xFFCE93D8),
                            value: nahco3G,
                            recommended: rec.nahco3G,
                            onChanged: (v) =>
                                setState(() => _manNahco3G = v),
                          ),
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    ));
  }
}

const _maxSaltG = 200.0; // 200 liter kan kreve langt over 30 g

// ── Eget vann ──────────────────────────────────────────────────────────────────

class _SourceWater extends StatelessWidget {
  final List<double> values;
  final bool isRo;
  final bool open;
  final VoidCallback onToggle;
  final ValueChanged<List<double>> onChanged;

  const _SourceWater({
    required this.values,
    required this.isRo,
    required this.open,
    required this.onToggle,
    required this.onChanged,
  });

  static const _names = [
    'Kalsium (Ca)',
    'Magnesium (Mg)',
    'Natrium (Na)',
    'Klorid (Cl)',
    'Sulfat (SO₄)',
    'Bikarbonat (HCO₃)',
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.surfaceVariant,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onToggle,
            child: Row(
              children: [
                const Icon(Icons.water_drop_outlined,
                    size: 15, color: Color(0xFF4FC3F7)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isRo
                        ? 'Vannet ditt: RO/destillert'
                        : 'Vannet ditt: egne verdier',
                    style:
                        const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ),
                Icon(open ? Icons.expand_less : Icons.expand_more,
                    size: 16, color: Colors.white38),
              ],
            ),
          ),
          if (open) ...[
            const SizedBox(height: 10),
            const Text(
              'Bruker du springvann, fyll inn tallene i mg/L fra vannverkets '
              'analyse. Alkalitet i mmol/L ganger 61 gir bikarbonat.',
              style: TextStyle(color: Colors.white54, fontSize: 12),
            ),
            for (var i = 0; i < 6; i++)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () async {
                  final v = await askNumber(context,
                      label: _names[i],
                      value: values[i],
                      min: 0,
                      max: 1000,
                      decimals: 1,
                      unit: 'mg/L');
                  if (v != null) onChanged([...values]..[i] = v);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(_names[i],
                            style: const TextStyle(
                                color: Colors.white70, fontSize: 13)),
                      ),
                      Text('${values[i].toStringAsFixed(1)} mg/L',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.bold)),
                      const SizedBox(width: 6),
                      const Icon(Icons.edit_outlined,
                          size: 12, color: Colors.white30),
                    ],
                  ),
                ),
              ),
            if (!isRo)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => onChanged(List.filled(6, 0.0)),
                  child: const Text('Bruk RO-vann'),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

// ── Data-klasse for oppskrift ──────────────────────────────────────────────────

class _SaltRecipe {
  final double gypsumG, cacl2G, mgso4G, nahco3G;
  const _SaltRecipe(
      {required this.gypsumG,
      required this.cacl2G,
      required this.mgso4G,
      required this.nahco3G});
}

// ── Oppskrift-kort ─────────────────────────────────────────────────────────────

class _RecipeCard extends StatelessWidget {
  final _SaltRecipe recipe;
  final _SaltRecipe actual;
  const _RecipeCard({required this.recipe, required this.actual});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: AppTheme.amber.withValues(alpha: 0.3), width: 1.5),
      ),
      child: Column(
        children: [
          _SaltRow(
            label: 'Gips',
            formula: 'CaSO₄·2H₂O',
            grams: actual.gypsumG,
            color: const Color(0xFFFFB74D),
          ),
          const SizedBox(height: 10),
          _SaltRow(
            label: 'Kalsiumklorid',
            formula: 'CaCl₂·2H₂O',
            grams: actual.cacl2G,
            color: const Color(0xFF80CBC4),
          ),
          const SizedBox(height: 10),
          _SaltRow(
            label: 'Bittersalt',
            formula: 'MgSO₄·7H₂O',
            grams: actual.mgso4G,
            color: const Color(0xFF81C784),
          ),
          const SizedBox(height: 10),
          _SaltRow(
            label: 'Natronbikarbonat',
            formula: 'NaHCO₃',
            grams: actual.nahco3G,
            color: const Color(0xFFCE93D8),
          ),
        ],
      ),
    );
  }
}

class _SaltRow extends StatelessWidget {
  final String label;
  final String formula;
  final double grams;
  final Color color;

  const _SaltRow({
    required this.label,
    required this.formula,
    required this.grams,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: const TextStyle(
                      color: Colors.white70, fontSize: 13)),
              Text(formula,
                  style: const TextStyle(
                      color: Colors.white30, fontSize: 10)),
            ],
          ),
        ),
        Text(
          grams <= 0 ? '—' : '${grams.toStringAsFixed(1)} g',
          style: TextStyle(
            color: grams > 0 ? color : Colors.white24,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}

// ── Ioneprofil-resultat ────────────────────────────────────────────────────────

class _IonResult extends StatelessWidget {
  final WaterProfile profile;
  final _StyleTarget target;
  final double so4clRatio;

  const _IonResult(
      {required this.profile,
      required this.target,
      required this.so4clRatio});

  @override
  Widget build(BuildContext context) {
    final p = profile;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: const Color(0xFF4FC3F7).withValues(alpha: 0.3),
            width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('IONEPROFIL (mg/L)',
              style: TextStyle(
                  color: Colors.white38, fontSize: 11, letterSpacing: 1.5)),
          const SizedBox(height: 12),
          Row(
            children: [
              _IonChip('Ca²⁺', p.ca, target.ca.toDouble()),
              const SizedBox(width: 8),
              _IonChip('Mg²⁺', p.mg, target.mg.toDouble()),
              const SizedBox(width: 8),
              _IonChip('Na⁺', p.na, target.na.toDouble(), isMax: true),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _IonChip('Cl⁻', p.cl, target.cl.toDouble()),
              const SizedBox(width: 8),
              _IonChip('SO₄²⁻', p.so4, target.so4.toDouble()),
              const SizedBox(width: 8),
              _IonChip('HCO₃⁻', p.hco3, target.hco3.toDouble(),
                  isMax: !target.darkMalt),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppTheme.surfaceVariant,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('SO₄ : Cl balanse',
                          style: TextStyle(
                              color: Colors.white38, fontSize: 11)),
                      Text(
                        so4clRatio == 0
                            ? '—'
                            : so4clRatio > 90
                                ? 'Kun SO₄'
                                : '${so4clRatio.toStringAsFixed(1)} : 1',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
                Text(
                  _balanceDesc(so4clRatio),
                  style: TextStyle(
                      color: _balanceColor(so4clRatio),
                      fontSize: 12,
                      fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _balanceDesc(double r) {
    if (r == 0) return '—';
    if (r < 0.5) return 'Meget maltfokusert';
    if (r < 0.9) return 'Maltfokusert';
    if (r < 1.1) return 'Balansert';
    if (r < 2.0) return 'Bitter/tørr';
    return 'Meget bitter';
  }

  Color _balanceColor(double r) {
    if (r == 0) return Colors.white24;
    if (r < 0.9) return const Color(0xFF80CBC4);
    if (r < 1.1) return const Color(0xFF81C784);
    return const Color(0xFFFFB74D);
  }
}

class _IonChip extends StatelessWidget {
  final String label;
  final double value;
  final double target;
  final bool isMax; // målet er en øvre grense

  const _IonChip(this.label, this.value, this.target, {this.isMax = false});

  @override
  Widget build(BuildContext context) {
    // Grønn om innenfor ±30% av target, oransje om over dobbelt
    final diff = target <= 0 || (isMax && value <= target)
        ? 0.0
        : (value - target).abs() / target;
    final color = diff < 0.3
        ? const Color(0xFF81C784)
        : diff < 0.6
            ? const Color(0xFFFFB74D)
            : Colors.red[300]!;

    return Expanded(
      child: Container(
        padding:
            const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: AppTheme.surfaceVariant,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Text(label,
                style:
                    const TextStyle(color: Colors.white38, fontSize: 10)),
            const SizedBox(height: 3),
            Text(
              value.toStringAsFixed(0),
              style: TextStyle(
                  color: color,
                  fontSize: 16,
                  fontWeight: FontWeight.bold),
            ),
            Text('${isMax ? 'maks' : '/'} ${target.toStringAsFixed(0)}',
                style: const TextStyle(
                    color: Colors.white24, fontSize: 9)),
          ],
        ),
      ),
    );
  }
}

// ── Manuell salt-justering ─────────────────────────────────────────────────────

class _ManualSalt extends StatelessWidget {
  final String label;
  final String note;
  final Color color;
  final double value;
  final double recommended;
  final ValueChanged<double> onChanged;

  const _ManualSalt({
    required this.label,
    required this.note,
    required this.color,
    required this.value,
    required this.recommended,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding:
          const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration:
                BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                        fontWeight: FontWeight.bold)),
                Text(note,
                    style: const TextStyle(
                        color: Colors.white30, fontSize: 10)),
              ],
            ),
          ),
          Row(
            children: [
              GestureDetector(
                onTap: () => onChanged((value - 0.5).clamp(0.0, _maxSaltG)),
                child: const Icon(Icons.remove,
                    size: 18, color: Colors.white38),
              ),
              SizedBox(
                width: 52,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () async {
                    final v = await askNumber(context,
                        label: label,
                        value: value,
                        min: 0,
                        max: _maxSaltG,
                        decimals: 1,
                        unit: 'g');
                    if (v != null) onChanged(v);
                  },
                  child: Text(
                    '${value.toStringAsFixed(1)} g',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: color,
                        fontSize: 14,
                        fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              GestureDetector(
                onTap: () => onChanged((value + 0.5).clamp(0.0, _maxSaltG)),
                child: const Icon(Icons.add,
                    size: 18, color: Colors.white38),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
