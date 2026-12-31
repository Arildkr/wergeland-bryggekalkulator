import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

typedef ScheduledMessage = ({int id, DateTime at, String body});

/// Varsler for bryggedag-timeren. Kommende varsler overlates til Android, slik
/// at de kommer selv om skjermen er av eller appen er lukket.
class BrewNotifications {
  BrewNotifications._();
  static final instance = BrewNotifications._();

  static const _title = 'Bryggekalkulator';
  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'wergeland_timer',
      'Bryggedag-timer',
      channelDescription: 'Varsler fra Wergeland bryggekalkulator',
      importance: Importance.high,
      priority: Priority.high,
      category: AndroidNotificationCategory.alarm,
      playSound: true,
    ),
  );

  final _plugin = FlutterLocalNotificationsPlugin();

  /// Kjører kallene etter hverandre, så «avbryt alle» aldri kan komme etter
  /// planleggingen den skulle komme før.
  Future<void> _queue = Future.value();

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

  Future<void> init() async {
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _plugin.initialize(const InitializationSettings(android: android));
    await _android?.requestNotificationsPermission();
  }

  /// Om Android lar oss varsle på nøyaktig tidspunkt.
  Future<bool> canBeExact() async {
    try {
      return await _android?.canScheduleExactNotifications() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Åpner Android-innstillingen «Alarmer og påminnelser».
  Future<void> requestExact() async {
    try {
      await _android?.requestExactAlarmsPermission();
    } catch (e) {
      debugPrint('Kunne ikke be om nøyaktige varsler: $e');
    }
  }

  /// Erstatter alle planlagte varsler med [messages].
  Future<void> replaceAll(List<ScheduledMessage> messages) => _run(() async {
        await _plugin.cancelAll();
        if (messages.isEmpty) return;
        final mode = await canBeExact()
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle;
        for (final m in messages) {
          if (!m.at.isAfter(DateTime.now())) continue;
          await _plugin.zonedSchedule(
            m.id,
            _title,
            m.body,
            tz.TZDateTime.from(m.at, tz.UTC),
            _details,
            androidScheduleMode: mode,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
          );
        }
      });

  /// Viser et varsel nå, og avlyser et eventuelt planlagt med samme id.
  Future<void> showNow(int id, String body) => _run(() async {
        await _plugin.cancel(id);
        await _plugin.show(id, _title, body, _details);
      });

  Future<void> _run(Future<void> Function() job) =>
      _queue = _queue.then((_) => job()).catchError((Object e) {
        debugPrint('Varsel feilet: $e');
      });
}
