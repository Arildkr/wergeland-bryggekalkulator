import 'package:flutter_test/flutter_test.dart';
import 'package:kalkulator/models/batch.dart';
import 'package:kalkulator/utils/calculations.dart';

void main() {
  test('IBU etter Tinseth', () {
    // Tinseths tabell: utnyttelse 0,231 ved 60 min og SG 1.050
    expect(hopUtilization(1.050, 60), closeTo(0.231, 0.001));
    expect(
        ibuContribution(
            grams: 30, aa: 10, timeMins: 60, wortSG: 1.050, volumeLiters: 20),
        closeTo(34.6, 0.1));
  });

  test('strikevann følger Palmers formel for L/kg', () {
    expect(strikeWaterTemp(ratio: 2.5, targetMashTemp: 67, grainTemp: 20),
        closeTo(74.7, 0.05));
    expect(strikeWaterTemp(ratio: 3, targetMashTemp: 67, grainTemp: 67), 67);
  });

  test('hydrometer: null korreksjon ved 20 °C, mer jo varmere', () {
    expect(hydrometerTempCorrection(1.050, 20), closeTo(1.050, 1e-9));
    expect(hydrometerTempCorrection(1.050, 30), closeTo(1.0526, 0.0005));
    expect(hydrometerTempCorrection(1.050, 60), closeTo(1.066, 0.0005));
    expect(hydrometerTempCorrection(1.050, 10), lessThan(1.050));
  });

  test('ABV og kalorier for et vanlig øl', () {
    expect(calculateABV(1.050, 1.010), closeTo(5.34, 0.01));
    expect(caloriesPer100ml(1.050, 1.010), closeTo(46.4, 0.5));
    expect(caloriesPer100ml(1.0, 1.0), closeTo(0, 0.1));
  });

  test('sprit fortynner også ølet', () {
    double mix(double abv, double l) => abvAfterSpirit(
        beerAbvPercent: 5,
        spiritLiters: l,
        spiritAbvPercent: abv,
        batchLiters: 20);
    expect(mix(40, 0.5), closeTo(5.854, 0.001));
    expect(mix(5, 3), closeTo(5, 1e-9));
    expect(mix(40, 0), 5);
  });

  test('karbonering og sukker', () {
    expect(forcedCarbPSI(4, 2.4), closeTo(10.8, 0.1));
    expect(residualCO2(20), closeTo(0.86, 0.01));
    expect(
        primingSucroseGrams(
            targetVolumes: 2.4, fermentTempC: 20, batchLiters: 20),
        closeTo(123, 1));
  });

  test('plato og SG er hverandres motsatte', () {
    for (final p in [2.0, 8.0, 12.4, 20.0]) {
      expect(sgToPlato(platoToSG(p)), closeTo(p, 0.05));
    }
  });

  group('batch-logg', () {
    test('retter OG fra refraktometer-feilen i 1.0.0', () {
      final og = brixToSG(12.4), fg = refractometerFGtoSG(12.4, 6.5);
      final broken = Batch(
        id: '1',
        number: 1,
        name: 'A',
        date: DateTime(2026),
        og: brixToSG(sgToPlato(12.4)),
        fg: fg,
        abv: calculateABV(og, fg),
      );
      expect(broken.og, lessThan(0));
      final r = Batch.listFromJson(Batch.listToJson([broken]));
      expect(r.damaged, isFalse);
      expect(r.batches.single.og, closeTo(og, 1e-9));
    });

    test('én ødelagt oppføring tar ikke med seg resten', () {
      final good = Batch(
          id: '1',
          number: 1,
          name: 'A',
          date: DateTime(2026),
          og: 1.05,
          fg: 1.01,
          abv: 5.3);
      final json = Batch.listToJson([good]).replaceFirst('[', '[{"id":"x"},');
      final r = Batch.listFromJson(json);
      expect(r.damaged, isTrue);
      expect(r.batches.single.og, 1.05);
      expect(Batch.listFromJson('tull').damaged, isTrue);
    });
  });

  test('whirlpool ved koketemperatur gir samme IBU som kok', () {
    expect(
        whirlpoolIbu(grams: 30, aa: 10, wortSG: 1.050, volumeLiters: 20,
            tempC: 100, standMinutes: 20),
        closeTo(
            ibuContribution(grams: 30, aa: 10, timeMins: 20, wortSG: 1.050,
                volumeLiters: 20),
            0.001));
  });
}
