import 'dart:convert';
import 'batch.dart';

enum BrewPhase { setup, boiling, boilDone, whirlpool, allDone }

class TimerEvent {
  final String id;
  String name;
  int atMinute; // minutter fra KOK-START (0 = ved kokestart)
  bool fired;

  TimerEvent({
    required this.id,
    required this.name,
    required this.atMinute,
    this.fired = false,
  });

  /// Humle ved 60, 15 og 5 minutter igjen. Er koketiden kortere enn 60 min,
  /// legges den første tilsetningen ved kokestart og får navn deretter.
  static List<TimerEvent> defaults(int totalMinutes) {
    final minutesLeft = <int>{
      totalMinutes < 60 ? totalMinutes : 60,
      if (totalMinutes > 15) 15,
      if (totalMinutes > 5) 5,
    };
    return [
      for (final m in minutesLeft)
        TimerEvent(
            id: 'h$m', name: 'Humle ($m min)', atMinute: totalMinutes - m),
    ];
  }

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'atMinute': atMinute, 'fired': fired};

  factory TimerEvent.fromJson(Map<String, dynamic> j) => TimerEvent(
        id: j['id'] as String,
        name: j['name'] as String,
        atMinute: j['atMinute'] as int,
        fired: j['fired'] as bool? ?? false,
      );
}

enum BrewAlertKind { event, boilDone, whirlpoolDone }

/// Noe som skal skje på et bestemt klokkeslett.
class BrewAlert {
  final int id; // stabil varsel-id
  final BrewAlertKind kind;
  final DateTime at;
  final TimerEvent? event;

  const BrewAlert(this.id, this.kind, this.at, [this.event]);
}

/// Tilstanden til bryggedag-timeren.
///
/// Tiden regnes alltid ut fra klokka ([runningSince]), aldri ved å telle
/// sekunder. Derfor stemmer den også etter at skjermen har vært av, eller
/// appen har vært lukket.
class BrewSession {
  BrewPhase phase = BrewPhase.setup;
  int boilMinutes = 60;
  int whirlpoolMinutes = 20;
  bool useWhirlpool = true;
  String batchName = '';
  List<TimerEvent> events = TimerEvent.defaults(60);
  bool customEvents = false;

  /// Brygget tilsetningene er hentet fra, og en nøkkel for det som ble hentet.
  String? brewId;
  String brewKey = '';

  /// Humle som skal i whirlpool, til beskjeden når koket er ferdig.
  List<String> whirlpoolHops = [];

  /// Når klokka sist ble startet. Null når den står stille.
  DateTime? runningSince;

  /// Tid samlet opp før siste pause.
  Duration banked = Duration.zero;

  bool get running => runningSince != null;

  Duration get _limit => Duration(
      minutes: phase == BrewPhase.whirlpool || phase == BrewPhase.allDone
          ? whirlpoolMinutes
          : boilMinutes);

  Duration _elapsed(DateTime now) {
    var d = banked;
    final since = runningSince;
    if (since != null && now.isAfter(since)) d += now.difference(since);
    return d > _limit ? _limit : d;
  }

  int boilElapsedSeconds(DateTime now) => switch (phase) {
        BrewPhase.setup => 0,
        BrewPhase.boiling => _elapsed(now).inSeconds,
        _ => boilMinutes * 60,
      };

  int whirlpoolElapsedSeconds(DateTime now) => switch (phase) {
        BrewPhase.whirlpool => _elapsed(now).inSeconds,
        BrewPhase.allDone => whirlpoolMinutes * 60,
        _ => 0,
      };

  void startBoil(DateTime now) {
    phase = BrewPhase.boiling;
    banked = Duration.zero;
    runningSince = now;
  }

  void pause(DateTime now) {
    banked = _elapsed(now);
    runningSince = null;
  }

  void resume(DateTime now) => runningSince = now;

  void startWhirlpool(DateTime now) {
    phase = BrewPhase.whirlpool;
    banked = Duration.zero;
    runningSince = now;
  }

  void reset() {
    phase = BrewPhase.setup;
    banked = Duration.zero;
    runningSince = null;
    batchName = '';
    customEvents = false;
    brewId = null;
    brewKey = '';
    whirlpoolHops = [];
    events = TimerEvent.defaults(boilMinutes);
  }

  /// Det timeren bruker av et brygg. Endres det, må tilsetningene hentes på nytt.
  static String keyFor(Batch b) => jsonEncode([
        b.id,
        b.name,
        b.useWhirlpool,
        b.whirlpoolMinutes,
        for (final h in b.hops) h.toJson(),
        for (final h in b.whirlpoolHops) h.toJson(),
      ]);

  /// Henter navn, humle og whirlpool fra brygget. Koketiden forlenges hvis en
  /// humle skal koke lenger. Humle med samme tid blir én tilsetning.
  void useBrew(Batch b) {
    brewId = b.id;
    brewKey = keyFor(b);
    batchName = b.name;
    customEvents = false;
    for (final h in b.hops) {
      if (h.minutes > boilMinutes) boilMinutes = h.minutes;
    }
    final byTime = <int, List<String>>{};
    for (final h in b.hops) {
      (byTime[h.minutes] ??= []).add(h.label);
    }
    final times = byTime.keys.toList()..sort((a, b) => b.compareTo(a));
    events = b.hops.isEmpty
        ? TimerEvent.defaults(boilMinutes)
        : [
            for (final m in times)
              TimerEvent(
                id: 'b$m',
                name: '${byTime[m]!.join(' + ')} ($m min)',
                atMinute: boilMinutes - m,
              ),
          ];
    whirlpoolHops = [
      if (b.useWhirlpool)
        for (final h in b.whirlpoolHops) h.label,
    ];
    if (whirlpoolHops.isNotEmpty) {
      useWhirlpool = true;
      whirlpoolMinutes = (b.whirlpoolMinutes ?? 20).round();
    }
  }

  /// Endrer koketid. Egne tilsetninger beholdes med samme antall minutter igjen.
  void setBoilMinutes(int minutes) {
    if (customEvents || events.any((e) => e.id.startsWith('b'))) {
      for (final e in events) {
        final left = boilMinutes - e.atMinute;
        e.atMinute = (minutes - left).clamp(0, minutes);
      }
    } else {
      events = TimerEvent.defaults(minutes);
    }
    boilMinutes = minutes;
  }

  /// Alt som gjenstår i fasen som går nå, i rekkefølge. Tom når klokka står.
  List<BrewAlert> pending() {
    final since = runningSince;
    if (since == null) return const [];
    final start = since.subtract(banked);
    if (phase == BrewPhase.whirlpool) {
      return [
        BrewAlert(2, BrewAlertKind.whirlpoolDone,
            start.add(Duration(minutes: whirlpoolMinutes))),
      ];
    }
    if (phase != BrewPhase.boiling) return const [];
    return [
      for (final (i, e) in events.indexed)
        if (!e.fired)
          BrewAlert(100 + i, BrewAlertKind.event,
              start.add(Duration(minutes: e.atMinute)), e),
      BrewAlert(1, BrewAlertKind.boilDone,
          start.add(Duration(minutes: boilMinutes))),
    ];
  }

  /// Oppdaterer tilstanden til [now] og returnerer det som har skjedd siden sist.
  List<BrewAlert> advance(DateTime now) {
    final due = pending().where((a) => !a.at.isAfter(now)).toList();
    for (final a in due) {
      switch (a.kind) {
        case BrewAlertKind.event:
          a.event!.fired = true;
        case BrewAlertKind.boilDone:
          phase = BrewPhase.boilDone;
          runningSince = null;
          banked = Duration.zero;
        case BrewAlertKind.whirlpoolDone:
          phase = BrewPhase.allDone;
          runningSince = null;
          banked = Duration.zero;
      }
    }
    return due;
  }

  String toJson() => jsonEncode({
        'phase': phase.name,
        'boilMinutes': boilMinutes,
        'whirlpoolMinutes': whirlpoolMinutes,
        'useWhirlpool': useWhirlpool,
        'batchName': batchName,
        'customEvents': customEvents,
        if (brewId != null) 'brewId': brewId,
        'brewKey': brewKey,
        'whirlpoolHops': whirlpoolHops,
        'events': [for (final e in events) e.toJson()],
        'runningSince': runningSince?.millisecondsSinceEpoch,
        'bankedMs': banked.inMilliseconds,
      });

  /// Gir en ny, tom økt hvis [source] mangler eller ikke lar seg lese.
  static BrewSession fromJson(String? source) {
    if (source == null) return BrewSession();
    try {
      final j = jsonDecode(source) as Map<String, dynamic>;
      final since = j['runningSince'] as int?;
      return BrewSession()
        ..phase = BrewPhase.values.byName(j['phase'] as String)
        ..boilMinutes = j['boilMinutes'] as int
        ..whirlpoolMinutes = j['whirlpoolMinutes'] as int
        ..useWhirlpool = j['useWhirlpool'] as bool
        ..batchName = j['batchName'] as String
        ..customEvents = j['customEvents'] as bool
        ..brewId = j['brewId'] as String?
        ..brewKey = j['brewKey'] as String? ?? ''
        ..whirlpoolHops = [...?(j['whirlpoolHops'] as List?)?.cast<String>()]
        ..events = [
          for (final e in j['events'] as List)
            TimerEvent.fromJson(e as Map<String, dynamic>)
        ]
        ..runningSince =
            since == null ? null : DateTime.fromMillisecondsSinceEpoch(since)
        ..banked = Duration(milliseconds: j['bankedMs'] as int);
    } catch (_) {
      return BrewSession();
    }
  }
}
