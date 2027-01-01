import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/batch.dart';
import '../providers/batch_provider.dart';
import '../theme.dart';

class BatchScreen extends StatelessWidget {
  const BatchScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<BatchProvider>();
    final batches = provider.batches;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Batch-logg'),
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => _showSettings(context),
            tooltip: 'Innstillinger',
          ),
        ],
      ),
      body: Column(
        children: [
          if (provider.loadDamaged)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'Noen batcher kunne ikke leses. En kopi av den opprinnelige '
                'loggen er tatt vare på.',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ),
          Expanded(
            child: batches.isEmpty
                ? _EmptyBatchState()
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: batches.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (ctx, i) => _BatchCard(batch: batches[i]),
                  ),
          ),
        ],
      ),
    );
  }

  void _showSettings(BuildContext context) {
    final provider = context.read<BatchProvider>();
    final ctrl =
        TextEditingController(text: provider.startNumber.toString());

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Text('Batch-innstillinger',
            style: TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Startnummer for nye batches',
              style: TextStyle(color: Colors.white54, fontSize: 13),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.number,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                hintText: '1',
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Avbryt',
                style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            onPressed: () {
              final n = int.tryParse(ctrl.text);
              if (n != null && n > 0) {
                provider.setStartNumber(n);
              }
              Navigator.pop(ctx);
            },
            child: const Text('Lagre'),
          ),
        ],
      ),
    );
  }
}

class _BatchCard extends StatelessWidget {
  final Batch batch;

  const _BatchCard({required this.batch});

  @override
  Widget build(BuildContext context) {
    final dateStr =
        '${batch.date.day.toString().padLeft(2, '0')}.${batch.date.month.toString().padLeft(2, '0')}.${batch.date.year}';

    return Dismissible(
      key: Key(batch.id),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) async {
        return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: AppTheme.surface,
            title: const Text('Slett batch',
                style: TextStyle(color: Colors.white)),
            content: Text(
              'Vil du slette "${batch.name}"?',
              style: const TextStyle(color: Colors.white70),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Avbryt',
                    style: TextStyle(color: Colors.white54)),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red[700]),
                child: const Text('Slett'),
              ),
            ],
          ),
        );
      },
      onDismissed: (_) =>
          context.read<BatchProvider>().deleteBatch(batch.id),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: Colors.red[900],
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Icon(Icons.delete_outline, color: Colors.white),
      ),
      child: Material(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _showDetail(context),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppTheme.amber.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '#${batch.number}',
                    style: const TextStyle(
                      color: AppTheme.amber,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        batch.name,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        batch.style.isNotEmpty
                            ? '${batch.style}  ·  $dateStr'
                            : dateStr,
                        style: const TextStyle(
                            color: Colors.white38, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${batch.abv.toStringAsFixed(2)} %',
                      style: const TextStyle(
                        color: AppTheme.amber,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'OG ${batch.og.toStringAsFixed(3)}',
                      style: const TextStyle(
                          color: Colors.white38, fontSize: 11),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showDetail(BuildContext context) {
    final nameCtrl = TextEditingController(text: batch.name);
    final notesCtrl = TextEditingController(text: batch.notes);
    final styleCtrl = TextEditingController(text: batch.style);
    final yeastCtrl = TextEditingController(text: batch.yeastStrain);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppTheme.amber.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Batch #${batch.number}',
                    style: const TextStyle(
                        color: AppTheme.amber,
                        fontWeight: FontWeight.bold,
                        fontSize: 12),
                  ),
                ),
                const Spacer(),
                Text(
                  '${batch.date.day.toString().padLeft(2, '0')}.${batch.date.month.toString().padLeft(2, '0')}.${batch.date.year}',
                  style: const TextStyle(
                      color: Colors.white38, fontSize: 12),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: nameCtrl,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold),
              decoration: const InputDecoration(
                labelText: 'Navn',
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
            ),
            const SizedBox(height: 16),
            // Tall-grid
            Row(
              children: [
                _DetailStat(
                    label: 'OG',
                    value: batch.og.toStringAsFixed(3)),
                _DetailStat(
                    label: 'FG',
                    value: batch.fg.toStringAsFixed(3)),
                _DetailStat(
                    label: 'ABV',
                    value: '${batch.abv.toStringAsFixed(2)} %',
                    highlight: true),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: styleCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                      labelText: 'Ølstil',
                      hintText: 'IPA, Stout, …',
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: yeastCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                      labelText: 'Gjær',
                      hintText: 'US-05, WY1056, …',
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: notesCtrl,
              style: const TextStyle(color: Colors.white),
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Notater',
                alignLabelWithHint: true,
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () {
                final updated = batch.copyWith(
                  name: nameCtrl.text.trim().isEmpty
                      ? batch.name
                      : nameCtrl.text.trim(),
                  notes: notesCtrl.text.trim(),
                  style: styleCtrl.text.trim(),
                  yeastStrain: yeastCtrl.text.trim(),
                );
                context.read<BatchProvider>().updateBatch(updated);
                Navigator.pop(ctx);
              },
              child: const Text('Lagre endringer'),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailStat extends StatelessWidget {
  final String label;
  final String value;
  final bool highlight;

  const _DetailStat(
      {required this.label,
      required this.value,
      this.highlight = false});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppTheme.surfaceVariant,
          borderRadius: BorderRadius.circular(12),
          border: highlight
              ? Border.all(
                  color: AppTheme.amber.withValues(alpha: 0.3))
              : null,
        ),
        child: Column(
          children: [
            Text(label,
                style: const TextStyle(
                    color: Colors.white38, fontSize: 11)),
            const SizedBox(height: 4),
            Text(value,
                style: TextStyle(
                    color: highlight ? AppTheme.amber : Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }
}

class _EmptyBatchState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.list_alt_outlined, size: 56, color: Colors.white12),
          SizedBox(height: 16),
          Text(
            'Ingen batches lagret ennå',
            style: TextStyle(color: Colors.white38, fontSize: 15),
          ),
          SizedBox(height: 8),
          Text(
            'Lagre fra ABV-kalkulatoren\nmed 💾-knappen',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white24, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
