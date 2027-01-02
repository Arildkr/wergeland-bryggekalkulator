import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/batch.dart';
import '../providers/batch_provider.dart';
import '../providers/settings_provider.dart';
import '../theme.dart';
import '../utils/calculations.dart';
import 'stepper_input.dart';

Future<T?> _sheet<T>(BuildContext context, Widget child) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
              20, 20, 20, 20 + MediaQuery.of(ctx).padding.bottom),
          child: child,
        ),
      ),
    );

/// Oppretter et nytt brygg. Gir null hvis det avbrytes.
Future<Batch?> showNewBrew(BuildContext context) =>
    _sheet<Batch>(context, const _NewBrew());

class _NewBrew extends StatefulWidget {
  const _NewBrew();

  @override
  State<_NewBrew> createState() => _NewBrewState();
}

class _NewBrewState extends State<_NewBrew> {
  final _name = TextEditingController();
  final _style = TextEditingController();
  double _volume = 20;
  double _og = 1.050;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _style.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_busy) return;
    _busy = true;
    final batch = await context.read<BatchProvider>().createBrew(
          name: _name.text.trim(),
          style: _style.text.trim(),
          volumeL: _volume,
          og: _og,
        );
    if (mounted) Navigator.pop(context, batch);
  }

  @override
  Widget build(BuildContext context) {
    final number = context.read<BatchProvider>().nextBatchNumber;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Nytt brygg',
            style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold)),
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.sentences,
          style: const TextStyle(color: Colors.white),
          decoration:
              InputDecoration(labelText: 'Navn', hintText: 'Brygg #$number'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _style,
          textCapitalization: TextCapitalization.sentences,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
              labelText: 'Ølstil', hintText: 'IPA, Stout, …'),
        ),
        const SizedBox(height: 16),
        StepperInput(
          label: 'VOLUM ETTER KOK',
          value: _volume,
          step: 1,
          min: 5,
          max: 200,
          unit: 'liter',
          decimals: 0,
          presets: const [20, 25, 30, 40, 50],
          onChanged: (v) => setState(() => _volume = v),
        ),
        const SizedBox(height: 12),
        StepperInput(
          label: 'PLANLAGT OG',
          value: _og,
          step: 0.001,
          min: 1.020,
          max: 1.120,
          unit: 'SG',
          decimals: 3,
          presets: const [1.040, 1.050, 1.060, 1.070],
          onChanged: (v) => setState(() => _og = v),
        ),
        const SizedBox(height: 20),
        ElevatedButton(
            onPressed: _create, child: const Text('Opprett brygg')),
      ],
    );
  }
}

/// Legger til eller endrer en gjæringsmåling i [batch].
Future<void> showReading(BuildContext context, Batch batch,
        [Reading? reading]) =>
    _sheet<void>(context, _ReadingForm(batch: batch, reading: reading));

class _ReadingForm extends StatefulWidget {
  final Batch batch;
  final Reading? reading;

  const _ReadingForm({required this.batch, this.reading});

  @override
  State<_ReadingForm> createState() => _ReadingFormState();
}

class _ReadingFormState extends State<_ReadingForm> {
  late final bool _isSG = context.read<SettingsProvider>().isSG;
  late double _value;
  late double _temp;
  late bool _withTemp;
  late DateTime _at;
  late final TextEditingController _note;
  bool _refractometer = false;

  @override
  void initState() {
    super.initState();
    final r = widget.reading;
    final before = widget.batch.readings;
    final sg = r?.sg ?? (before.isEmpty ? widget.batch.og : before.last.sg);
    _value = _isSG ? _round(sg, 3) : _round(sgToPlato(sg), 1);
    _value = _value.clamp(_min, _max);
    final lastTemp = before.isEmpty ? null : before.last.tempC;
    _temp = r?.tempC ?? lastTemp ?? widget.batch.fermentTempC ?? 20;
    _withTemp = r == null || r.tempC != null;
    _at = r?.at ?? DateTime.now();
    _note = TextEditingController(text: r?.note ?? '');
  }

  static double _round(double v, int d) => double.parse(v.toStringAsFixed(d));
  double get _min => _isSG ? 0.990 : 0;
  double get _max => _isSG ? 1.150 : 35;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  double get _sg {
    if (_refractometer) {
      final brix = _isSG ? sgToPlato(_value) : _value;
      return refractometerFGtoSG(sgToPlato(widget.batch.og), brix);
    }
    // Uendret måling skal ikke endre seg av avrundingen på skjermen
    final old = widget.reading?.sg;
    if (old != null &&
        _value == (_isSG ? _round(old, 3) : _round(sgToPlato(old), 1))) {
      return old;
    }
    return _isSG ? _value : platoToSG(_value);
  }

  Future<void> _pickTime() async {
    final now = DateTime.now();
    final first = DateTime(2000);
    final day = await showDatePicker(
      context: context,
      initialDate: _at.isAfter(now) ? now : _at,
      firstDate: first,
      lastDate: now,
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(_at));
    if (time == null || !mounted) return;
    final at =
        DateTime(day.year, day.month, day.day, time.hour, time.minute);
    setState(() => _at = at.isAfter(now) ? now : at);
  }

  void _store() {
    final reading = Reading(
      id: widget.reading?.id ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      at: _at,
      sg: _sg,
      tempC: _withTemp ? _temp : null,
      note: _note.text.trim(),
    );
    context.read<BatchProvider>().change(
        widget.batch.id,
        (b) => b.withReadings(
            [...b.readings.where((r) => r.id != reading.id), reading]));
    Navigator.pop(context);
  }

  void _delete() {
    context.read<BatchProvider>().change(
        widget.batch.id,
        (b) => b.withReadings(
            [...b.readings.where((r) => r.id != widget.reading!.id)]));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final time =
        '${formatDate(_at)} kl. ${_at.hour.toString().padLeft(2, '0')}:${_at.minute.toString().padLeft(2, '0')}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                  widget.reading == null ? 'Ny måling' : 'Endre måling',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold)),
            ),
            if (widget.reading != null)
              IconButton(
                tooltip: 'Slett målingen',
                icon: const Icon(Icons.delete_outline, color: Colors.white54),
                onPressed: _delete,
              ),
          ],
        ),
        const SizedBox(height: 12),
        StepperInput(
          label: _refractometer ? 'AVLEST PÅ REFRAKTOMETER' : 'MÅLT VERDI',
          value: _value,
          step: _isSG ? 0.001 : 0.1,
          min: _min,
          max: _max,
          unit: _isSG ? 'SG' : '°P',
          decimals: _isSG ? 3 : 1,
          onChanged: (v) => setState(() => _value = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Målt med refraktometer',
              style: TextStyle(color: Colors.white70, fontSize: 14)),
          subtitle: _refractometer
              ? Text('Korrigert for alkohol: ${_sg.toStringAsFixed(3)} SG',
                  style: const TextStyle(color: AppTheme.amber, fontSize: 12))
              : null,
          activeThumbColor: AppTheme.amber,
          value: _refractometer,
          onChanged: (v) => setState(() => _refractometer = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Ta med temperatur',
              style: TextStyle(color: Colors.white70, fontSize: 14)),
          activeThumbColor: AppTheme.amber,
          value: _withTemp,
          onChanged: (v) => setState(() => _withTemp = v),
        ),
        if (_withTemp)
          StepperInput(
            label: 'TEMPERATUR',
            value: _temp,
            step: 0.5,
            min: -2,
            max: 45,
            unit: '°C',
            decimals: 1,
            onChanged: (v) => setState(() => _temp = v),
          ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.schedule, color: Colors.white54),
          title: Text(time,
              style: const TextStyle(color: Colors.white70, fontSize: 14)),
          trailing: const Icon(Icons.edit_outlined,
              size: 16, color: Colors.white54),
          onTap: _pickTime,
        ),
        TextField(
          controller: _note,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
              labelText: 'Merknad (valgfritt)',
              hintText: 'Tørrhumlet, hevet temperaturen, …'),
        ),
        const SizedBox(height: 16),
        ElevatedButton(onPressed: _store, child: const Text('Lagre måling')),
      ],
    );
  }
}
