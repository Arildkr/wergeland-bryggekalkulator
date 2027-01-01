import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/mqtt_service.dart';

class MqttProvider extends ChangeNotifier {
  late final MqttService _service = MqttService(onChanged: notifyListeners);

  String _broker = '';
  int _port = 1883;
  String _username = '';
  String _password = '';
  String _topicPrefix = 'wergeland/brygger';
  bool _enabled = false;

  String get broker => _broker;
  int get port => _port;
  String get username => _username;
  String get password => _password;
  String get topicPrefix => _topicPrefix;
  bool get enabled => _enabled;

  MqttConnectionStatus get status => _service.status;
  String? get lastError => _service.lastError;
  bool get isConnected => _service.isConnected;

  /// Om hendelser skal sendes til Home Assistant.
  bool get active => _enabled && _broker.isNotEmpty;

  MqttConfig get _config => MqttConfig(
        broker: _broker,
        port: _port,
        username: _username,
        password: _password,
        topicPrefix: _topicPrefix,
      );

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _broker = prefs.getString('mqtt_broker') ?? '';
    _port = prefs.getInt('mqtt_port') ?? 1883;
    _username = prefs.getString('mqtt_username') ?? '';
    _password = prefs.getString('mqtt_password') ?? '';
    _topicPrefix =
        prefs.getString('mqtt_topic_prefix') ?? 'wergeland/brygger';
    _enabled = prefs.getBool('mqtt_enabled') ?? false;

    if (_enabled && _broker.isNotEmpty) {
      connect(); // kobler i bakgrunnen — blokkerer ikke oppstart
    }
  }

  Future<void> save({
    required String broker,
    required int port,
    required String username,
    required String password,
    required String topicPrefix,
    required bool enabled,
  }) async {
    _broker = broker;
    _port = port;
    _username = username;
    _password = password;
    _topicPrefix = topicPrefix;
    _enabled = enabled;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('mqtt_broker', broker);
    await prefs.setInt('mqtt_port', port);
    await prefs.setString('mqtt_username', username);
    await prefs.setString('mqtt_password', password);
    await prefs.setString('mqtt_topic_prefix', topicPrefix);
    await prefs.setBool('mqtt_enabled', enabled);

    notifyListeners();

    if (enabled && broker.isNotEmpty) {
      await connect();
    } else {
      _service.disconnect();
    }
  }

  Future<bool> connect() => _service.connect(_config);

  /// Kalles når appen åpnes, så vi ikke venter på neste forsøk.
  void retryNow() => _service.retryNow();

  /// Venter til hendelsene er kommet fram. Se [MqttService.drain].
  Future<bool> drain(Duration timeout) => _service.drain(timeout);

  void publishEvent({
    required String event,
    required String name,
    String? batchName,
    Map<String, dynamic> extra = const {},
  }) {
    if (!active) return;
    _service.publishTimerEvent(
      prefix: _topicPrefix,
      event: event,
      name: name,
      batchName: batchName,
      extra: extra,
    );
  }
}
