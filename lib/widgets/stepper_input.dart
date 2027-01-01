import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme.dart';
import 'number_dialog.dart';

/// Stepper-input med store +/− knapper, langt trykk for rask endring,
/// og valgfrie hurtigvalg-chips. Trykk på tallet for å skrive det inn.
class StepperInput extends StatefulWidget {
  final String label;
  final double value;
  final ValueChanged<double> onChanged;
  final double step;
  final double min;
  final double max;
  final String unit;
  final int decimals;
  final List<double>? presets;
  final String? helperText;

  const StepperInput({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    required this.step,
    required this.min,
    required this.max,
    required this.unit,
    this.decimals = 1,
    this.presets,
    this.helperText,
  });

  @override
  State<StepperInput> createState() => _StepperInputState();
}

class _StepperInputState extends State<StepperInput> {
  Timer? _timer;

  void _change(double delta) {
    final next = (widget.value + delta).clamp(widget.min, widget.max);
    final rounded = double.parse(next.toStringAsFixed(widget.decimals));
    if (rounded != widget.value) {
      HapticFeedback.selectionClick();
      widget.onChanged(rounded);
    }
  }

  Future<void> _type() async {
    final v = await askNumber(
      context,
      label: widget.label,
      value: widget.value,
      min: widget.min,
      max: widget.max,
      decimals: widget.decimals,
      unit: widget.unit,
    );
    if (v != null && mounted) widget.onChanged(v);
  }

  void _startRepeat(double delta) {
    _change(delta);
    _timer = Timer(const Duration(milliseconds: 400), () {
      _timer = Timer.periodic(const Duration(milliseconds: 80), (_) {
        _change(delta);
      });
    });
  }

  void _stopRepeat() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final display = widget.value.toStringAsFixed(widget.decimals);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceVariant,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                widget.label,
                style: const TextStyle(
                    color: Colors.white54,
                    fontSize: 12,
                    letterSpacing: 0.5),
              ),
              if (widget.helperText != null)
                Text(
                  widget.helperText!,
                  style: const TextStyle(
                      color: Colors.white24, fontSize: 11),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _StepBtn(
                icon: Icons.remove,
                onTap: () => _change(-widget.step),
                onLongPressStart: () => _startRepeat(-widget.step),
                onLongPressEnd: _stopRepeat,
              ),
              Expanded(
                child: Semantics(
                  button: true,
                  hint: 'Trykk for å skrive inn et tall',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _type,
                    child: Column(
                      children: [
                        Text(
                          display,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 38,
                            fontWeight: FontWeight.bold,
                            height: 1.0,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              widget.unit,
                              style: const TextStyle(
                                color: AppTheme.amber,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(width: 5),
                            const Icon(Icons.edit_outlined,
                                size: 12, color: Colors.white30),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              _StepBtn(
                icon: Icons.add,
                onTap: () => _change(widget.step),
                onLongPressStart: () => _startRepeat(widget.step),
                onLongPressEnd: _stopRepeat,
              ),
            ],
          ),
          if (widget.presets != null && widget.presets!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: widget.presets!.map((p) {
                final isSelected = (widget.value - p).abs() < 0.001;
                final label = p == p.truncateToDouble()
                    ? p.toInt().toString()
                    : p.toStringAsFixed(widget.decimals);
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    widget.onChanged(p);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 13, vertical: 6),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppTheme.amber
                          : AppTheme.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isSelected
                            ? AppTheme.amber
                            : Colors.white12,
                      ),
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        color: isSelected
                            ? Colors.black87
                            : Colors.white54,
                        fontSize: 12,
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }
}

class _StepBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final VoidCallback onLongPressStart;
  final VoidCallback onLongPressEnd;

  const _StepBtn({
    required this.icon,
    required this.onTap,
    required this.onLongPressStart,
    required this.onLongPressEnd,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      onLongPressStart: (_) => onLongPressStart(),
      onLongPressEnd: (_) => onLongPressEnd(),
      onLongPressCancel: onLongPressEnd,
      child: Container(
        width: 60,
        height: 60,
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white10),
        ),
        child: Icon(icon, color: AppTheme.amber, size: 30),
      ),
    );
  }
}
