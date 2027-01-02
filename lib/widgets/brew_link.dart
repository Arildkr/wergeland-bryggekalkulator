import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/batch.dart';
import '../providers/batch_provider.dart';
import '../theme.dart';

/// Kobler en kalkulator til et brygg: tallene hentes derfra, og lagres først når
/// brukeren ber om det. Uten brygg virker kalkulatoren som vanlig.
mixin BrewLinked<W extends StatefulWidget> on State<W> {
  String? _brewId;

  /// Det kalkulatoren ville lagret da den ble åpnet. Brukes til å se om
  /// brukeren har endret noe.
  String _opened = '';

  /// Brygget skjermen ble åpnet for. Null gir brygget som er i bruk.
  String? get requestedBrewId;

  /// Henter verdier fra brygget inn i feltene. Felter brygget mangler, står.
  void readBrew(Batch b);

  /// Gir brygget med verdiene fra feltene.
  Batch writeBrew(Batch b);

  Batch? get brew => context.read<BatchProvider>().byId(_brewId);

  @override
  void initState() {
    super.initState();
    final provider = context.read<BatchProvider>();
    final b = requestedBrewId == null
        ? provider.active
        : provider.byId(requestedBrewId);
    if (b == null) return;
    _brewId = b.id;
    readBrew(b);
    _opened = _values(b);
  }

  String _values(Batch b) => jsonEncode(writeBrew(b).toJson());

  bool get _dirty {
    final b = brew;
    return b != null && _values(b) != _opened;
  }

  bool get _stored {
    final b = brew;
    return b != null && _values(b) == jsonEncode(b.toJson());
  }

  /// Nullstiller til standardverdiene, eller til brygget når ett er koblet til.
  void resetValues(VoidCallback defaults) => setState(() {
        defaults();
        final b = brew;
        if (b != null) readBrew(b);
      });

  Future<void> _save() async {
    final id = _brewId;
    if (id == null) return;
    final saving = context.read<BatchProvider>().change(id, writeBrew);
    setState(() => _opened = _values(brew!));
    await saving;
  }

  Future<void> _askBeforeLeaving() async {
    final name = brew?.name ?? '';
    final save = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Text('Lagre endringene?',
            style: TextStyle(color: Colors.white)),
        content: Text('Du har endret tall som hører til «$name».',
            style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Ikke lagre',
                style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Lagre'),
          ),
        ],
      ),
    );
    if (save == null || !mounted) return;
    if (save) await _save();
    if (mounted) Navigator.pop(context);
  }

  /// Spør før skjermen lukkes med ulagrede endringer.
  Widget brewGuard(Widget child) => PopScope(
        canPop: !_dirty,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _askBeforeLeaving();
        },
        child: child,
      );

  /// Linjen nederst som viser hvilket brygg tallene hører til.
  Widget? brewBar() {
    final b = brew;
    if (b == null) return null;
    final stored = _stored;
    return Material(
      color: AppTheme.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
          child: Row(
            children: [
              const Icon(Icons.sports_bar_outlined,
                  color: AppTheme.amber, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(b.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.bold)),
                    Text(stored ? 'Lagret i brygget' : 'Ikke lagret ennå',
                        style: const TextStyle(
                            color: Colors.white54, fontSize: 12)),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Regn uten brygget',
                icon: const Icon(Icons.link_off,
                    color: Colors.white54, size: 20),
                onPressed: () => setState(() => _brewId = null),
              ),
              ElevatedButton(
                onPressed: stored ? null : _save,
                style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10)),
                child: const Text('Lagre'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
