import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/batch.dart';
import '../providers/batch_provider.dart';
import '../providers/settings_provider.dart';
import '../theme.dart';
import '../utils/calculations.dart';
import '../widgets/brew_sheets.dart';
import '../widgets/ferment_chart.dart';
import '../widgets/number_dialog.dart';
import '../widgets/shell_tab.dart';
import 'abv_screen.dart';
import 'carbonation_screen.dart';
import 'ibu_screen.dart';
import 'pitch_screen.dart';
import 'water_salt_screen.dart';
import 'water_screen.dart';

String phaseName(Batch b) => switch (b.phase) {
      BatchPhase.planned => 'Planlagt',
      BatchPhase.fermenting => 'Gjærer',
      BatchPhase.done => 'Ferdig gjæret',
    };

/// Alt om ett brygg: tall, bryggedag, gjæring og notater.
class BrewScreen extends StatefulWidget {
  final String brewId;

  const BrewScreen({super.key, required this.brewId});

  @override
  State<BrewScreen> createState() => _BrewScreenState();
}

class _BrewScreenState extends State<BrewScreen> {
  late final _provider = context.read<BatchProvider>();
  late final TextEditingController _name, _style, _yeast, _notes;

  @override
  void initState() {
    super.initState();
    final b = _provider.byId(widget.brewId);
    _name = TextEditingController(text: b?.name);
    _style = TextEditingController(text: b?.style);
    _yeast = TextEditingController(text: b?.yeastStrain);
    _notes = TextEditingController(text: b?.notes);
  }

  @override
  void dispose() {
    for (final c in [_name, _style, _yeast, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  void _change(Batch Function(Batch) edit) =>
      _provider.change(widget.brewId, edit);

  void _open(Widget screen) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

  Future<void> _editOg(Batch b) async {
    final v = await askNumber(context,
        label: 'OG (før gjæring)',
        value: b.og,
        min: 1.000,
        max: 1.200,
        decimals: 3,
        unit: 'SG');
    if (v != null) _change((b) => b.withGravity(og: v, fg: b.fg));
  }

  Future<void> _editFg(Batch b) async {
    final v = await askNumber(context,
        label: 'FG (etter gjæring)',
        value: b.fg ?? (b.readings.isEmpty ? 1.010 : b.readings.last.sg),
        min: 0.990,
        max: 1.150,
        decimals: 3,
        unit: 'SG');
    if (v != null) _change((b) => b.withGravity(og: b.og, fg: v));
  }

  Future<void> _pickBrewDay(Batch b) async {
    final now = DateTime.now();
    final old = b.brewedAt ?? now;
    final day = await showDatePicker(
      context: context,
      initialDate: old.isAfter(now) ? now : old,
      firstDate: DateTime(2000),
      lastDate: now,
    );
    if (day == null) return;
    _change((b) => b.copyWith(
        brewedAt:
            DateTime(day.year, day.month, day.day, old.hour, old.minute)));
  }

  Future<void> _delete(Batch b) async {
    final ok = await confirmDelete(context, b);
    if (!ok || !mounted) return;
    Navigator.pop(context);
    await _provider.deleteBatch(b.id);
  }

  void _toTimer(Batch b) {
    _provider.setActive(b.id);
    shellTab.value = 1;
    Navigator.popUntil(context, (r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<BatchProvider>();
    final b = provider.byId(widget.brewId);
    if (b == null) return const Scaffold();
    final inUse = provider.active?.id == b.id;

    return Scaffold(
      appBar: AppBar(
        title: Text('Brygg #${b.number}'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Flere valg',
            color: AppTheme.surfaceVariant,
            onSelected: (v) => v == 'delete'
                ? _delete(b)
                : _change((b) => b.withGravity(og: b.og, fg: null)),
            itemBuilder: (_) => [
              if (b.fg != null)
                const PopupMenuItem(
                    value: 'reopen', child: Text('Fjern FG (gjærer ennå)')),
              const PopupMenuItem(
                  value: 'delete', child: Text('Slett brygget')),
            ],
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _name,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold),
              decoration: const InputDecoration(labelText: 'Navn'),
              onChanged: (v) {
                if (v.trim().isNotEmpty) {
                  _change((b) => b.copyWith(name: v.trim()));
                }
              },
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                _Stat(
                    label: 'OG',
                    value: b.og.toStringAsFixed(3),
                    onTap: () => _editOg(b)),
                const SizedBox(width: 8),
                _Stat(
                    label: 'FG',
                    value: b.fg?.toStringAsFixed(3) ?? '–',
                    onTap: () => _editFg(b)),
                const SizedBox(width: 8),
                _Stat(
                    label: 'ABV',
                    value: b.abv == null
                        ? '–'
                        : '${b.abv!.toStringAsFixed(2)} %',
                    highlight: true),
              ],
            ),
            const SizedBox(height: 6),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              leading: const Icon(Icons.event_outlined, color: Colors.white54),
              title: Text(
                  b.brewedAt == null
                      ? 'Bryggedag ikke satt'
                      : 'Brygget ${formatDate(b.brewedAt!)}',
                  style: const TextStyle(color: Colors.white70, fontSize: 14)),
              subtitle: Text(phaseName(b),
                  style: const TextStyle(color: Colors.white54, fontSize: 12)),
              trailing: const Icon(Icons.edit_outlined,
                  size: 16, color: Colors.white54),
              onTap: () => _pickBrewDay(b),
            ),
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              title: const Text('Bruk i kalkulatorene og timeren',
                  style: TextStyle(color: Colors.white70, fontSize: 14)),
              activeThumbColor: AppTheme.amber,
              value: inUse,
              onChanged: (v) => provider.setActive(v ? b.id : null),
            ),
            const _Heading('BRYGGEDAG'),
            _BrewDay(batch: b, open: _open),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: () => _toTimer(b),
              icon: const Icon(Icons.timer_outlined),
              label: const Text('Til bryggedagstimeren'),
            ),
            const _Heading('GJÆRING'),
            _Fermentation(
              batch: b,
              onUseAsFg: () => _change(
                  (b) => b.withGravity(og: b.og, fg: b.readings.last.sg)),
            ),
            const _Heading('NOTATER'),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _style,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                        labelText: 'Ølstil', hintText: 'IPA, Stout, …'),
                    onChanged: (v) =>
                        _change((b) => b.copyWith(style: v.trim())),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _yeast,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                        labelText: 'Gjær', hintText: 'US-05, WY1056, …'),
                    onChanged: (v) =>
                        _change((b) => b.copyWith(yeastStrain: v.trim())),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notes,
              style: const TextStyle(color: Colors.white),
              minLines: 3,
              maxLines: null,
              decoration: const InputDecoration(
                  labelText: 'Notater', alignLabelWithHint: true),
              onChanged: (v) => _change((b) => b.copyWith(notes: v.trim())),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

/// Spør før et brygg slettes.
Future<bool> confirmDelete(BuildContext context, Batch b) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title:
            const Text('Slett brygg', style: TextStyle(color: Colors.white)),
        content: Text('Vil du slette «${b.name}»?',
            style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child:
                const Text('Avbryt', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red[700],
                foregroundColor: Colors.white),
            child: const Text('Slett'),
          ),
        ],
      ),
    ) ??
    false;

class _Heading extends StatelessWidget {
  final String text;

  const _Heading(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 26, bottom: 10),
        child: Text(text,
            style: const TextStyle(
                color: Colors.white54,
                fontSize: 11,
                letterSpacing: 1.5,
                fontWeight: FontWeight.w600)),
      );
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  final bool highlight;
  final VoidCallback? onTap;

  const _Stat(
      {required this.label,
      required this.value,
      this.highlight = false,
      this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: AppTheme.surfaceVariant,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: highlight
                      ? AppTheme.amber.withValues(alpha: 0.3)
                      : Colors.transparent),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(label,
                        style: const TextStyle(
                            color: Colors.white54, fontSize: 11)),
                    if (onTap != null) ...[
                      const SizedBox(width: 4),
                      const Icon(Icons.edit_outlined,
                          size: 11, color: Colors.white54),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                FittedBox(
                  child: Text(value,
                      style: TextStyle(
                          color: highlight ? AppTheme.amber : Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Bryggedag ─────────────────────────────────────────────────────────────────

class _BrewDay extends StatelessWidget {
  final Batch batch;
  final void Function(Widget) open;

  const _BrewDay({required this.batch, required this.open});

  @override
  Widget build(BuildContext context) {
    final b = batch;
    final volume = b.volumeL;
    final water = b.water;
    final ibu = b.ibu;
    final rate = PitchScreen.rates[b.yeastType];
    final co2 = b.co2Volumes;
    final hopCount =
        b.hops.length + (b.useWhirlpool ? b.whirlpoolHops.length : 0);

    return Material(
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          _Row(
            icon: Icons.water_drop_outlined,
            title: 'Meskevann og skyllevann',
            value: water == null
                ? null
                : '${formatNumber(water.mash)} L meskevann · '
                    '${formatNumber(water.sparge)} L skyllevann',
            onTap: () => open(WaterScreen(brewId: b.id)),
          ),
          _Row(
            icon: Icons.science_outlined,
            title: 'Vannjustering',
            value: b.waterStyle == null ? null : 'Profil: ${b.waterStyle}',
            onTap: () => open(WaterSaltScreen(brewId: b.id)),
          ),
          _Row(
            icon: Icons.grass_outlined,
            title: 'Humle',
            value: ibu == null
                ? null
                : '${ibu.toStringAsFixed(0)} IBU · '
                    '$hopCount ${hopCount == 1 ? 'tilsetning' : 'tilsetninger'}',
            onTap: () => open(IbuScreen(brewId: b.id)),
          ),
          _Row(
            icon: Icons.bubble_chart_outlined,
            title: 'Gjærmengde',
            value: rate == null || volume == null
                ? null
                : '${PitchScreen.labels[b.yeastType]} · '
                    '${pitchCellsBillions(b.og, volume, pitchRate: rate).toStringAsFixed(0)} milliarder celler',
            onTap: () => open(PitchScreen(brewId: b.id)),
          ),
          _Row(
            icon: Icons.sports_bar_outlined,
            title: 'Karbonering',
            value: co2 == null || volume == null
                ? null
                : 'Fat: ${timedCarbBar(b.kegTempC ?? 4, co2, b.kegDays ?? 14).toStringAsFixed(2).replaceAll('.', ',')} bar · '
                    'Flaske: ${primingSucroseGrams(targetVolumes: co2, fermentTempC: b.fermentTempC ?? 20, batchLiters: volume).toStringAsFixed(0)} g sukker',
            onTap: () => open(CarbonationScreen(brewId: b.id)),
          ),
          _Row(
            icon: Icons.percent,
            title: 'Alkohol',
            value: b.abv == null
                ? null
                : '${b.abv!.toStringAsFixed(2)} % · '
                    '${caloriesPer100ml(b.og, b.fg!).toStringAsFixed(0)} kcal per 100 ml',
            onTap: () => open(AbvScreen(brewId: b.id)),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? value;
  final VoidCallback onTap;

  const _Row(
      {required this.icon,
      required this.title,
      required this.value,
      required this.onTap});

  @override
  Widget build(BuildContext context) => ListTile(
        leading: Icon(icon,
            color: value == null ? Colors.white38 : AppTheme.amber, size: 22),
        title: Text(title,
            style: const TextStyle(color: Colors.white, fontSize: 15)),
        subtitle: Text(value ?? 'Ikke regnet ut ennå',
            style: TextStyle(
                color: value == null ? Colors.white54 : Colors.white70,
                fontSize: 13)),
        trailing: const Icon(Icons.chevron_right, color: Colors.white38),
        onTap: onTap,
      );
}

// ── Gjæring ───────────────────────────────────────────────────────────────────

class _Fermentation extends StatelessWidget {
  final Batch batch;
  final VoidCallback onUseAsFg;

  const _Fermentation({required this.batch, required this.onUseAsFg});

  @override
  Widget build(BuildContext context) {
    final b = batch;
    final readings = b.readings;
    final isSG = context.watch<SettingsProvider>().isSG;
    String show(double sg) => isSG
        ? sg.toStringAsFixed(3)
        : '${sgToPlato(sg).toStringAsFixed(1)} °P';

    final start = b.brewedAt;
    final gravity = <ChartPoint>[
      if (start != null &&
          readings.isNotEmpty &&
          start.isBefore(readings.first.at))
        (at: start, value: b.og),
      for (final r in readings) (at: r.at, value: r.sg),
    ];
    final temps = <ChartPoint>[
      for (final r in readings)
        if (r.tempC != null) (at: r.at, value: r.tempC!),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (readings.isEmpty)
          const Text(
            'Mål SG noen ganger underveis, så får du en kurve og beskjed når '
            'gjæringen ser ferdig ut.',
            style: TextStyle(color: Colors.white70, fontSize: 13),
          )
        else ...[
          _status(b),
          const SizedBox(height: 12),
          if (gravity.length > 1)
            Container(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  FermentChart(
                    title: isSG ? 'SG' : 'Plato',
                    points: gravity,
                    color: AppTheme.amber,
                    format: show,
                    minSpan: 0.010,
                  ),
                  if (temps.length > 1) ...[
                    const SizedBox(height: 14),
                    FermentChart(
                      title: 'Temperatur',
                      points: temps,
                      color: const Color(0xFF4FC3F7),
                      format: (v) => '${formatNumber(v)} °C',
                      minSpan: 4,
                    ),
                  ],
                ],
              ),
            ),
          for (final r in readings.reversed)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              title: Text(
                  [
                    show(r.sg),
                    if (r.tempC != null) '${formatNumber(r.tempC!)} °C',
                  ].join(' · '),
                  style: const TextStyle(color: Colors.white, fontSize: 15)),
              subtitle: Text(
                  r.note.isEmpty
                      ? formatDate(r.at)
                      : '${formatDate(r.at)} · ${r.note}',
                  style:
                      const TextStyle(color: Colors.white54, fontSize: 12)),
              trailing: const Icon(Icons.edit_outlined,
                  size: 16, color: Colors.white54),
              onTap: () => showReading(context, b, r),
            ),
        ],
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => showReading(context, b),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppTheme.amber,
            side: BorderSide(color: AppTheme.amber.withValues(alpha: 0.4)),
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
          icon: const Icon(Icons.add),
          label: const Text('Ny måling'),
        ),
      ],
    );
  }

  Widget _status(Batch b) {
    final last = b.readings.last.sg;
    final done = b.og > last ? apparentAttenuation(b.og, last) : 0.0;
    final days = b.stableFor.inDays;
    final (icon, color, text) = switch (b.fermentState) {
      _ when b.fg != null => (
          Icons.check_circle_outline,
          const Color(0xFF81C784),
          'Gjæringen er avsluttet.'
        ),
      FermentState.finished => (
          Icons.check_circle_outline,
          const Color(0xFF81C784),
          'Gjæringen ser ferdig ut. SG har stått stille i $days dager, og '
              '${done.toStringAsFixed(0)} % er gjæret ut.'
        ),
      FermentState.stalled => (
          Icons.warning_amber,
          Colors.orange,
          'SG har stått stille i $days dager, men bare '
              '${done.toStringAsFixed(0)} % er gjæret ut. Gjæringen kan ha '
              'stoppet opp. Vent med å tappe på flaske.'
        ),
      FermentState.active => (
          Icons.hourglass_bottom,
          Colors.white70,
          '${done.toStringAsFixed(0)} % er gjæret ut. Vent til SG har stått '
              'stille i minst to dager før du tapper.'
        ),
      FermentState.unknown => (
          Icons.hourglass_bottom,
          Colors.white70,
          '${done.toStringAsFixed(0)} % er gjæret ut. Ta en måling til om et '
              'par dager.'
        ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 10),
            Expanded(
                child: Text(text,
                    style:
                        const TextStyle(color: Colors.white, fontSize: 14))),
          ],
        ),
        if (b.fg == null && b.fermentState == FermentState.finished) ...[
          const SizedBox(height: 10),
          ElevatedButton(
            onPressed: onUseAsFg,
            child: Text('Bruk ${last.toStringAsFixed(3)} som FG'),
          ),
        ],
      ],
    );
  }
}
