import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme.dart';
import '../utils/calculations.dart';

class ConverterScreen extends StatefulWidget {
  const ConverterScreen({super.key});

  @override
  State<ConverterScreen> createState() => _ConverterScreenState();
}

class _ConverterScreenState extends State<ConverterScreen> {
  // Volum
  final _litCtrl = TextEditingController();
  final _galCtrl = TextEditingController();
  // Vekt (kg/lbs)
  final _kgCtrl = TextEditingController();
  final _lbCtrl = TextEditingController();
  // Vekt (g/oz)
  final _gCtrl = TextEditingController();
  final _ozCtrl = TextEditingController();
  // Temp
  final _cCtrl = TextEditingController();
  final _fCtrl = TextEditingController();

  bool _editing = false;

  @override
  void dispose() {
    for (final c in [_litCtrl, _galCtrl, _kgCtrl, _lbCtrl, _gCtrl, _ozCtrl, _cCtrl, _fCtrl]) {
      c.dispose();
    }
    super.dispose();
  }

  void _convert(
    TextEditingController from,
    TextEditingController to,
    double Function(double) fn,
    String v,
  ) {
    if (_editing) return;
    _editing = true;
    final d = double.tryParse(v.replaceAll(',', '.'));
    to.text = d != null ? fn(d).toStringAsFixed(3).replaceAll(RegExp(r'\.?0+$'), '') : '';
    _editing = false;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Enhetskonverterer')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _Section(
            title: 'VOLUM',
            icon: Icons.water_drop_outlined,
            iconColor: const Color(0xFF4FC3F7),
            children: [
              _ConvPair(
                leftCtrl: _litCtrl,
                rightCtrl: _galCtrl,
                leftLabel: 'Liter',
                rightLabel: 'Gallon (US)',
                onLeftChanged: (v) => _convert(_litCtrl, _galCtrl, litersToGallons, v),
                onRightChanged: (v) => _convert(_galCtrl, _litCtrl, gallonsToLiters, v),
              ),
              _RefDropdown(rows: const [
                ('1 gal', '3.785 L'),
                ('5 gal', '18.93 L'),
                ('10 gal', '37.85 L'),
                ('20 L', '5.28 gal'),
                ('25 L', '6.60 gal'),
                ('30 L', '7.93 gal'),
              ]),
            ],
          ),
          const SizedBox(height: 14),
          _Section(
            title: 'VEKT',
            icon: Icons.scale_outlined,
            iconColor: const Color(0xFF81C784),
            children: [
              _ConvPair(
                leftCtrl: _kgCtrl,
                rightCtrl: _lbCtrl,
                leftLabel: 'Kilogram (kg)',
                rightLabel: 'Pund (lbs)',
                onLeftChanged: (v) => _convert(_kgCtrl, _lbCtrl, kgToLbs, v),
                onRightChanged: (v) => _convert(_lbCtrl, _kgCtrl, lbsToKg, v),
              ),
              const SizedBox(height: 12),
              _ConvPair(
                leftCtrl: _gCtrl,
                rightCtrl: _ozCtrl,
                leftLabel: 'Gram (g)',
                rightLabel: 'Unse (oz)',
                onLeftChanged: (v) => _convert(_gCtrl, _ozCtrl, gramsToOz, v),
                onRightChanged: (v) => _convert(_ozCtrl, _gCtrl, ozToGrams, v),
              ),
              _RefDropdown(rows: const [
                ('1 lb', '453.6 g'),
                ('1 oz', '28.35 g'),
                ('1 kg', '2.205 lbs'),
                ('100 g', '3.527 oz'),
                ('500 g', '1.102 lbs'),
                ('1 kg', '35.27 oz'),
              ]),
            ],
          ),
          const SizedBox(height: 14),
          _Section(
            title: 'TEMPERATUR',
            icon: Icons.thermostat_outlined,
            iconColor: const Color(0xFFFF8A65),
            children: [
              _ConvPair(
                leftCtrl: _cCtrl,
                rightCtrl: _fCtrl,
                leftLabel: 'Celsius (°C)',
                rightLabel: 'Fahrenheit (°F)',
                onLeftChanged: (v) => _convert(_cCtrl, _fCtrl, celsiusToFahrenheit, v),
                onRightChanged: (v) => _convert(_fCtrl, _cCtrl, fahrenheitToCelsius, v),
              ),
              _RefDropdown(rows: const [
                ('63 °C', '145 °F — fermentasjonssteg'),
                ('67 °C', '153 °F — standard mesking'),
                ('72 °C', '162 °F — høyt meskesteg'),
                ('78 °C', '172 °F — mash-out'),
                ('100 °C', '212 °F — koking'),
              ]),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Seksjons-kort ─────────────────────────────────────────────────────────────

class _Section extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color iconColor;
  final List<Widget> children;

  const _Section({
    required this.title,
    required this.icon,
    required this.iconColor,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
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
                  color: iconColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: iconColor, size: 16),
              ),
              const SizedBox(width: 10),
              Text(title,
                  style: const TextStyle(
                      color: Colors.white54,
                      fontSize: 12,
                      letterSpacing: 1.2,
                      fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

// ── Konverter-par ─────────────────────────────────────────────────────────────

class _ConvPair extends StatelessWidget {
  final TextEditingController leftCtrl;
  final TextEditingController rightCtrl;
  final String leftLabel;
  final String rightLabel;
  final ValueChanged<String> onLeftChanged;
  final ValueChanged<String> onRightChanged;

  const _ConvPair({
    required this.leftCtrl,
    required this.rightCtrl,
    required this.leftLabel,
    required this.rightLabel,
    required this.onLeftChanged,
    required this.onRightChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: _Field(ctrl: leftCtrl, label: leftLabel, onChanged: onLeftChanged),
        ),
        const Padding(
          padding: EdgeInsets.only(bottom: 10, left: 6, right: 6),
          child: Icon(Icons.swap_horiz, color: Colors.white24, size: 22),
        ),
        Expanded(
          child: _Field(ctrl: rightCtrl, label: rightLabel, onChanged: onRightChanged),
        ),
      ],
    );
  }
}

class _Field extends StatelessWidget {
  final TextEditingController ctrl;
  final String label;
  final ValueChanged<String> onChanged;

  const _Field({required this.ctrl, required this.label, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(color: Colors.white38, fontSize: 11)),
        const SizedBox(height: 5),
        TextField(
          controller: ctrl,
          onChanged: onChanged,
          keyboardType:
              const TextInputType.numberWithOptions(decimal: true, signed: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,-]'))
          ],
          style: const TextStyle(
              color: Colors.white, fontSize: 20, fontWeight: FontWeight.w500),
          decoration: InputDecoration(
            filled: true,
            fillColor: AppTheme.surfaceVariant,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppTheme.amber, width: 1.5),
            ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
        ),
      ],
    );
  }
}

// ── Referanse-nedtrekksmeny ───────────────────────────────────────────────────

class _RefDropdown extends StatefulWidget {
  final List<(String, String)> rows;

  const _RefDropdown({required this.rows});

  @override
  State<_RefDropdown> createState() => _RefDropdownState();
}

class _RefDropdownState extends State<_RefDropdown> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const SizedBox(height: 6),
        GestureDetector(
          onTap: () => setState(() => _expanded = !_expanded),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
                  child: Text('Vanlige mengder',
                      style: TextStyle(color: Colors.white38, fontSize: 12)),
                ),
                Icon(
                  _expanded ? Icons.expand_less : Icons.expand_more,
                  size: 16,
                  color: Colors.white24,
                ),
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
                    children: widget.rows
                        .map((r) => Padding(
                              padding:
                                  const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                children: [
                                  Text(r.$1,
                                      style: const TextStyle(
                                          color: AppTheme.amber,
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold)),
                                  const SizedBox(width: 8),
                                  const Text('=',
                                      style: TextStyle(
                                          color: Colors.white24,
                                          fontSize: 12)),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(r.$2,
                                        style: const TextStyle(
                                            color: Colors.white60,
                                            fontSize: 13)),
                                  ),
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
