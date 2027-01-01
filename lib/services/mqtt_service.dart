import 'dart:async';
import 'dart:convert';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';

enum MqttConnectionStatus { disconnected, connecting, connected, error }

class MqttConfig {
  final String broker;
  final int port;
  final String username;
  final String password;
  final String topicPrefix;

  const MqttConfig({
    required this.broker,
    required this.port,
    required this.username,
    required this.password,
    this.topicPrefix = 'wergeland/brygger',
  });
}

/// En melding som venter på kvittering fra serveren.
class _Outgoing {
  final String topic;
  final String payload;
  final DateTime createdAt = DateTime.now();

  /// Meldingsnummeret i forbindelsen den sist ble sendt på.
  int? sentAs;

  _Outgoing(this.topic, this.payload);
}

/// Holder forbindelsen til MQTT-serveren.
///
/// Brytes den, prøver vi på nytt til vi får kontakt. En hendelse ligger i kø
/// til serveren har kvittert, så et kort brudd ikke gjør at den går tapt.
class MqttService {
  MqttService({
    this.onChanged,
    this.retryDelays = const [
      Duration(seconds: 2),
      Duration(seconds: 5),
      Duration(seconds: 10),
      Duration(seconds: 30),
    ],
    this.ackTimeout = const Duration(seconds: 10),
    this.maxAge = const Duration(minutes: 2),
  });

  final void Function()? onChanged;

  /// Ventetid mellom forsøkene. Den siste gjentas.
  final List<Duration> retryDelays;

  /// Uten kvittering innen denne tiden regnes forbindelsen som død.
  final Duration ackTimeout;

  /// Eldre hendelser sendes ikke. De skal ikke utløse automasjoner i Home
  /// Assistant lenge etter at de skjedde.
  final Duration maxAge;

  MqttServerClient? _client;
  MqttConnectionStatus _status = MqttConnectionStatus.disconnected;
  String? _lastError;

  /// Null når vi ikke skal være tilkoblet.
  MqttConfig? _config;
  int _failures = 0;
  Timer? _retryTimer;
  Timer? _ackTimer;
  final _outbox = <_Outgoing>[];

  MqttConnectionStatus get status => _status;
  String? get lastError => _lastError;
  bool get isConnected => _status == MqttConnectionStatus.connected;

  /// Kobler til, og holder forbindelsen ved like til [disconnect] kalles.
  /// Svarer på om det første forsøket lyktes.
  Future<bool> connect(MqttConfig config) {
    _config = config;
    _failures = 0;
    return _open();
  }

  /// Prøver med en gang i stedet for å vente på neste forsøk.
  void retryNow() {
    if (_config == null ||
        _status == MqttConnectionStatus.connected ||
        _status == MqttConnectionStatus.connecting) {
      return;
    }
    _failures = 0;
    _open();
  }

  void disconnect() {
    _config = null;
    _outbox.clear();
    _close();
    _setStatus(MqttConnectionStatus.disconnected);
  }

  Future<bool> _open() async {
    final config = _config;
    if (config == null) return false;
    _close();
    _lastError = null;
    _setStatus(MqttConnectionStatus.connecting);

    final clientId =
        'wergeland_brygger_${DateTime.now().millisecondsSinceEpoch}';
    final client = MqttServerClient.withPort(
      config.broker,
      clientId,
      config.port,
      maxConnectionAttempts: 1,
    );
    _client = client;
    client.logging(on: false);
    client.keepAlivePeriod = 30;
    client.disconnectOnNoResponsePeriod = 10;
    client.connectTimeoutPeriod = 5000;
    client.onDisconnected = () {
      if (identical(_client, client) && isConnected) {
        _lost(MqttConnectionStatus.disconnected);
      }
    };

    final connMsg = MqttConnectMessage()
        .withClientIdentifier(clientId)
        .startClean()
        .withWillQos(MqttQos.atLeastOnce);
    if (config.username.isNotEmpty) {
      connMsg.authenticateAs(config.username, config.password);
    }
    client.connectionMessage = connMsg;

    String error;
    try {
      await client.connect();
      // Et nyere forsøk, eller en frakobling, har overtatt
      if (!identical(_client, client)) {
        client.disconnect();
        return false;
      }
      if (client.connectionStatus?.state == MqttConnectionState.connected) {
        _failures = 0;
        client.published?.listen(_onAcknowledged);
        _setStatus(MqttConnectionStatus.connected);
        _sendQueued();
        return true;
      }
      error = 'Tilkobling feilet: ${client.connectionStatus?.returnCode}';
    } catch (e) {
      error = e.toString();
    }
    if (!identical(_client, client)) return false;

    final code = client.connectionStatus?.returnCode;
    if (code == MqttConnectReturnCode.badUsernameOrPassword ||
        code == MqttConnectReturnCode.notAuthorized) {
      // Hjelper ikke å prøve igjen før innstillingene er endret
      _lastError = 'Feil brukernavn eller passord';
      _close();
      _setStatus(MqttConnectionStatus.error);
      return false;
    }
    _lastError = error;
    _lost(MqttConnectionStatus.error);
    return false;
  }

  void _lost(MqttConnectionStatus status) {
    _close();
    final i = _failures < retryDelays.length ? _failures : retryDelays.length - 1;
    _failures++;
    _retryTimer = Timer(retryDelays[i], _open);
    _setStatus(status);
  }

  void _close() {
    _retryTimer?.cancel();
    _retryTimer = null;
    _ackTimer?.cancel();
    _ackTimer = null;
    final old = _client;
    _client = null; // først, så onDisconnected ikke tolkes som et brudd
    try {
      old?.disconnect();
    } catch (_) {
      // Forbindelsen var allerede borte
    }
    for (final m in _outbox) {
      m.sentAs = null;
    }
  }

  void _setStatus(MqttConnectionStatus status) {
    _status = status;
    onChanged?.call();
  }

  // ── Sending ────────────────────────────────────────────────────────────────

  void _sendQueued() {
    _dropExpired();
    final client = _client;
    if (!isConnected || client == null) return;
    try {
      for (final m in _outbox.where((m) => m.sentAs == null).toList()) {
        final builder = MqttClientPayloadBuilder()..addUTF8String(m.payload);
        m.sentAs = client.publishMessage(
            m.topic, MqttQos.atLeastOnce, builder.payload!);
      }
    } catch (e) {
      _lastError = e.toString();
      if (identical(_client, client)) _lost(MqttConnectionStatus.disconnected);
      return;
    }
    if (_outbox.isEmpty) return;
    _ackTimer ??= Timer(ackTimeout, () {
      _ackTimer = null;
      _dropExpired();
      if (_outbox.isNotEmpty) _lost(MqttConnectionStatus.disconnected);
    });
  }

  void _onAcknowledged(MqttPublishMessage message) {
    final id = message.variableHeader?.messageIdentifier;
    _outbox.removeWhere((m) => m.sentAs == id);
    if (_outbox.isEmpty) {
      _ackTimer?.cancel();
      _ackTimer = null;
    }
  }

  void _dropExpired() {
    final now = DateTime.now();
    _outbox.removeWhere((m) => now.difference(m.createdAt) > maxAge);
  }

  /// Venter til alt er kvittert, for gammelt, eller [timeout] er gått.
  /// Svarer på om køen ble tom.
  Future<bool> drain(Duration timeout) async {
    final end = DateTime.now().add(timeout);
    while (true) {
      _dropExpired();
      if (_outbox.isEmpty) return true;
      if (_config == null || DateTime.now().isAfter(end)) return false;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  /// Sender timer-hendelse til HA
  void publishTimerEvent({
    required String prefix,
    required String event,
    required String name,
    String? batchName,
    Map<String, dynamic> extra = const {},
  }) {
    if (_config == null) return;
    _outbox.add(_Outgoing(
      '$prefix/timer/$event',
      jsonEncode({
        'event': event,
        'navn': name,
        'batch': batchName ?? '',
        'tidspunkt': DateTime.now().toIso8601String(),
        ...extra,
      }),
    ));
    _sendQueued();
  }
}
