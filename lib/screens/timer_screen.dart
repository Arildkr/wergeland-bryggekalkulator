import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/batch.dart';
import '../models/brew_session.dart';
import '../providers/batch_provider.dart';
import '../providers/mqtt_provider.dart';
import '../services/brew_notifications.dart';
import '../theme.dart';
import 'mqtt_settings_screen.dart';

// ── Skjerm ────────────────────────────────────────────────────────────────────

class TimerScreen extends StatefulWidget {
  /// Klokka. Byttes ut i tester.
  final DateTime Function() now;

  const TimerScreen({super.key, this.now = DateTime.now});

  @override
  State<TimerScreen> createState() => _TimerScreenState();
}

class _TimerScreenState extends State<TimerScreen> with WidgetsBindingObserver {
  static const _storageKey = 'brew_session';
  static const _whirlpoolStartedId = 3;

  final _notifications = BrewNotifications.instance;
  final _batchNameCtrl = TextEditingController();
  late final _brews = context.read<BatchProvider>();

  BrewSession _session = BrewSession();
  bool _loaded = false;
  Timer? _ticker;

  /// Antas true til Android har svart, så hintet ikke blinker ved oppstart.
  bool _exactAllowed = true;

  /// Teller opp for hver oppdatering av varsellinjen, så en gammel som venter
  /// på nettet, ikke skjuler en ny.
  int _ongoingSync = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _brews.addListener(_syncBrew);
    _restore();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _brews.removeListener(_syncBrew);
    _ticker?.cancel();
    _batchNameCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    context.read<MqttProvider>().retryNow();
    if (!_loaded) return;
    _tick();
    _refreshExactPermission();
  }

  // ── Avledede verdier ───────────────────────────────────────────────────────

  BrewPhase get _phase => _session.phase;
  int get _boilMinutes => _session.boilMinutes;
  int get _wpMinutes => _session.whirlpoolMinutes;
  bool get _useWhirlpool => _session.useWhirlpool;
  List<TimerEvent> get _events => _session.events;

  int get _elapsedSeconds => _session.boilElapsedSeconds(widget.now());
  int get _wpElapsedSeconds => _session.whirlpoolElapsedSeconds(widget.now());
  int get _elapsedMinutes => _elapsedSeconds ~/ 60;

  // ── Lagring ────────────────────────────────────────────────────────────────

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _session = BrewSession.fromJson(prefs.getString(_storageKey));
      _batchNameCtrl.text = _session.batchName;
      _loaded = true;
    });
    _syncBrew();
    _tick();
    // Android sletter planlagte varsler hvis appen tvangsstoppes
    if (_session.running) {
      _syncNotifications();
    } else {
      _syncOngoing();
    }
    _syncTicker();
    _refreshExactPermission();
  }

  Future<void> _save() async {
    final json = _session.toJson();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storageKey, json);
  }

  /// Endrer økta, lagrer og oppdaterer skjermen.
  void _update(VoidCallback change) {
    setState(change);
    _save();
  }

  // ── Brygget som er i bruk ──────────────────────────────────────────────────

  /// Holder timeren i takt med brygget til koket starter. Tilsetninger brukeren
  /// selv har endret, røres ikke.
  void _syncBrew() {
    if (!mounted || !_loaded || _phase != BrewPhase.setup) return;
    final b = _brews.active;
    if (_session.customEvents) {
      setState(() {}); // knappen for å hente humle kan ha blitt aktuell
    } else if (b != null) {
      if (_session.brewKey != BrewSession.keyFor(b)) _useBrew(b);
    } else if (_session.brewId != null) {
      _update(_session.reset);
      _batchNameCtrl.clear();
    }
  }

  void _useBrew(Batch b) {
    _update(() => _session.useBrew(b));
    _batchNameCtrl.text = b.name;
  }

  // ── Klokke og varsler ──────────────────────────────────────────────────────

  void _syncTicker() {
    if (!_session.running) {
      _ticker?.cancel();
      _ticker = null;
    } else {
      _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    }
  }

  /// Tikkeren oppdaterer bare skjermen. Tiden kommer alltid fra klokka.
  void _tick({bool justStarted = false}) {
    if (!mounted) return;
    final now = widget.now();
    late final List<BrewAlert> due;
    setState(() => due = _session.advance(now));
    if (due.isEmpty) return;

    _save();
    _syncTicker();
    HapticFeedback.vibrate();
    for (final a in due) {
      final late = now.difference(a.at);
      // Android har varselet hvis det var planlagt nøyaktig. Ellers viser vi det
      // selv når appen er åpen idet det skjer.
      if (justStarted || (!_exactAllowed && late.inSeconds < 10)) {
        _notifications.showNow(a.id, _message(a));
      }
      // Ikke utløs automasjoner i Home Assistant lenge etter at det skjedde
      if (late.inMinutes < 2) _publish(a);
    }
    _syncOngoing();
  }

  String _message(BrewAlert a) => switch (a.kind) {
        BrewAlertKind.event => a.event!.name,
        BrewAlertKind.boilDone => _useWhirlpool
            ? _session.whirlpoolHops.isEmpty
                ? 'Koking ferdig! Klar for whirlpool 🌀'
                : 'Koking ferdig! I whirlpool: ${_session.whirlpoolHops.join(' + ')} 🌀'
            : 'Koking ferdig! 🍺',
        BrewAlertKind.whirlpoolDone => 'Whirlpool ferdig! Tid for kjøling 🍺',
      };

  void _syncNotifications() {
    _notifications.replaceAll([
      for (final a in _session.pending())
        (id: a.id, at: a.at, body: _message(a)),
    ]);
    _syncOngoing();
  }

  /// Varsellinjen med nedtelling. Teksten bruker klokkeslett, så den er riktig
  /// også når appen ikke får oppdatert den.
  Future<void> _syncOngoing() async {
    final sync = ++_ongoingSync;
    final mqtt = context.read<MqttProvider>();
    final pending = _session.pending();
    final batch = _session.batchName.isEmpty ? '' : ' – ${_session.batchName}';

    if (pending.isNotEmpty) {
      await _notifications.showOngoing(
        title: '${_phase == BrewPhase.whirlpool ? 'Whirlpool' : 'Koking'}$batch',
        lines: [
          for (final a in pending)
            '${a.event?.name ?? 'Ferdig'} kl. ${_clock(a.at)}',
        ],
        until: pending.last.at,
        keepAlive: mqtt.active,
      );
      return;
    }

    // Ikke la telefonen sove før siste hendelse er kommet fram
    if (mqtt.active && !await mqtt.drain(const Duration(seconds: 3))) {
      if (sync != _ongoingSync) return;
      if (_notifications.keepsAlive) {
        await _notifications.showOngoing(
          title: 'Bryggekalkulator$batch',
          lines: ['Prøver å nå Home Assistant …'],
          keepAlive: true,
        );
        await mqtt.drain(const Duration(minutes: 2));
      }
    }
    if (sync == _ongoingSync) await _notifications.hideOngoing();
  }

  static String _clock(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _refreshExactPermission() async {
    final allowed = await _notifications.canBeExact();
    if (!mounted || allowed == _exactAllowed) return;
    setState(() => _exactAllowed = allowed);
    if (_session.running) _syncNotifications();
  }

  void _publish(BrewAlert a) {
    switch (a.kind) {
      case BrewAlertKind.event:
        _publishMqtt('hendelse', a.event!.name, {
          'minutter_igjen':
              (_boilMinutes - a.event!.atMinute).clamp(0, _boilMinutes),
        });
      case BrewAlertKind.boilDone:
        _publishMqtt('ferdig', 'Koking ferdig');
      case BrewAlertKind.whirlpoolDone:
        _publishMqtt('whirlpool_ferdig', 'Whirlpool ferdig');
    }
  }

  void _publishMqtt(String event, String name,
      [Map<String, dynamic> extra = const {}]) {
    context.read<MqttProvider>().publishEvent(
          event: event,
          name: name,
          batchName: _session.batchName.isEmpty ? null : _session.batchName,
          extra: extra,
        );
  }

  // ── Handlinger ─────────────────────────────────────────────────────────────

  void _startBoil() {
    final id = _session.brewId;
    if (id != null) {
      _brews.change(
          id, (b) => b.brewedAt == null ? b.copyWith(brewedAt: widget.now()) : b);
    }
    _update(() => _session.startBoil(widget.now()));
    _publishMqtt('start', 'Koking startet ($_boilMinutes min)',
        {'total_minutter': _boilMinutes});
    _syncTicker();
    _syncNotifications();
    _tick(justStarted: true); // tilsetninger ved kokestart
  }

  void _pause() {
    _tick(); // ta med det som skjedde helt fram til pausen
    if (!_session.running) return;
    _update(() => _session.pause(widget.now()));
    _syncTicker();
    _syncNotifications();
  }

  void _resume() {
    _update(() => _session.resume(widget.now()));
    _syncTicker();
    _syncNotifications();
  }

  void _startWhirlpool() {
    _update(() => _session.startWhirlpool(widget.now()));
    HapticFeedback.mediumImpact();
    _syncTicker();
    _syncNotifications();
    _notifications.showNow(
        _whirlpoolStartedId, 'Whirlpool startet ($_wpMinutes min) 🌀');
    _publishMqtt('whirlpool_start', 'Whirlpool startet ($_wpMinutes min)');
  }

  void _reset() {
    _update(() {
      _session.reset();
      _batchNameCtrl.clear();
    });
    _syncBrew();
    _syncTicker();
    _syncNotifications();
  }

  Future<void> _confirmReset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Text('Start på nytt?',
            style: TextStyle(color: Colors.white)),
        content: const Text('Timeren nullstilles og varslene avlyses.',
            style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child:
                const Text('Avbryt', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Nullstill'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) _reset();
  }

  // ── Tidsendring via tap ────────────────────────────────────────────────────

  void _showBoilTimePicker() {
    if (_phase != BrewPhase.setup) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _BoilTimeSheet(
        current: _boilMinutes,
        onSelected: (v) {
          _update(() => _session.setBoilMinutes(v));
        },
      ),
    );
  }

  void _showWpTimePicker() {
    if (_phase != BrewPhase.boilDone && _phase != BrewPhase.setup) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _WpTimeSheet(
        current: _wpMinutes,
        onSelected: (v) => _update(() => _session.whirlpoolMinutes = v),
      ),
    );
  }

  // ── Hendelse-dialogs ───────────────────────────────────────────────────────

  void _addEvent() async {
    final nameCtrl = TextEditingController();
    int atMinute = _boilMinutes ~/ 2;

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          backgroundColor: AppTheme.surface,
          title: const Text('Legg til tilsetning',
              style: TextStyle(color: Colors.white)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  labelText: 'Navn (f.eks. "Citra 10 min")',
                  contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Minutter igjen av kok:',
                      style: TextStyle(color: Colors.white54, fontSize: 13)),
                  Text('${_boilMinutes - atMinute} min',
                      style: const TextStyle(
                          color: AppTheme.amber, fontWeight: FontWeight.bold)),
                ],
              ),
              Slider(
                value: atMinute.toDouble(),
                min: 0,
                max: (_boilMinutes - 1).toDouble(),
                divisions: _boilMinutes - 1,
                activeColor: AppTheme.amber,
                inactiveColor: AppTheme.surfaceVariant,
                onChanged: (v) => setS(() => atMinute = v.round()),
              ),
              Text(
                'Tilsettes ved ${_boilMinutes - atMinute} min igjen',
                style: const TextStyle(color: Colors.white30, fontSize: 11),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Avbryt', style: TextStyle(color: Colors.white54)),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Legg til'),
            ),
          ],
        ),
      ),
    );

    if (result == true && nameCtrl.text.trim().isNotEmpty) {
      _update(() {
        _session.customEvents = true;
        _events.add(TimerEvent(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          name: nameCtrl.text.trim(),
          atMinute: atMinute,
        ));
        _events.sort((a, b) => a.atMinute.compareTo(b.atMinute));
      });
    }
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final mqtt = context.watch<MqttProvider>();
    final brew = _brews.active;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Bryggedagstimer'),
        automaticallyImplyLeading: false,
        actions: [
          if (_phase != BrewPhase.setup && _phase != BrewPhase.allDone)
            IconButton(
              icon: const Icon(Icons.refresh, size: 20),
              onPressed: _confirmReset,
              tooltip: 'Start på nytt',
            ),
          GestureDetector(
            onTap: () async {
              await Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const MqttSettingsScreen()));
              // Home Assistant kan være slått på eller av mens timeren går
              if (mounted) _syncOngoing();
            },
            child: Padding(
              padding: const EdgeInsets.only(right: 16, left: 4),
              child: Row(
                children: [
                  Icon(
                    mqtt.isConnected ? Icons.wifi : Icons.wifi_off_outlined,
                    size: 18,
                    color: mqtt.isConnected
                        ? const Color(0xFF81C784)
                        : (mqtt.enabled ? Colors.orange : Colors.white24),
                  ),
                  const SizedBox(width: 4),
                  Text('HA',
                      style: TextStyle(
                        color: mqtt.isConnected
                            ? const Color(0xFF81C784)
                            : Colors.white24,
                        fontSize: 12,
                      )),
                ],
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Batch-navn (bare i setup)
            if (_phase == BrewPhase.setup) ...[
              TextField(
                controller: _batchNameCtrl,
                onChanged: (v) {
                  _session.batchName = v.trim();
                  _save();
                },
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  labelText: 'Navn på brygget (valgfritt)',
                  prefixIcon: Icon(Icons.sports_bar_outlined,
                      color: Colors.white30, size: 18),
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                ),
              ),
              if (brew != null && brew.hops.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: _session.brewKey == BrewSession.keyFor(brew) &&
                          !_session.customEvents
                      ? Text('Humlen er hentet fra ${brew.name}.',
                          style: const TextStyle(
                              color: Colors.white54, fontSize: 12))
                      : OutlinedButton.icon(
                          onPressed: () => _useBrew(brew),
                          icon: const Icon(Icons.grass_outlined, size: 18),
                          label: Text('Hent humle fra ${brew.name}',
                              overflow: TextOverflow.ellipsis),
                        ),
                ),
              const SizedBox(height: 20),
            ],

            if (!_exactAllowed && _phase != BrewPhase.allDone) ...[
              _ExactAlarmHint(onTap: () async {
                await _notifications.requestExact();
                await _refreshExactPermission();
              }),
              const SizedBox(height: 20),
            ],

            // ── KOK-FASE ──────────────────────────────────────────────────
            if (_phase != BrewPhase.whirlpool && _phase != BrewPhase.allDone) ...[
              _RingSection(
                label: _phase == BrewPhase.boilDone ? 'KOK FERDIG' : 'KOK',
                remaining: _boilMinutes * 60 - _elapsedSeconds,
                total: _boilMinutes * 60,
                progress: _elapsedSeconds / (_boilMinutes * 60),
                color: _phase == BrewPhase.boilDone
                    ? const Color(0xFF81C784)
                    : AppTheme.amber,
                done: _phase == BrewPhase.boilDone,
                doneLabel: 'KOK\nFERDIG',
                tapLabel: _phase == BrewPhase.setup ? 'Trykk for å endre tid' : null,
                onTap: _showBoilTimePicker,
                elapsed: _elapsedSeconds,
                totalMinutes: _boilMinutes,
              ),
              const SizedBox(height: 20),

              // Start/Pause-knapp (kun under kok)
              if (_phase == BrewPhase.setup || _phase == BrewPhase.boiling)
                _BoilControls(
                  phase: _phase,
                  tickerActive: _session.running,
                  onStart: _startBoil,
                  onPause: _pause,
                  onResume: _resume,
                ),

              // Hendelsesliste (under kok og setup)
              if (_phase == BrewPhase.setup || _phase == BrewPhase.boiling) ...[
                const SizedBox(height: 20),
                _EventList(
                  events: _events,
                  totalMinutes: _boilMinutes,
                  elapsedMinutes: _elapsedMinutes,
                  canEdit: _phase == BrewPhase.setup,
                  onAdd: _addEvent,
                  onDelete: (id) => _update(() {
                    _session.customEvents = true;
                    _events.removeWhere((e) => e.id == id);
                  }),
                  onRename: (id, name) {
                    _update(() {
                      _session.customEvents = true;
                      _events.firstWhere((e) => e.id == id).name = name;
                    });
                    if (_session.running) _syncNotifications();
                  },
                ),
              ],

              // Whirlpool-konfig i setup
              if (_phase == BrewPhase.setup) ...[
                const SizedBox(height: 12),
                _WhirlpoolToggle(
                  enabled: _useWhirlpool,
                  wpMinutes: _wpMinutes,
                  onToggle: (v) => _update(() => _session.useWhirlpool = v),
                  onTapTime: _showWpTimePicker,
                ),
              ],

              // Whirlpool-seksjon etter kok (kun hvis aktivert)
              if (_phase == BrewPhase.boilDone && _useWhirlpool) ...[
                const SizedBox(height: 24),
                if (_session.whirlpoolHops.isNotEmpty) ...[
                  Text('Tilsett nå: ${_session.whirlpoolHops.join(' + ')}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.bold)),
                  const SizedBox(height: 16),
                ],
                _WhirlpoolSetup(
                  wpMinutes: _wpMinutes,
                  onTapTime: _showWpTimePicker,
                  onStart: _startWhirlpool,
                ),
              ],

              // Ferdig-knapp etter kok uten whirlpool
              if (_phase == BrewPhase.boilDone && !_useWhirlpool) ...[
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  icon: const Icon(Icons.refresh),
                  label: const Text('Start ny bryggedag'),
                  onPressed: _reset,
                ),
              ],
            ],

            // ── WHIRLPOOL-FASE ────────────────────────────────────────────
            if (_phase == BrewPhase.whirlpool || _phase == BrewPhase.allDone) ...[
              _RingSection(
                label: 'WHIRLPOOL',
                remaining: _wpMinutes * 60 - _wpElapsedSeconds,
                total: _wpMinutes * 60,
                progress: _wpElapsedSeconds / (_wpMinutes * 60),
                color: const Color(0xFF4FC3F7),
                done: _phase == BrewPhase.allDone,
                doneLabel: 'FERDIG\n🍺',
                elapsed: _wpElapsedSeconds,
                totalMinutes: _wpMinutes,
              ),
              if (_phase == BrewPhase.allDone) ...[
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: AppTheme.surface,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Column(
                    children: [
                      Icon(Icons.check_circle_outline,
                          color: Color(0xFF81C784), size: 36),
                      SizedBox(height: 10),
                      Text('Whirlpool ferdig!',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold)),
                      SizedBox(height: 4),
                      Text('Klar for kjøling og gjær.',
                          style: TextStyle(
                              color: Colors.white38, fontSize: 13)),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  icon: const Icon(Icons.refresh),
                  label: const Text('Start ny bryggedag'),
                  onPressed: _reset,
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

// ── Hint om nøyaktige varsler ─────────────────────────────────────────────────

class _ExactAlarmHint extends StatelessWidget {
  final VoidCallback onTap;

  const _ExactAlarmHint({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.orange.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: const Padding(
          padding: EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(Icons.alarm, color: Colors.orange, size: 20),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Humlevarsler kan komme for sent når skjermen er av. '
                  'Trykk her og tillat «Alarmer og påminnelser».',
                  style: TextStyle(
                      color: Colors.white70, fontSize: 13, height: 1.4),
                ),
              ),
              Icon(Icons.chevron_right, color: Colors.white38, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Ring-seksjon ──────────────────────────────────────────────────────────────

class _RingSection extends StatelessWidget {
  final String label;
  final int remaining;
  final int total;
  final double progress;
  final Color color;
  final bool done;
  final String doneLabel;
  final String? tapLabel;
  final VoidCallback? onTap;
  final int elapsed;
  final int totalMinutes;

  const _RingSection({
    required this.label,
    required this.remaining,
    required this.total,
    required this.progress,
    required this.color,
    required this.done,
    required this.doneLabel,
    this.tapLabel,
    this.onTap,
    required this.elapsed,
    required this.totalMinutes,
  });

  @override
  Widget build(BuildContext context) {
    final mins = remaining ~/ 60;
    final secs = remaining % 60;
    final elapsedMin = elapsed ~/ 60;

    return Column(
      children: [
        Text(label,
            style: const TextStyle(
                color: Colors.white38, fontSize: 11, letterSpacing: 1.5)),
        const SizedBox(height: 12),
        GestureDetector(
          onTap: onTap,
          child: Center(
            child: SizedBox(
              width: 220,
              height: 220,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox.expand(
                    child: CircularProgressIndicator(
                      value: progress,
                      strokeWidth: 10,
                      backgroundColor: AppTheme.surfaceVariant,
                      color: color,
                      strokeCap: StrokeCap.round,
                    ),
                  ),
                  if (done)
                    Text(doneLabel,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: color,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            height: 1.3))
                  else
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 48,
                              fontWeight: FontWeight.bold,
                              height: 1),
                        ),
                        const SizedBox(height: 4),
                        Text('igjen',
                            style: TextStyle(
                                color: color.withValues(alpha: 0.7),
                                fontSize: 13)),
                        const SizedBox(height: 6),
                        Text('$elapsedMin / $totalMinutes min',
                            style: const TextStyle(
                                color: Colors.white24, fontSize: 11)),
                        if (tapLabel != null) ...[
                          const SizedBox(height: 4),
                          Text(tapLabel!,
                              style: const TextStyle(
                                  color: Colors.white24, fontSize: 10)),
                        ],
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ── Kok-kontroller ────────────────────────────────────────────────────────────

class _BoilControls extends StatelessWidget {
  final BrewPhase phase;
  final bool tickerActive;
  final VoidCallback onStart;
  final VoidCallback onPause;
  final VoidCallback onResume;

  const _BoilControls({
    required this.phase,
    required this.tickerActive,
    required this.onStart,
    required this.onPause,
    required this.onResume,
  });

  @override
  Widget build(BuildContext context) {
    if (phase == BrewPhase.setup) {
      return ElevatedButton.icon(
        onPressed: onStart,
        icon: const Icon(Icons.play_arrow_rounded),
        label: const Text('Start koking'),
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 16),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
      );
    }
    // Boiling
    if (tickerActive) {
      return ElevatedButton.icon(
        onPressed: onPause,
        icon: const Icon(Icons.pause_rounded),
        label: const Text('Pause'),
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 16),
          backgroundColor: AppTheme.surfaceVariant,
          foregroundColor: Colors.white,
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
      );
    }
    return ElevatedButton.icon(
      onPressed: onResume,
      icon: const Icon(Icons.play_arrow_rounded),
      label: const Text('Fortsett koking'),
      style: ElevatedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 16),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
      ),
    );
  }
}

// ── Koketid-sheet ─────────────────────────────────────────────────────────────

class _BoilTimeSheet extends StatefulWidget {
  final int current;
  final ValueChanged<int> onSelected;

  const _BoilTimeSheet({required this.current, required this.onSelected});

  @override
  State<_BoilTimeSheet> createState() => _BoilTimeSheetState();
}

class _BoilTimeSheetState extends State<_BoilTimeSheet> {
  bool _custom = false;
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    final options = [30, 45, 60, 75, 90];
    _custom = !options.contains(widget.current);
    _ctrl = TextEditingController(
        text: _custom ? widget.current.toString() : '');
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final options = [30, 45, 60, 75, 90];
    return Padding(
      padding: EdgeInsets.only(
        left: 24,
        right: 24,
        top: 24,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('KOKETID',
              style: TextStyle(
                  color: Colors.white38, fontSize: 11, letterSpacing: 1.5)),
          const SizedBox(height: 16),
          Row(
            children: options.map((m) {
              final sel = !_custom && widget.current == m;
              return Expanded(
                child: GestureDetector(
                  onTap: () {
                    widget.onSelected(m);
                    Navigator.pop(context);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      color: sel ? AppTheme.amber : AppTheme.surfaceVariant,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: Column(
                      children: [
                        Text('$m',
                            style: TextStyle(
                                color: sel ? Colors.black87 : Colors.white60,
                                fontWeight: FontWeight.bold,
                                fontSize: 18)),
                        Text('min',
                            style: TextStyle(
                                color: sel ? Colors.black54 : Colors.white30,
                                fontSize: 11)),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          // Egendefinert
          GestureDetector(
            onTap: () => setState(() => _custom = true),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: _custom ? AppTheme.amber.withValues(alpha: 0.12) : AppTheme.surfaceVariant,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _custom ? AppTheme.amber.withValues(alpha: 0.5) : Colors.transparent,
                ),
              ),
              child: _custom
                  ? Row(
                      children: [
                        const Icon(Icons.edit_outlined,
                            color: AppTheme.amber, size: 16),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _ctrl,
                            autofocus: true,
                            keyboardType: TextInputType.number,
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 16),
                            decoration: const InputDecoration.collapsed(
                              hintText: 'Antall minutter',
                              hintStyle: TextStyle(color: Colors.white38),
                            ),
                          ),
                        ),
                        const Text('min',
                            style: TextStyle(color: Colors.white54, fontSize: 13)),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: () {
                            final v = int.tryParse(_ctrl.text);
                            if (v != null && v >= 1 && v <= 300) {
                              widget.onSelected(v);
                              Navigator.pop(context);
                            }
                          },
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 8),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text('OK'),
                        ),
                      ],
                    )
                  : const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.edit_outlined,
                            color: Colors.white38, size: 15),
                        SizedBox(width: 6),
                        Text('Egendefinert',
                            style: TextStyle(
                                color: Colors.white38, fontSize: 13)),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

// ── Whirlpool-oppsett ─────────────────────────────────────────────────────────

class _WhirlpoolSetup extends StatelessWidget {
  final int wpMinutes;
  final VoidCallback onTapTime;
  final VoidCallback onStart;

  const _WhirlpoolSetup({
    required this.wpMinutes,
    required this.onTapTime,
    required this.onStart,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
            color: const Color(0xFF4FC3F7).withValues(alpha: 0.3), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.water, color: Color(0xFF4FC3F7), size: 18),
              SizedBox(width: 8),
              Text('WHIRLPOOL',
                  style: TextStyle(
                      color: Color(0xFF4FC3F7),
                      fontSize: 12,
                      letterSpacing: 1.5,
                      fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Start whirlpool når vørteren har kjølt ned til riktig temperatur.',
            style: TextStyle(color: Colors.white54, fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 16),
          GestureDetector(
            onTap: onTapTime,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
              decoration: BoxDecoration(
                color: AppTheme.surfaceVariant,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Varighet',
                      style: TextStyle(color: Colors.white54, fontSize: 14)),
                  Row(
                    children: [
                      Text('$wpMinutes min',
                          style: const TextStyle(
                              color: Color(0xFF4FC3F7),
                              fontSize: 16,
                              fontWeight: FontWeight.bold)),
                      const SizedBox(width: 6),
                      const Icon(Icons.expand_more,
                          color: Colors.white30, size: 16),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: onStart,
            icon: const Icon(Icons.water),
            label: const Text('Start whirlpool'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF4FC3F7),
              foregroundColor: Colors.black87,
              padding: const EdgeInsets.symmetric(vertical: 14),
              textStyle:
                  const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Whirlpool-toggle (setup-fase) ─────────────────────────────────────────────

class _WhirlpoolToggle extends StatelessWidget {
  final bool enabled;
  final int wpMinutes;
  final ValueChanged<bool> onToggle;
  final VoidCallback onTapTime;

  const _WhirlpoolToggle({
    required this.enabled,
    required this.wpMinutes,
    required this.onToggle,
    required this.onTapTime,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: const Color(0xFF4FC3F7).withValues(alpha: enabled ? 0.3 : 0.1),
            width: 1),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
            onTap: () => onToggle(!enabled),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Icon(Icons.water,
                      color: enabled
                          ? const Color(0xFF4FC3F7)
                          : Colors.white24,
                      size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('Whirlpool',
                        style: TextStyle(
                            color: enabled ? Colors.white70 : Colors.white30,
                            fontSize: 14)),
                  ),
                  Switch(
                    value: enabled,
                    onChanged: onToggle,
                    activeThumbColor: const Color(0xFF4FC3F7),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ],
              ),
            ),
          ),
          if (enabled) ...[
            Divider(
                height: 1,
                color: const Color(0xFF4FC3F7).withValues(alpha: 0.15)),
            InkWell(
              borderRadius:
                  const BorderRadius.vertical(bottom: Radius.circular(12)),
              onTap: onTapTime,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    const SizedBox(width: 28),
                    const Expanded(
                      child: Text('Varighet',
                          style:
                              TextStyle(color: Colors.white54, fontSize: 13)),
                    ),
                    Text('$wpMinutes min',
                        style: const TextStyle(
                            color: Color(0xFF4FC3F7),
                            fontSize: 14,
                            fontWeight: FontWeight.bold)),
                    const SizedBox(width: 6),
                    const Icon(Icons.expand_more,
                        color: Colors.white30, size: 16),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Whirlpool-tidsvelger sheet ────────────────────────────────────────────────

class _WpTimeSheet extends StatefulWidget {
  final int current;
  final ValueChanged<int> onSelected;

  const _WpTimeSheet({required this.current, required this.onSelected});

  @override
  State<_WpTimeSheet> createState() => _WpTimeSheetState();
}

class _WpTimeSheetState extends State<_WpTimeSheet> {
  bool _custom = false;
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    final options = [10, 15, 20, 25, 30];
    _custom = !options.contains(widget.current);
    _ctrl = TextEditingController(
        text: _custom ? widget.current.toString() : '');
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final options = [10, 15, 20, 25, 30];
    const accent = Color(0xFF4FC3F7);
    return Padding(
      padding: EdgeInsets.only(
        left: 24,
        right: 24,
        top: 24,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('WHIRLPOOL-VARIGHET',
              style: TextStyle(
                  color: Colors.white38, fontSize: 11, letterSpacing: 1.5)),
          const SizedBox(height: 16),
          Row(
            children: options.map((m) {
              final sel = !_custom && widget.current == m;
              return Expanded(
                child: GestureDetector(
                  onTap: () {
                    widget.onSelected(m);
                    Navigator.pop(context);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      color: sel ? accent : AppTheme.surfaceVariant,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: Column(
                      children: [
                        Text('$m',
                            style: TextStyle(
                                color: sel ? Colors.black87 : Colors.white60,
                                fontWeight: FontWeight.bold,
                                fontSize: 18)),
                        Text('min',
                            style: TextStyle(
                                color: sel ? Colors.black54 : Colors.white30,
                                fontSize: 11)),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: () => setState(() => _custom = true),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: _custom
                    ? accent.withValues(alpha: 0.12)
                    : AppTheme.surfaceVariant,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _custom
                      ? accent.withValues(alpha: 0.5)
                      : Colors.transparent,
                ),
              ),
              child: _custom
                  ? Row(
                      children: [
                        const Icon(Icons.edit_outlined,
                            color: accent, size: 16),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _ctrl,
                            autofocus: true,
                            keyboardType: TextInputType.number,
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 16),
                            decoration: const InputDecoration.collapsed(
                              hintText: 'Antall minutter',
                              hintStyle: TextStyle(color: Colors.white38),
                            ),
                          ),
                        ),
                        const Text('min',
                            style:
                                TextStyle(color: Colors.white54, fontSize: 13)),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: () {
                            final v = int.tryParse(_ctrl.text);
                            if (v != null && v >= 1 && v <= 120) {
                              widget.onSelected(v);
                              Navigator.pop(context);
                            }
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: accent,
                            foregroundColor: Colors.black87,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 8),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text('OK'),
                        ),
                      ],
                    )
                  : const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.edit_outlined,
                            color: Colors.white38, size: 15),
                        SizedBox(width: 6),
                        Text('Egendefinert',
                            style: TextStyle(
                                color: Colors.white38, fontSize: 13)),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

// ── Hendelsesliste ────────────────────────────────────────────────────────────

class _EventList extends StatelessWidget {
  final List<TimerEvent> events;
  final int totalMinutes;
  final int elapsedMinutes;
  final bool canEdit;
  final VoidCallback onAdd;
  final ValueChanged<String> onDelete;
  final void Function(String id, String newName) onRename;

  const _EventList({
    required this.events,
    required this.totalMinutes,
    required this.elapsedMinutes,
    required this.canEdit,
    required this.onAdd,
    required this.onDelete,
    required this.onRename,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('TILSETNINGER',
                  style: TextStyle(
                      color: Colors.white38, fontSize: 11, letterSpacing: 1.2)),
              if (canEdit)
                GestureDetector(
                  onTap: onAdd,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppTheme.amber.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.add, color: AppTheme.amber, size: 14),
                        SizedBox(width: 4),
                        Text('Legg til',
                            style: TextStyle(
                                color: AppTheme.amber, fontSize: 12)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          ...events.map((e) => _EventRow(
                event: e,
                totalMinutes: totalMinutes,
                canEdit: canEdit,
                onDelete: canEdit ? () => onDelete(e.id) : null,
                onRename: (name) => onRename(e.id, name),
              )),
          if (events.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('Ingen tilsetninger lagt til',
                  style: TextStyle(color: Colors.white24, fontSize: 13)),
            ),
        ],
      ),
    );
  }
}

class _EventRow extends StatelessWidget {
  final TimerEvent event;
  final int totalMinutes;
  final bool canEdit;
  final VoidCallback? onDelete;
  final ValueChanged<String> onRename;

  const _EventRow({
    required this.event,
    required this.totalMinutes,
    required this.canEdit,
    required this.onDelete,
    required this.onRename,
  });

  void _rename(BuildContext context) {
    if (!canEdit && event.fired) return;
    final ctrl = TextEditingController(text: event.name);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Text('Endre navn',
            style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
          onSubmitted: (v) {
            if (v.trim().isNotEmpty) onRename(v.trim());
            Navigator.pop(ctx);
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child:
                const Text('Avbryt', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            onPressed: () {
              if (ctrl.text.trim().isNotEmpty) onRename(ctrl.text.trim());
              Navigator.pop(ctx);
            },
            child: const Text('Lagre'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final minsRemaining = totalMinutes - event.atMinute;
    final isPast = event.fired;

    return GestureDetector(
      onTap: () => _rename(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              margin: const EdgeInsets.only(right: 12),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isPast ? const Color(0xFF81C784) : Colors.white24,
              ),
            ),
            Expanded(
              child: Text(
                event.name,
                style: TextStyle(
                  color: isPast ? Colors.white38 : Colors.white,
                  fontSize: 14,
                  decoration: isPast ? TextDecoration.lineThrough : null,
                ),
              ),
            ),
            Text(
              minsRemaining == 0 ? 'Ved kokeslutt' : '$minsRemaining min igjen',
              style: TextStyle(
                  color: isPast ? Colors.white24 : Colors.white38,
                  fontSize: 12),
            ),
            if (onDelete != null) ...[
              const SizedBox(width: 8),
              GestureDetector(
                onTap: onDelete,
                child:
                    const Icon(Icons.close, color: Colors.white24, size: 16),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
