import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalkulator/models/backup.dart';
import 'package:kalkulator/models/batch.dart';
import 'package:kalkulator/models/brew_session.dart';
import 'package:kalkulator/providers/batch_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Slik 1.1.4 lagret en batch
const _old = '{"id":"1","number":7,"name":"Julebrygg",'
    '"date":"2026-11-01T12:00:00.000","og":1.06,"fg":1.012,"abv":6.6,'
    '"notes":"God","style":"IPA","yeastStrain":"US-05"}';

Batch _brew({double og = 1.050, List<(int, double)> days = const []}) => Batch(
      id: 'b',
      number: 1,
      name: 'Pale',
      date: DateTime(2027),
      og: og,
      volumeL: 20,
    ).withReadings([
      for (final (hours, sg) in days)
        Reading(
            id: '$hours',
            at: DateTime(2027).add(Duration(hours: hours)),
            sg: sg),
    ]);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('logg fra 1.1.4 leses og beholder alt', () async {
    SharedPreferences.setMockInitialValues({'batches': '[$_old]'});
    final p = BatchProvider();
    await p.load();
    final b = p.batches.single;
    expect(p.loadDamaged, isFalse);
    expect(b.phase, BatchPhase.done);
    expect(b.toJson(), jsonDecode(_old));
  });

  test('alle felter overlever lagring', () {
    final b = _brew(days: [(0, 1.050), (48, 1.020)]).copyWith(
      brewedAt: DateTime(2027, 1, 1),
      maltKg: 5,
      mashRatio: 3,
      evapL: 4,
      absorptionPerKg: 0.9,
      trubL: 2,
      waterStyle: 'Pale Ale',
      hops: const [Hop(name: 'Citra', grams: 30, aa: 12, minutes: 10)],
      useWhirlpool: true,
      whirlpoolTempC: 80,
      whirlpoolMinutes: 30,
      whirlpoolHops: const [Hop(name: 'Mosaic', grams: 50, aa: 11, minutes: 0)],
      yeastType: 'ale',
      co2Volumes: 2.5,
      kegTempC: 5,
      kegDays: 7,
      fermentTempC: 19,
    );
    final json = jsonEncode(b.toJson());
    expect(jsonEncode(Batch.fromJson(jsonDecode(json)).toJson()), json);
    expect(b.toJson().keys, hasLength(27)); // alle 29 unntatt fg og abv
  });

  test('ABV følger OG og FG', () {
    final b = _brew().withGravity(og: 1.050, fg: 1.010);
    expect(b.abv, closeTo(5.34, 0.01));
    expect(b.copyWith(og: 1.060).abv, closeTo(6.77, 0.01));
    expect(b.withGravity(og: 1.050, fg: null).phase, isNot(BatchPhase.done));
  });

  test('gjæringen regnes som ferdig etter to døgn uten endring', () {
    FermentState of(List<(int, double)> d) => _brew(days: d).fermentState;
    expect(of([(100, 1.010)]), FermentState.unknown);
    expect(of([(0, 1.050), (72, 1.014), (96, 1.010)]), FermentState.active);
    expect(of([(96, 1.011), (143, 1.010)]), FermentState.active);
    expect(of([(96, 1.011), (144, 1.010)]), FermentState.finished);
    // Synker 0,001 per døgn: aldri stille, selv om to målinger er nær hverandre
    expect(of([(96, 1.013), (120, 1.012), (144, 1.011), (168, 1.010)]),
        FermentState.active);
    expect(of([(96, 1.030), (168, 1.030)]), FermentState.stalled);
    // Ikke startet ennå
    expect(of([(0, 1.050), (72, 1.050)]), FermentState.stalled);
  });

  test('timeren får humlen fra brygget', () {
    final b = _brew().copyWith(
      hops: const [
        Hop(name: 'Citra', grams: 30, aa: 12, minutes: 10),
        Hop(name: 'Magnum', grams: 12.5, aa: 13, minutes: 75),
        Hop(name: 'Mosaic', grams: 20, aa: 11, minutes: 10),
      ],
      useWhirlpool: true,
      whirlpoolMinutes: 30,
      whirlpoolHops: const [Hop(name: 'Galaxy', grams: 50, aa: 14, minutes: 0)],
    );
    final s = BrewSession()..useBrew(b);
    expect(s.boilMinutes, 75);
    expect([for (final e in s.events) (e.name, e.atMinute)], [
      ('Magnum 12,5 g (75 min)', 0),
      ('Citra 30 g + Mosaic 20 g (10 min)', 65),
    ]);
    expect(s.whirlpoolMinutes, 30);
    s.setBoilMinutes(90);
    expect(s.events.last.atMinute, 80);
    final again = BrewSession.fromJson(s.toJson());
    expect(again.brewId, 'b');
    expect(again.brewKey, BrewSession.keyFor(b));
    expect(again.whirlpoolHops, ['Galaxy 50 g']);
  });

  group('sikkerhetskopi', () {
    Future<BatchProvider> filled() async {
      SharedPreferences.setMockInitialValues({
        'batches': '[$_old]',
        'batch_start_number': 5,
        'source_water': ['20', '2', '5', '10', '8', '50'],
      });
      final p = BatchProvider();
      await p.load();
      return p;
    }

    test('kan hentes på en ny telefon', () async {
      final text = await (await filled()).exportBackup();
      SharedPreferences.setMockInitialValues({});
      final p = BatchProvider();
      await p.load();
      await p.restore(Backup.decode(text));

      final again = BatchProvider();
      await again.load();
      expect(again.batches.single.toJson(), jsonDecode(_old));
      expect(again.startNumber, 5);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('source_water')!.first, '20');
    });

    test('sletter aldri, og bytter bare ut når man ber om det', () async {
      final p = await filled();
      final backup = Backup.decode(await p.exportBackup());
      expect(p.compare(backup).added, isEmpty);
      expect(p.compare(backup).changed, isEmpty);
      await p.change('1', (b) => b.copyWith(notes: 'Nytt'));
      await p.createBrew(name: 'Mitt', style: '', volumeL: 20, og: 1.05);

      expect(p.compare(backup).changed, hasLength(1));
      await p.restore(backup);
      expect(p.byId('1')!.notes, 'Nytt');
      await p.restore(backup, replaceChanged: true);
      expect(p.byId('1')!.notes, 'God');
      expect(p.batches, hasLength(2));
    });

    test('avviser andre filer og teller ødelagte brygg', () async {
      for (final bad in ['', 'hei', '[]', '{}', '{"app":"noe","batches":[]}']) {
        expect(() => Backup.decode(bad), throwsFormatException);
      }
      final text = await (await filled()).exportBackup();
      expect(() => Backup.decode(text.replaceFirst('"format": 1', '"format": 2')),
          throwsFormatException);
      final j = jsonDecode(text) as Map<String, dynamic>;
      (j['batches'] as List).add({'id': 'x'});
      final read = Backup.decode(jsonEncode(j));
      expect((read.batches.length, read.unreadable), (1, 1));
    });
  });
}
