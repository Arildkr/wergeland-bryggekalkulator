import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme.dart';

/// Lar brukeren skrive inn et tall. Gir null hvis det avbrytes.
/// Godtar både komma og punktum, og SG skrevet uten (1052 blir 1,052).
Future<double?> askNumber(
  BuildContext context, {
  required String label,
  required double value,
  required double min,
  required double max,
  required int decimals,
  String unit = '',
}) {
  return showDialog<double>(
    context: context,
    builder: (_) => _NumberDialog(
      label: label,
      value: value,
      min: min,
      max: max,
      decimals: decimals,
      unit: unit,
    ),
  );
}

class _NumberDialog extends StatefulWidget {
  final String label;
  final double value;
  final double min;
  final double max;
  final int decimals;
  final String unit;

  const _NumberDialog({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.decimals,
    required this.unit,
  });

  @override
  State<_NumberDialog> createState() => _NumberDialogState();
}

class _NumberDialogState extends State<_NumberDialog> {
  late final TextEditingController _ctrl;
  String? _error;

  String _format(double v) =>
      v.toStringAsFixed(widget.decimals).replaceAll('.', ',');

  @override
  void initState() {
    super.initState();
    final text = _format(widget.value);
    _ctrl = TextEditingController(text: text)
      ..selection = TextSelection(baseOffset: 0, extentOffset: text.length);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    var v = double.tryParse(_ctrl.text.trim().replaceAll(',', '.'));
    if (v != null && widget.decimals == 3 && v >= 900 && v < 2000) v /= 1000;
    if (v != null) v = double.parse(v.toStringAsFixed(widget.decimals));
    if (v == null || v < widget.min || v > widget.max) {
      setState(() => _error =
          'Skriv et tall fra ${_format(widget.min)} til ${_format(widget.max)}');
      return;
    }
    Navigator.pop(context, v);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppTheme.surface,
      title: Text(widget.label,
          style: const TextStyle(color: Colors.white, fontSize: 16)),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        style: const TextStyle(color: Colors.white, fontSize: 24),
        keyboardType: TextInputType.numberWithOptions(
            decimal: widget.decimals > 0, signed: widget.min < 0),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[-0-9.,]')),
        ],
        decoration: InputDecoration(
          suffixText: widget.unit,
          errorText: _error,
          errorMaxLines: 2,
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child:
              const Text('Avbryt', style: TextStyle(color: Colors.white54)),
        ),
        ElevatedButton(onPressed: _submit, child: const Text('OK')),
      ],
    );
  }
}
