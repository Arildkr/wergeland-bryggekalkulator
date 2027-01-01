import 'package:flutter/material.dart';
import '../theme.dart';
import '../utils/calculations.dart';
import '../widgets/stepper_input.dart';

class SugarScreen extends StatefulWidget {
  const SugarScreen({super.key});

  @override
  State<SugarScreen> createState() => _SugarScreenState();
}

class _SugarScreenState extends State<SugarScreen> {
  String _sugarType = 'sucrose';
  double _batchL = 20.0;
  double _sugarG = 500.0;

  double get _abvIncrease => abvFromSugar(
        sugarType: _sugarType,
        batchLiters: _batchL,
        sugarGrams: _sugarG,
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('ABV fra sukker'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => setState(() {
              _batchL = 20.0;
              _sugarG = 500.0;
              _sugarType = 'sucrose';
            }),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SugarTypeToggle(
              selected: _sugarType,
              onChanged: (v) => setState(() => _sugarType = v),
            ),
            const SizedBox(height: 16),
            StepperInput(
              label: 'BATCHSTØRRELSE',
              value: _batchL,
              step: 1.0,
              min: 1.0,
              max: 200.0,
              unit: 'liter',
              decimals: 0,
              presets: const [20, 25, 30, 40, 50, 65, 100],
              onChanged: (v) => setState(() => _batchL = v),
            ),
            const SizedBox(height: 16),
            StepperInput(
              label: 'SUKKERMENGDE',
              value: _sugarG,
              step: 50.0,
              min: 50.0,
              max: 5000.0,
              unit: 'gram',
              decimals: 0,
              presets: const [100, 200, 300, 500, 750, 1000],
              onChanged: (v) => setState(() => _sugarG = v),
            ),
            const SizedBox(height: 28),
            _SugarResult(
              abvIncrease: _abvIncrease,
              sugarType: _sugarType,
            ),
          ],
        ),
      ),
    );
  }
}

class _SugarTypeToggle extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onChanged;

  const _SugarTypeToggle(
      {required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surfaceVariant,
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          _Btn(
            label: 'Sukrose',
            sublabel: 'vanlig sukker',
            selected: selected == 'sucrose',
            onTap: () => onChanged('sucrose'),
          ),
          _Btn(
            label: 'Dextrose',
            sublabel: 'glukose',
            selected: selected == 'dextrose',
            onTap: () => onChanged('dextrose'),
          ),
        ],
      ),
    );
  }
}

class _Btn extends StatelessWidget {
  final String label;
  final String sublabel;
  final bool selected;
  final VoidCallback onTap;

  const _Btn(
      {required this.label,
      required this.sublabel,
      required this.selected,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? AppTheme.amber : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          alignment: Alignment.center,
          child: Column(
            children: [
              Text(label,
                  style: TextStyle(
                      color: selected ? Colors.black87 : Colors.white60,
                      fontWeight: FontWeight.bold,
                      fontSize: 13)),
              Text(sublabel,
                  style: TextStyle(
                      color: selected ? Colors.black54 : Colors.white30,
                      fontSize: 11)),
            ],
          ),
        ),
      ),
    );
  }
}

class _SugarResult extends StatelessWidget {
  final double abvIncrease;
  final String sugarType;

  const _SugarResult(
      {required this.abvIncrease, required this.sugarType});

  @override
  Widget build(BuildContext context) {
    final yieldPct = sugarType == 'dextrose' ? '56 %' : '61 %';
    final typeName = sugarType == 'dextrose' ? 'Dextrose' : 'Sukrose';
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFFFFB74D).withValues(alpha: 0.35),
          width: 1.5,
        ),
      ),
      child: Column(
        children: [
          const Text('ABV-ØKNING',
              style: TextStyle(
                  color: Colors.white38, fontSize: 11, letterSpacing: 2)),
          const SizedBox(height: 12),
          Text(
            '+${abvIncrease.toStringAsFixed(2)} %',
            style: const TextStyle(
                color: Color(0xFFFFB74D),
                fontSize: 56,
                fontWeight: FontWeight.bold,
                height: 1),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.surfaceVariant,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.info_outline,
                    size: 14, color: Colors.white30),
                const SizedBox(width: 6),
                Text(
                  '$typeName har $yieldPct alkoholutbytte',
                  style: const TextStyle(
                      color: Colors.white38, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
