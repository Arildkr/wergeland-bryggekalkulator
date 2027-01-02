import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalkulator/main.dart';
import 'package:kalkulator/models/batch.dart';
import 'package:kalkulator/providers/batch_provider.dart';
import 'package:kalkulator/providers/mqtt_provider.dart';
import 'package:kalkulator/providers/settings_provider.dart';
import 'package:kalkulator/widgets/shell_tab.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late BatchProvider batches;
  String? file; // det Android-filvelgeren lagret

  setUpAll(() async {
    final font = File('${Platform.environment['FLUTTER_ROOT']}'
        '/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf');
    final bytes = await font.readAsBytes();
    await (FontLoader('Roboto')
          ..addFont(Future.value(ByteData.sublistView(bytes))))
        .load();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    shellTab.value = 0;
    file = null;
    batches = BatchProvider();
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    m.setMockMethodCallHandler(
        const MethodChannel('dexterous.com/flutter/local_notifications'),
        (c) async => c.method == 'canScheduleExactNotifications' ? true : null);
    m.setMockMethodCallHandler(const MethodChannel('wergeland/filer'),
        (c) async {
      if (c.method == 'open') return file;
      file = c.arguments['text'] as String;
      return true;
    });
  });

  Future<void> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(providers: [
      ChangeNotifierProvider(create: (_) => SettingsProvider()),
      ChangeNotifierProvider.value(value: batches),
      ChangeNotifierProvider(create: (_) => MqttProvider()),
    ], child: const WergelandApp()));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  testWidgets('et brygg følger med fra start til timer', (tester) async {
    await start(tester);
    await tap(tester, find.text('Nytt brygg').first);
    await tester.enterText(find.widgetWithText(TextField, 'Navn'), 'Pale');
    await tap(tester, find.text('25'));
    await tap(tester, find.text('1.060'));
    await tap(tester, find.text('Opprett brygg'));
    expect(batches.active!.volumeL, 25);
    expect(find.text('Brygg #1'), findsOneWidget);

    // Humle: tallene kommer fra brygget, og lagres der
    await tap(tester, find.text('Humle'));
    expect(find.text('1.060'), findsWidgets);
    expect(find.text('Ikke lagret ennå'), findsOneWidget);
    await tap(tester, find.text('Lagre'));
    expect(find.text('Lagret i brygget'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 tilsetning'), findsOneWidget);

    // Endring uten lagring gir spørsmål
    await tap(tester, find.text('Gjærmengde'));
    await tap(tester, find.text('40'));
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Lagre endringene?'), findsOneWidget);
    await tap(tester, find.text('Ikke lagre'));
    expect(batches.active!.volumeL, 25);
    expect(find.text('BRYGGEDAG'), findsOneWidget);

    for (final title in [
      'Meskevann og skyllevann',
      'Vannjustering',
      'Karbonering',
      'Gjærmengde',
    ]) {
      await tap(tester, find.text(title));
      await tap(tester, find.text('Lagre'));
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
    }
    expect(find.textContaining('meskevann ·'), findsOneWidget);
    expect(batches.active!.yeastType, 'ale');

    await tap(tester, find.text('Til bryggedagstimeren'));
    expect(shellTab.value, 1);
    expect(find.text('Humle 1 30 g (60 min)'), findsOneWidget);
    expect(find.text('Humlen er hentet fra Pale.'), findsOneWidget);
    await tap(tester, find.text('Start koking'));
    expect(batches.active!.phase, BatchPhase.fermenting);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('kalkulatoren kan brukes uten brygget', (tester) async {
    await batches.createBrew(name: 'Pale', style: '', volumeL: 25, og: 1.06);
    await start(tester);
    await tester.scrollUntilVisible(find.text('Gjærmengde'), 200);
    await tap(tester, find.text('Gjærmengde'));
    await tap(tester, find.byTooltip('Regn uten brygget'));
    await tap(tester, find.text('40'));
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Lagre endringene?'), findsNothing);
    expect(batches.active!.volumeL, 25);
  });

  testWidgets('gjæringslogg med kurve og beskjed', (tester) async {
    final b =
        await batches.createBrew(name: 'Pale', style: '', volumeL: 20, og: 1.05);
    final now = DateTime.now();
    await batches.change(
        b.id,
        (b) => b
                .copyWith(brewedAt: now.subtract(const Duration(days: 9)))
                .withReadings([
              for (final (d, sg) in [(6, 1.020), (3, 1.010)])
                Reading(
                    id: '$d',
                    at: now.subtract(Duration(days: d)),
                    sg: sg,
                    tempC: 19.5),
            ]));
    await start(tester);
    await tap(tester, find.text('Pale'));
    expect(find.textContaining('Vent til SG har stått'), findsOneWidget);
    await tap(tester, find.text('Ny måling'));
    await tap(tester, find.text('Lagre måling'));
    expect(batches.active!.readings, hasLength(3));
    expect(find.textContaining('ser ferdig ut'), findsOneWidget);
    expect(find.text('Temperatur'), findsOneWidget);
    await tap(tester, find.text('Bruk 1.010 som FG'));
    expect(batches.active!.abv, closeTo(5.34, 0.01));
    expect(find.text('Gjæringen er avsluttet.'), findsOneWidget);
  });

  testWidgets('sikkerhetskopi lagres og hentes', (tester) async {
    await batches.createBrew(name: 'Pale', style: '', volumeL: 20, og: 1.05);
    await start(tester);
    Future<void> menu(String item) async {
      await tap(tester, find.byTooltip('Flere valg'));
      await tap(tester, find.text(item));
    }

    await tap(tester, find.text('Brygglogg'));
    await menu('Lagre sikkerhetskopi');
    expect(file, contains('Pale'));
    await batches.deleteBatch(batches.batches.single.id);
    await tester.pumpAndSettle();
    await menu('Hent fra sikkerhetskopi');
    await tap(tester, find.text('Legg til'));
    expect(batches.batches.single.name, 'Pale');
    file = 'tull';
    await menu('Hent fra sikkerhetskopi');
    expect(find.textContaining('ikke en sikkerhetskopi'), findsOneWidget);
  });

  testWidgets('målinger fra ABV-kalkulatoren lagres i brygget',
      (tester) async {
    await batches.createBrew(name: 'Pale', style: '', volumeL: 20, og: 1.06);
    await start(tester);
    await tap(tester, find.text('ABV-kalkulator'));
    await tap(tester, find.byTooltip('Lagre brygg'));
    expect(find.textContaining('OG 1.060 og FG 1.010'), findsOneWidget);
    await tap(tester, find.text('Lagre'));
    expect(batches.batches.single.abv, closeTo(6.77, 0.01));
  });

  testWidgets('egne tilsetninger i timeren overskrives ikke', (tester) async {
    await start(tester);
    await tap(tester, find.text('Timer'));
    await tap(tester, find.byIcon(Icons.close).first);
    final b =
        await batches.createBrew(name: 'Pale', style: '', volumeL: 20, og: 1.05);
    await batches.change(
        b.id,
        (b) => b.copyWith(hops: const [
              Hop(name: 'Citra', grams: 30, aa: 12, minutes: 10)
            ]));
    await tester.pumpAndSettle();
    expect(find.text('Humle (15 min)'), findsOneWidget);
    await tap(tester, find.text('Hent humle fra Pale'));
    expect(find.text('Citra 30 g (10 min)'), findsOneWidget);
    expect(find.text('Humle (15 min)'), findsNothing);
  });
}
