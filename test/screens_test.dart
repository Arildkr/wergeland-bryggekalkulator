import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalkulator/providers/batch_provider.dart';
import 'package:kalkulator/providers/mqtt_provider.dart';
import 'package:kalkulator/providers/settings_provider.dart';
import 'package:kalkulator/screens/abv_screen.dart';
import 'package:kalkulator/screens/ibu_screen.dart';
import 'package:kalkulator/screens/pitch_screen.dart';
import 'package:kalkulator/screens/spirit_screen.dart';
import 'package:kalkulator/screens/timer_screen.dart';
import 'package:kalkulator/screens/water_salt_screen.dart';
import 'package:kalkulator/screens/water_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final calls = <MethodCall>[];
  late BatchProvider batches;

  // Testskriften er mye bredere enn Roboto og gir falske overflyt-feil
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
    calls.clear();
    batches = BatchProvider();
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('dexterous.com/flutter/local_notifications'),
            (c) async {
      calls.add(c);
      return c.method == 'canScheduleExactNotifications' ? true : null;
    });
  });

  Future<void> show(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(360, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ChangeNotifierProvider.value(value: batches),
        ChangeNotifierProvider(create: (_) => MqttProvider()),
      ],
      child: MaterialApp(home: screen),
    ));
    await tester.pump();
    await tester.pump();
  }

  testWidgets('IBU-skjermen viser et realistisk tall', (tester) async {
    await show(tester, const IbuScreen());
    expect(find.text('35.6'), findsOneWidget);
  });

  testWidgets('skjermene fra 1.1 får plass på smal skjerm', (tester) async {
    await show(tester, const PitchScreen());
    expect(find.textContaining('milliarder'), findsWidgets);
    await show(tester, const WaterSaltScreen());
    await tester.tap(find.text('Juster saltmengder manuelt'));
    await tester.pumpAndSettle();
    await show(tester, const WaterScreen());
    await show(tester, const IbuScreen());
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
  });

  testWidgets('refraktometer i SG og i Plato gir samme korrigerte FG',
      (tester) async {
    await show(tester, const AbvScreen());
    await tester.tap(find.textContaining('Refrakto'));
    await tester.pumpAndSettle();
    expect(find.textContaining('avlest SG'), findsOneWidget);
    String fg() => (tester
            .widget<Text>(find.textContaining('Korrigert FG'))
            .data!)
        .split(' SG')
        .first;
    final sg = fg();
    await tester.tap(find.text('°Plato'));
    await tester.pumpAndSettle();
    expect(find.textContaining('avlest Brix'), findsOneWidget);
    final tall = RegExp(r'[\d.]+');
    expect(double.parse(tall.firstMatch(fg())![0]!),
        closeTo(double.parse(tall.firstMatch(sg)![0]!), 0.0011));
  });

  testWidgets('tall kan skrives inn', (tester) async {
    await show(tester, const IbuScreen());
    Future<void> type(String shown, String text) async {
      await tester.tap(find.text(shown).first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), text);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }

    await type('1.050', '1,052');
    expect(find.text('1.052'), findsOneWidget);
    await type('1.052', '1063');
    expect(find.text('1.063'), findsOneWidget);
    await type('10.0', '12,7');
    expect(find.text('12.7'), findsOneWidget);
    // Utenfor området: feilmelding, og verdien står
    await type('1.063', '5');
    expect(find.textContaining('Skriv et tall fra 1,020'), findsOneWidget);
    await tester.tap(find.text('Avbryt'));
    await tester.pumpAndSettle();
    expect(find.text('1.063'), findsOneWidget);
  });

  testWidgets('springvann endrer saltforslaget og huskes', (tester) async {
    await show(tester, const WaterSaltScreen());
    expect(find.text('4.0 g'), findsOneWidget); // kalsiumklorid
    await tester.tap(find.textContaining('Vannet ditt'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Klorid (Cl)'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '150');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('4.0 g'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await show(tester, const WaterSaltScreen());
    await tester.pumpAndSettle();
    expect(find.text('Vannet ditt: egne verdier'), findsOneWidget);
  });

  testWidgets('spritskjermen viser ny alkoholprosent', (tester) async {
    await show(tester, const SpiritScreen());
    expect(find.text('5.85 %'), findsOneWidget);
  });

  testWidgets('refraktometer lagrer riktig OG, også etter enhetsbytte',
      (tester) async {
    await show(tester, const AbvScreen());
    await tester.tap(find.textContaining('Refrakto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('°Plato'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SG').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Lagre brygg'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lagre'));
    await tester.pumpAndSettle();
    expect(batches.batches.single.og, closeTo(1.050, 0.0005));
  });

  testWidgets('timeren planlegger varsler i Android og gjenopptas',
      (tester) async {
    var now = DateTime.now();
    await show(tester, TimerScreen(now: () => now));
    calls.clear();
    await tester.tap(find.text('Start koking'));
    await tester.pump();
    await tester.pump();

    final scheduled = calls.where((c) => c.method == 'zonedSchedule').toList();
    expect([for (final c in scheduled) c.arguments['body']],
        ['Humle (15 min)', 'Humle (5 min)', startsWith('Koking ferdig')]);
    expect(scheduled.first.arguments['platformSpecifics']['scheduleMode'],
        'exactAllowWhileIdle');
    // Tilsetningen ved kokestart vises med en gang, etter opprydningen
    final shown = calls.where((c) => c.method == 'show').toList();
    expect([for (final c in shown) c.arguments['body']],
        contains('Humle (60 min)'));
    // Varsellinjen teller ned til kokeslutt, uten å holde appen i gang
    final line = shown.last.arguments;
    final look = line['platformSpecifics'];
    expect(line['title'], 'Koking');
    expect((line['body'] as String).split(' · '), [
      startsWith('Humle (15 min) kl. '),
      startsWith('Humle (5 min) kl. '),
      startsWith('Ferdig kl. '),
    ]);
    expect(look['ongoing'], isTrue);
    expect(look['chronometerCountDown'], isTrue);
    expect(look['when'],
        now.add(const Duration(minutes: 60)).millisecondsSinceEpoch);
    expect(calls.where((c) => c.method == 'startForegroundService'), isEmpty);

    // Appen lukkes helt og åpnes 20 minutter senere
    await tester.pumpWidget(const SizedBox());
    now = now.add(const Duration(minutes: 20));
    await show(tester, TimerScreen(now: () => now));
    expect(find.text('40:00'), findsOneWidget);

    calls.clear();
    await tester.tap(find.text('Pause'));
    await tester.pump();
    await tester.pump();
    now = now.add(const Duration(minutes: 5));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('40:00'), findsOneWidget);
    expect(calls.last.method, 'cancel'); // varsellinjen er borte i pausen
    expect(calls.last.arguments['id'], line['id']);
    await tester.pumpWidget(const SizedBox());
  });
}
