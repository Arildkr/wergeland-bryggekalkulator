import 'package:flutter/material.dart';
import '../theme.dart';
import '../utils/calculations.dart';
import '../widgets/stepper_input.dart';

class SpiritScreen extends StatefulWidget {
  const SpiritScreen({super.key});

  @override
  State<SpiritScreen> createState() => _SpiritScreenState();
}

class _SpiritScreenState extends State<SpiritScreen> {
  double _spiritDl = 5.0;
  double _spiritAbv = 40.0;
  double _batchL = 20.0;
  double _beerAbv = 5.0;

  double get _newAbv => abvAfterSpirit(
        beerAbvPercent: _beerAbv,
        spiritLiters: _spiritDl / 10.0,
        spiritAbvPercent: _spiritAbv,
        batchLiters: _batchL,
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('ABV fra sprit'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => setState(() {
              _spiritDl = 5.0;
              _spiritAbv = 40.0;
              _batchL = 20.0;
              _beerAbv = 5.0;
            }),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            StepperInput(
              label: 'MENGDE SPRIT',
              value: _spiritDl,
              step: 1.0,
              min: 1.0,
              max: 50.0,
              unit: 'dl',
              decimals: 0,
              presets: const [2, 3, 5, 7, 10, 15, 20],
              onChanged: (v) => setState(() => _spiritDl = v),
            ),
            const SizedBox(height: 16),
            StepperInput(
              label: 'ALKOHOL % PÅ SPRITEN',
              value: _spiritAbv,
              step: 1.0,
              min: 1.0,
              max: 100.0,
              unit: '% ABV',
              decimals: 0,
              presets: const [38, 40, 45, 50, 60, 96],
              helperText: '(f.eks. 40 for vodka/whisky)',
              onChanged: (v) => setState(() => _spiritAbv = v),
            ),
            const SizedBox(height: 16),
            StepperInput(
              label: 'ALKOHOL % I ØLET',
              value: _beerAbv,
              step: 0.1,
              min: 0.0,
              max: 20.0,
              unit: '% ABV',
              decimals: 1,
              presets: const [4.5, 5, 6, 7, 8, 10],
              onChanged: (v) => setState(() => _beerAbv = v),
            ),
            const SizedBox(height: 16),
            StepperInput(
              label: 'BATCHVOLUM (før tilsetning)',
              value: _batchL,
              step: 1.0,
              min: 1.0,
              max: 200.0,
              unit: 'liter',
              decimals: 0,
              presets: const [20, 25, 30, 40, 50, 65, 100],
              onChanged: (v) => setState(() => _batchL = v),
            ),
            const SizedBox(height: 28),
            _SpiritResult(newAbv: _newAbv, change: _newAbv - _beerAbv),
          ],
        ),
      ),
    );
  }
}

class _SpiritResult extends StatelessWidget {
  final double newAbv;
  final double change;

  const _SpiritResult({required this.newAbv, required this.change});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFFCE93D8).withValues(alpha: 0.35),
          width: 1.5,
        ),
      ),
      child: Column(
        children: [
          const Text('NY ALKOHOLPROSENT',
              style: TextStyle(
                  color: Colors.white38, fontSize: 11, letterSpacing: 2)),
          const SizedBox(height: 12),
          Text(
            '${newAbv.toStringAsFixed(2)} %',
            style: const TextStyle(
                color: Color(0xFFCE93D8),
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
            child: Text(
              'Endring: ${change >= 0 ? '+' : '−'}'
              '${change.abs().toStringAsFixed(2)} prosentpoeng',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white54, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
