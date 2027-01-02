import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../models/backup.dart';
import '../models/batch.dart';
import '../providers/batch_provider.dart';
import '../services/backup_files.dart';
import '../theme.dart';
import '../widgets/brew_sheets.dart';
import 'brew_screen.dart';

class BatchScreen extends StatelessWidget {
  const BatchScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<BatchProvider>();
    final batches = provider.batches;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Brygglogg'),
        automaticallyImplyLeading: false,
        actions: [
          PopupMenuButton<VoidCallback>(
            tooltip: 'Flere valg',
            color: AppTheme.surfaceVariant,
            onSelected: (run) => run(),
            itemBuilder: (_) => [
              PopupMenuItem(
                  value: () => _backUp(context),
                  enabled: batches.isNotEmpty,
                  child: const Text('Lagre sikkerhetskopi')),
              PopupMenuItem(
                  value: () => _restore(context),
                  child: const Text('Hent fra sikkerhetskopi')),
              PopupMenuItem(
                  value: () => _showSettings(context),
                  child: const Text('Startnummer')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppTheme.amber,
        foregroundColor: Colors.black87,
        onPressed: () => newBrew(context),
        icon: const Icon(Icons.add),
        label: const Text('Nytt brygg'),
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
                'Noen brygg kunne ikke leses. En kopi av den opprinnelige '
                'loggen er tatt vare på.',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ),
          Expanded(
            child: batches.isEmpty
                ? const _EmptyBatchState()
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                    itemCount: batches.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (ctx, i) => _BatchCard(
                        batch: batches[i],
                        inUse: batches[i].id == provider.active?.id),
                  ),
          ),
        ],
      ),
    );
  }

  // ── Sikkerhetskopi ─────────────────────────────────────────────────────────

  Future<void> _backUp(BuildContext context) async {
    final provider = context.read<BatchProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final day = DateTime.now().toIso8601String().substring(0, 10);
    try {
      final saved = await BackupFiles.save(
          'brygglogg-$day.json', await provider.exportBackup());
      if (saved) {
        _say(messenger, 'Sikkerhetskopien er lagret.');
      }
    } on PlatformException catch (_) {
      _say(messenger, 'Filen kunne ikke lagres. Prøv et annet sted.');
    }
  }

  Future<void> _restore(BuildContext context) async {
    final provider = context.read<BatchProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final Backup backup;
    try {
      final text = await BackupFiles.open();
      if (text == null) return;
      backup = Backup.decode(text);
    } on FormatException catch (e) {
      return _say(messenger, e.message);
    } on PlatformException catch (_) {
      return _say(messenger, 'Filen kunne ikke åpnes.');
    }
    final diff = provider.compare(backup);
    final added = diff.added.length, changed = diff.changed.length;
    if (added + changed == 0) {
      return _say(
          messenger,
          backup.unreadable > 0
              ? '${_brews(backup.unreadable)} i filen kunne ikke leses. '
                  'Resten ligger alt i loggen.'
              : 'Alt i kopien ligger alt i loggen.');
    }
    if (!context.mounted) return;

    final replace = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Text('Hent fra sikkerhetskopi',
            style: TextStyle(color: Colors.white)),
        content: Text(
          [
            if (added > 0) '${_brews(added)} mangler i loggen og legges til.',
            if (changed > 0)
              '${_brews(changed)} finnes i loggen, men er annerledes i kopien. '
                  'Velg om du vil beholde dine eller bruke kopien.',
            if (backup.unreadable > 0)
              '${_brews(backup.unreadable)} i filen kunne ikke leses.',
            'Ingen brygg slettes.',
          ].join('\n\n'),
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child:
                const Text('Avbryt', style: TextStyle(color: Colors.white54)),
          ),
          if (changed > 0)
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Bruk kopien'),
            ),
          if (added > 0)
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(changed > 0 ? 'Behold mine' : 'Legg til'),
            ),
        ],
      ),
    );
    if (replace == null) return;
    await provider.restore(backup, replaceChanged: replace);
    _say(messenger,
        '${_brews(replace ? added + changed : added)} er hentet fra kopien.');
  }

  static String _brews(int n) => n == 1 ? 'Ett brygg' : '$n brygg';

  static void _say(ScaffoldMessengerState messenger, String text) =>
      messenger
        ..removeCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(text, style: const TextStyle(color: Colors.white)),
          backgroundColor: AppTheme.surfaceVariant,
          behavior: SnackBarBehavior.floating,
        ));

  void _showSettings(BuildContext context) {
    final provider = context.read<BatchProvider>();
    final ctrl =
        TextEditingController(text: provider.startNumber.toString());

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Text('Startnummer',
            style: TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Nummeret på det første brygget i en tom logg',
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

/// Oppretter et brygg og åpner det.
Future<void> newBrew(BuildContext context) async {
  final b = await showNewBrew(context);
  if (b != null && context.mounted) openBrew(context, b.id);
}

void openBrew(BuildContext context, String id) => Navigator.push(
    context, MaterialPageRoute(builder: (_) => BrewScreen(brewId: id)));

class _BatchCard extends StatelessWidget {
  final Batch batch;
  final bool inUse;

  const _BatchCard({required this.batch, required this.inUse});

  @override
  Widget build(BuildContext context) {
    final abv = batch.abv;
    return Dismissible(
      key: Key(batch.id),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) => confirmDelete(context, batch),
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
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
              color: inUse
                  ? AppTheme.amber.withValues(alpha: 0.5)
                  : Colors.transparent),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => openBrew(context, batch.id),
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
                        [
                          if (batch.style.isNotEmpty) batch.style,
                          formatDate(batch.brewedAt ?? batch.date),
                          if (inUse) 'i bruk nå',
                        ].join('  ·  '),
                        style: const TextStyle(
                            color: Colors.white54, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      abv == null
                          ? phaseName(batch)
                          : '${abv.toStringAsFixed(2)} %',
                      style: TextStyle(
                        color: AppTheme.amber,
                        fontSize: abv == null ? 14 : 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'OG ${batch.og.toStringAsFixed(3)}',
                      style: const TextStyle(
                          color: Colors.white54, fontSize: 11),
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
}

class _EmptyBatchState extends StatelessWidget {
  const _EmptyBatchState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.list_alt_outlined, size: 56, color: Colors.white24),
            SizedBox(height: 16),
            Text(
              'Ingen brygg ennå',
              style: TextStyle(color: Colors.white70, fontSize: 15),
            ),
            SizedBox(height: 8),
            Text(
              'Lag et brygg, så følger tallene med gjennom kalkulatorene, '
              'timeren og gjæringen.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white54, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}
