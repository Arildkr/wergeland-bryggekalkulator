import 'package:flutter/material.dart';
import '../theme.dart';

/// Drum/wheel-velger for gravity-input.
/// SG-modus:    viser 1.[d1][d2][d3]   (d1=0–2, d2/d3=0–9)
/// Plato-modus: viser [d1][d2].[d3]    (d1=0–6, d2/d3=0–9)
class GravityDrumPicker extends StatefulWidget {
  final String label;

  /// Verdi i valgt enhet (SG: 1.050, Plato: 12.5)
  final double initialValue;
  final bool isSG;
  final ValueChanged<double> onChanged;

  /// Overstyrer standard enhetsetikett ('SG' / '°P')
  final String? unitLabel;

  const GravityDrumPicker({
    super.key,
    required this.label,
    required this.initialValue,
    required this.isSG,
    required this.onChanged,
    this.unitLabel,
  });

  @override
  State<GravityDrumPicker> createState() => _GravityDrumPickerState();
}

class _GravityDrumPickerState extends State<GravityDrumPicker> {
  late int _d1, _d2, _d3;
  late FixedExtentScrollController _c1, _c2, _c3;

  // Antall siffer i hvert hjul (brukes til loop-offset)
  int get _count1 => widget.isSG ? 3 : 7;
  static const int _count23 = 10;

  @override
  void initState() {
    super.initState();
    _parse(widget.initialValue);
    // Start midt i loopen så det er plass å scrolle begge veier
    _c1 = FixedExtentScrollController(initialItem: _count1 * 500 + _d1);
    _c2 = FixedExtentScrollController(initialItem: _count23 * 500 + _d2);
    _c3 = FixedExtentScrollController(initialItem: _count23 * 500 + _d3);
  }

  @override
  void dispose() {
    _c1.dispose();
    _c2.dispose();
    _c3.dispose();
    super.dispose();
  }

  void _parse(double v) {
    if (widget.isSG) {
      final dec = ((v - 1.0) * 1000).round().clamp(0, 299);
      _d1 = dec ~/ 100;
      _d2 = (dec % 100) ~/ 10;
      _d3 = dec % 10;
    } else {
      final tenths = (v * 10).round().clamp(0, 699);
      _d1 = tenths ~/ 100;
      _d2 = (tenths % 100) ~/ 10;
      _d3 = tenths % 10;
    }
  }

  double get _value => widget.isSG
      ? 1.0 + _d1 * 0.1 + _d2 * 0.01 + _d3 * 0.001
      : _d1 * 10.0 + _d2 + _d3 * 0.1;

  @override
  Widget build(BuildContext context) {
    const drumH = 132.0;
    const itemH = 44.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.label,
          style: const TextStyle(
            color: Colors.white54,
            fontSize: 12,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: AppTheme.surfaceVariant,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white10),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (widget.isSG) ...[
                _FixedText('1.'),
                _drum(_c1, widget.isSG ? 3 : 7, (v) {
                  setState(() => _d1 = v);
                  widget.onChanged(_value);
                }, drumH, itemH),
                _drum(_c2, 10, (v) {
                  setState(() => _d2 = v);
                  widget.onChanged(_value);
                }, drumH, itemH),
                _drum(_c3, 10, (v) {
                  setState(() => _d3 = v);
                  widget.onChanged(_value);
                }, drumH, itemH),
              ] else ...[
                _drum(_c1, 7, (v) {
                  setState(() => _d1 = v);
                  widget.onChanged(_value);
                }, drumH, itemH),
                _drum(_c2, 10, (v) {
                  setState(() => _d2 = v);
                  widget.onChanged(_value);
                }, drumH, itemH),
                _FixedText('.'),
                _drum(_c3, 10, (v) {
                  setState(() => _d3 = v);
                  widget.onChanged(_value);
                }, drumH, itemH),
              ],
              const SizedBox(width: 10),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.label.startsWith('ORIGINAL') ? 'OG' : 'FG',
                    style: const TextStyle(
                      color: AppTheme.amber,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    widget.unitLabel ?? (widget.isSG ? 'SG' : '°P'),
                    style: const TextStyle(
                      color: Colors.white30,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _drum(
    FixedExtentScrollController ctrl,
    int count,
    ValueChanged<int> onChanged,
    double height,
    double itemH,
  ) {
    return SizedBox(
      width: 44,
      height: height,
      child: Stack(
        children: [
          // Amber highlight band i midten
          Center(
            child: Container(
              height: itemH,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(
                color: AppTheme.amber.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: AppTheme.amber.withValues(alpha: 0.22),
                ),
              ),
            ),
          ),
          // Scroll-hjul (looper rundt)
          ListWheelScrollView.useDelegate(
            controller: ctrl,
            itemExtent: itemH,
            perspective: 0.003,
            diameterRatio: 1.6,
            physics: const FixedExtentScrollPhysics(),
            onSelectedItemChanged: (i) => onChanged(i % count),
            childDelegate: ListWheelChildLoopingListDelegate(
              children: List.generate(
                count,
                (i) => Center(
                  child: Text(
                    '$i',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Topp-fade
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: (height - itemH) / 2,
            child: IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      AppTheme.surfaceVariant,
                      AppTheme.surfaceVariant.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Bunn-fade
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            height: (height - itemH) / 2,
            child: IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      AppTheme.surfaceVariant,
                      AppTheme.surfaceVariant.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FixedText extends StatelessWidget {
  final String text;

  const _FixedText(this.text);

  @override
  Widget build(BuildContext context) {
    // Høyde = én rad (itemH) slik at den sentreres til midt i hjulet
    return SizedBox(
      height: 44,
      width: 24,
      child: Center(
        child: Text(
          text,
          style: const TextStyle(
            color: Colors.white38,
            fontSize: 26,
            fontWeight: FontWeight.w300,
          ),
        ),
      ),
    );
  }
}
