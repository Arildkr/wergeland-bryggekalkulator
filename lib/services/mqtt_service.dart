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

class MqttService {
  MqttServerClient? _client;
  MqttConnectionStatus _status = MqttConnectionStatus.disconnected;
  String? _lastError;
  MqttConfig? _lastConfig;
  bool _shouldReconnect = false;

  MqttConnectionStatus get status => _status;
  String? get lastError => _lastError;
  bool get isConnected => _status == MqttConnectionStatus.connected;

  Future<bool> connect(MqttConfig config) async {
    await disconnect();

    _status = MqttConnectionStatus.connecting;
    _lastError = null;

    final clientId =
        'wergeland_brygger_${DateTime.now().millisecondsSinceEpoch}';

    _client = MqttServerClient.withPort(
      config.broker,
      clientId,
      config.port,
    );
    _client!.logging(on: false);
    _client!.keepAlivePeriod = 60;
    _client!.connectTimeoutPeriod = 5000;
    _lastConfig = config;
    _shouldReconnect = true;
    _client!.onDisconnected = _onDisconnected;

    final connMsg = MqttConnectMessage()
        .withClientIdentifier(clientId)
        .startClean()
        .withWillQos(MqttQos.atLeastOnce);

    if (config.username.isNotEmpty) {
      connMsg.authenticateAs(config.username, config.password);
    }

    _client!.connectionMessage = connMsg;

    try {
      await _client!.connect();
      if (_client!.connectionStatus?.state ==
          MqttConnectionState.connected) {
        _status = MqttConnectionStatus.connected;
        return true;
      } else {
        _lastError =
            'Tilkobling feilet: ${_client!.connectionStatus?.returnCode}';
        _status = MqttConnectionStatus.error;
        return false;
      }
    } catch (e) {
      _lastError = e.toString();
      _status = MqttConnectionStatus.error;
      _client = null;
      return false;
    }
  }

  void _onDisconnected() {
    _status = MqttConnectionStatus.disconnected;
    if (_shouldReconnect && _lastConfig != null) {
      Future.delayed(const Duration(seconds: 10), () {
        if (_shouldReconnect && _lastConfig != null) {
          connect(_lastConfig!);
        }
      });
    }
  }

  Future<void> disconnect() async {
    _shouldReconnect = false;
    _client?.disconnect();
    _client = null;
    _status = MqttConnectionStatus.disconnected;
  }

  /// Publiserer en MQTT-melding
  void publish(
    String topic,
    Map<String, dynamic> payload, {
    MqttQos qos = MqttQos.atLeastOnce,
    bool retain = false,
  }) {
    if (!isConnected || _client == null) return;

    final builder = MqttClientPayloadBuilder();
    builder.addString(jsonEncode(payload));

    _client!.publishMessage(topic, qos, builder.payload!, retain: retain);
  }

  /// Sender timer-hendelse til HA
  void publishTimerEvent({
    required String prefix,
    required String event,
    required String name,
    String? batchName,
    Map<String, dynamic> extra = const {},
  }) {
    final topic = '$prefix/timer/$event';
    publish(topic, {
      'event': event,
      'navn': name,
      'batch': batchName ?? '',
      'tidspunkt': DateTime.now().toIso8601String(),
      ...extra,
    });
  }
}
