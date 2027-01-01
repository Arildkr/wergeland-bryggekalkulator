import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalkulator/services/mqtt_service.dart';

/// En enkel MQTT-server som kan falle ut og komme tilbake.
class FakeBroker {
  ServerSocket? _server;
  final _sockets = <Socket>[];
  final received = <Map<String, dynamic>>[];
  int connects = 0;
  int connackCode = 0;

  /// Tar imot, men kvitterer ikke: som en forbindelse som er død uten at
  /// telefonen vet det.
  bool silent = false;

  Future<int> start([int port = 0]) async {
    final server =
        _server = await ServerSocket.bind(InternetAddress.loopbackIPv4, port);
    server.listen((s) {
      _sockets.add(s);
      var buf = <int>[];
      s.listen((d) {
        buf = [...buf, ...d];
        while (true) {
          final used = _handle(s, buf);
          if (used == 0) break;
          buf = buf.sublist(used);
        }
      }, onError: (_) {}, onDone: s.destroy);
      s.done.catchError((_) {});
    });
    return server.port;
  }

  int _handle(Socket s, List<int> b) {
    if (b.length < 2) return 0;
    var i = 1, len = 0, mul = 1;
    while (true) {
      if (i >= b.length) return 0;
      final x = b[i++];
      len += (x & 127) * mul;
      mul *= 128;
      if (x < 128) break;
    }
    if (b.length < i + len) return 0;
    final p = Uint8List.fromList(b.sublist(i, i + len));
    switch (b[0] >> 4) {
      case 1:
        connects++;
        s.add([0x20, 2, 0, connackCode]);
      case 3 when !silent:
        final t = p[0] * 256 + p[1];
        received.add(jsonDecode(utf8.decode(p.sublist(4 + t))));
        s.add([0x40, 2, p[2 + t], p[3 + t]]);
      case 12 when !silent:
        s.add([0xd0, 0]);
    }
    return i + len;
  }

  Future<void> stop() async {
    await _server?.close();
    for (final s in _sockets) {
      s.destroy();
    }
    _sockets.clear();
  }
}

void main() {
  late FakeBroker broker;
  late MqttService service;

  MqttService create({Duration maxAge = const Duration(minutes: 2)}) =>
      MqttService(
        retryDelays: const [Duration(milliseconds: 100)],
        ackTimeout: const Duration(milliseconds: 300),
        maxAge: maxAge,
      );

  MqttConfig config(int port) => MqttConfig(
      broker: '127.0.0.1', port: port, username: 'brygger', password: 'x');

  void send(String name) =>
      service.publishTimerEvent(prefix: 'p', event: 'hendelse', name: name);

  Future<void> until(bool Function() ok) async {
    final end = DateTime.now().add(const Duration(seconds: 8));
    while (!ok()) {
      if (DateTime.now().isAfter(end)) fail('Skjedde ikke innen 8 sekunder');
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  List<Object?> names() => [for (final m in broker.received) m['navn']];

  setUp(() {
    broker = FakeBroker();
    service = create();
  });
  tearDown(() async {
    service.disconnect();
    await broker.stop();
  });

  test('sender hendelser med norske bokstaver', () async {
    expect(await service.connect(config(await broker.start())), isTrue);
    send('Humle på kjøling æøå');
    expect(await service.drain(const Duration(seconds: 3)), isTrue);
    expect(names(), ['Humle på kjøling æøå']);
  });

  test('prøver til serveren svarer, og sender det som ventet', () async {
    final port = await broker.start();
    await broker.stop();
    expect(await service.connect(config(port)), isFalse);
    send('Humle');
    await Future<void>.delayed(const Duration(milliseconds: 500));
    await broker.start(port);
    await until(() => names().isNotEmpty);
    expect(service.isConnected, isTrue);
    expect(names(), ['Humle']);
  });

  test('kobler til igjen etter flere brudd', () async {
    final port = await broker.start();
    await service.connect(config(port));
    for (final name in ['en', 'to']) {
      await broker.stop();
      await until(() => !service.isConnected);
      send(name);
      await broker.start(port);
      await until(() => names().contains(name));
    }
    expect(names(), ['en', 'to']);
  });

  test('uten kvittering kobles det til på nytt og sendes igjen', () async {
    await service.connect(config(await broker.start()));
    broker.silent = true;
    send('Humle');
    await until(() => broker.connects > 1);
    broker.silent = false;
    await until(() => names().isNotEmpty);
    expect(await service.drain(const Duration(seconds: 3)), isTrue);
    expect(names(), ['Humle']);
  });

  test('gamle hendelser sendes ikke', () async {
    service = create(maxAge: const Duration(milliseconds: 200));
    final port = await broker.start();
    await broker.stop();
    await service.connect(config(port));
    send('gammel');
    await Future<void>.delayed(const Duration(milliseconds: 400));
    await broker.start(port);
    await until(() => service.isConnected);
    send('ny');
    await until(() => names().isNotEmpty);
    expect(names(), ['ny']);
  });

  test('feil passord prøves ikke om og om igjen', () async {
    broker.connackCode = 5;
    expect(await service.connect(config(await broker.start())), isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(broker.connects, 1);
    expect(service.status, MqttConnectionStatus.error);
    expect(service.lastError, contains('passord'));
  });

  test('frakobling stopper forsøkene', () async {
    final port = await broker.start();
    await broker.stop();
    await service.connect(config(port));
    service.disconnect();
    await broker.start(port);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(broker.connects, 0);
    expect(service.status, MqttConnectionStatus.disconnected);
  });
}
