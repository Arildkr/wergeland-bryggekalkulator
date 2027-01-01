import 'package:flutter_test/flutter_test.dart';
import 'package:kalkulator/models/brew_session.dart';

void main() {
  final t0 = DateTime(2026, 1, 1, 12);
  DateTime at(int min, [int sec = 0]) =>
      t0.add(Duration(minutes: min, seconds: sec));
  List<int> left(int total) =>
      [for (final e in TimerEvent.defaults(total)) total - e.atMinute];

  test('humle varsles med riktig antall minutter igjen', () {
    expect(left(60), [60, 15, 5]);
    expect(left(90), [60, 15, 5]);
    expect(left(30), [30, 15, 5]);
    expect(left(15), [15, 5]);
    expect(left(5), [5]);
    expect(left(1), [1]);
    expect(TimerEvent.defaults(30).first.name, 'Humle (30 min)');
  });

  test('tiden stemmer etter lang tid uten oppdatering', () {
    final s = BrewSession()..startBoil(t0);
    expect(s.advance(t0).single.event!.name, 'Humle (60 min)');
    // Skjermen av i 46 minutter
    expect(s.advance(at(46)).single.event!.name, 'Humle (15 min)');
    expect(s.boilElapsedSeconds(at(46)), 46 * 60);
    expect(s.advance(at(47)), isEmpty);
    // Borte til etter kokeslutt
    expect(s.advance(at(75)).map((a) => a.kind),
        [BrewAlertKind.event, BrewAlertKind.boilDone]);
    expect(s.phase, BrewPhase.boilDone);
    expect(s.running, isFalse);
  });

  test('pause flytter resten av varslene', () {
    final s = BrewSession()
      ..startBoil(t0)
      ..advance(t0)
      ..pause(at(10));
    expect(s.pending(), isEmpty);
    expect(s.boilElapsedSeconds(at(30)), 600);
    s.resume(at(30));
    expect([for (final a in s.pending()) a.at], [at(65), at(75), at(80)]);
  });

  test('økta overlever at appen lukkes', () {
    final s = BrewSession()
      ..batchName = 'Jul'
      ..startBoil(t0)
      ..advance(t0);
    final r = BrewSession.fromJson(s.toJson());
    expect(r.batchName, 'Jul');
    expect(r.boilElapsedSeconds(at(20)), 1200);
    expect(r.events.first.fired, isTrue);
    expect(r.advance(at(45)).single.event!.name, 'Humle (15 min)');
    expect(BrewSession.fromJson('tull').phase, BrewPhase.setup);
  });

  test('whirlpool', () {
    final s = BrewSession()..startWhirlpool(t0);
    expect(s.advance(at(19, 59)), isEmpty);
    expect(s.advance(at(20)).single.kind, BrewAlertKind.whirlpoolDone);
    expect(s.phase, BrewPhase.allDone);
  });

  test('egne tilsetninger beholdes når koketiden endres', () {
    final s = BrewSession()..customEvents = true;
    s.events = [TimerEvent(id: 'a', name: 'Citra', atMinute: 50)];
    s.setBoilMinutes(90);
    expect(s.events.single.atMinute, 80);
  });
}
