import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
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

  static const _ongoingId = 4;
  static const _wake = MethodChannel('wergeland/vaaken');

  final _plugin = FlutterLocalNotificationsPlugin();

  /// Om varsellinjen er en tjeneste som holder appen i gang.
  bool _serviceRunning = false;
  bool get keepsAlive => _serviceRunning;

  /// Kjører kallene etter hverandre, så «avbryt alle» aldri kan komme etter
  /// planleggingen den skulle komme før.
  Future<void> _queue = Future.value();

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

  Future<void> init() async {
    const android = AndroidInitializationSettings('ic_stat_brygg');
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

  /// Viser den faste varsellinjen med nedtelling til [until].
  ///
  /// Med [keepAlive] holdes appen i gang også når skjermen er av, slik at
  /// hendelser kan sendes til Home Assistant. Ellers er det bare en linje som
  /// Android teller ned selv, uten å bruke strøm.
  Future<void> showOngoing({
    required String title,
    required List<String> lines,
    DateTime? until,
    bool keepAlive = false,
  }) =>
      _run(() async {
        final left = until?.difference(DateTime.now());
        if (left != null && left <= Duration.zero) return;
        if (!keepAlive) await _stopService();
        final body = lines.join(' · '); // når varselet er slått sammen

        final details = AndroidNotificationDetails(
          'wergeland_pagaende',
          'Pågående brygg',
          channelDescription: 'Nedtelling så lenge timeren går',
          importance: Importance.low,
          priority: Priority.low,
          category: AndroidNotificationCategory.progress,
          ongoing: true,
          autoCancel: false,
          onlyAlertOnce: true,
          playSound: false,
          enableVibration: false,
          showWhen: until != null,
          when: until?.millisecondsSinceEpoch,
          usesChronometer: until != null,
          chronometerCountDown: until != null,
          styleInformation: BigTextStyleInformation(lines.join('\n')),
          timeoutAfter: keepAlive ? null : left?.inMilliseconds,
        );
        if (keepAlive) {
          try {
            await _android?.startForegroundService(
              _ongoingId,
              title,
              body,
              notificationDetails: details,
              startType: AndroidServiceStartType.startNotSticky,
              foregroundServiceTypes: {
                AndroidServiceForegroundType.foregroundServiceTypeConnectedDevice
              },
            );
            final first = !_serviceRunning;
            _serviceRunning = true;
            await _wake.invokeMethod<void>('hold',
                (left ?? Duration.zero).inMilliseconds + 180000);
            // Appen krasjer hvis tjenesten stoppes før Android har startet den
            if (first) {
              await Future<void>.delayed(const Duration(milliseconds: 500));
            }
            return;
          } catch (e) {
            debugPrint('Kunne ikke holde appen i gang: $e');
            if (_serviceRunning) return;
          }
        }
        await _plugin.show(
            _ongoingId, title, body, NotificationDetails(android: details));
      });

  Future<void> hideOngoing() => _run(() async {
        await _stopService();
        await _plugin.cancel(_ongoingId);
      });

  Future<void> _stopService() async {
    if (!_serviceRunning) return;
    _serviceRunning = false;
    await _android?.stopForegroundService();
    try {
      await _wake.invokeMethod<void>('release');
    } catch (e) {
      debugPrint('Kunne ikke slippe strømlåsen: $e');
    }
  }

  Future<void> _run(Future<void> Function() job) =>
      _queue = _queue.then((_) => job()).catchError((Object e) {
        debugPrint('Varsel feilet: $e');
      });
}
