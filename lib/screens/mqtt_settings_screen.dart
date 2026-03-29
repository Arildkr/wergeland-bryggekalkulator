import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/mqtt_provider.dart';
import '../services/mqtt_service.dart';
import '../theme.dart';

class MqttSettingsScreen extends StatefulWidget {
  const MqttSettingsScreen({super.key});

  @override
  State<MqttSettingsScreen> createState() => _MqttSettingsScreenState();
}

class _MqttSettingsScreenState extends State<MqttSettingsScreen> {
  late TextEditingController _brokerCtrl;
  late TextEditingController _portCtrl;
  late TextEditingController _userCtrl;
  late TextEditingController _passCtrl;
  late TextEditingController _prefixCtrl;
  late bool _enabled;
  bool _obscurePass = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final mqtt = context.read<MqttProvider>();
    _brokerCtrl = TextEditingController(text: mqtt.broker);
    _portCtrl = TextEditingController(text: mqtt.port.toString());
    _userCtrl = TextEditingController(text: mqtt.username);
    _passCtrl = TextEditingController(text: mqtt.password);
    _prefixCtrl = TextEditingController(text: mqtt.topicPrefix);
    _enabled = mqtt.enabled;
  }

  @override
  void dispose() {
    _brokerCtrl.dispose();
    _portCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();
    _prefixCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    await context.read<MqttProvider>().save(
          broker: _brokerCtrl.text.trim(),
          port: int.tryParse(_portCtrl.text) ?? 1883,
          username: _userCtrl.text.trim(),
          password: _passCtrl.text,
          topicPrefix: _prefixCtrl.text.trim(),
          enabled: _enabled,
        );
    if (mounted) {
      setState(() => _saving = false);
      final status = context.read<MqttProvider>().status;
      final ok = status == MqttConnectionStatus.connected;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_enabled
            ? (ok ? 'Koblet til MQTT-broker' : 'Tilkobling feilet')
            : 'MQTT deaktivert'),
        backgroundColor: ok || !_enabled ? AppTheme.surface : Colors.red[900],
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final mqtt = context.watch<MqttProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('MQTT-innstillinger'),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: AppTheme.amber))
                : const Text('Lagre',
                    style: TextStyle(color: AppTheme.amber)),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Status-badge
            _StatusBadge(status: mqtt.status, error: mqtt.lastError),
            const SizedBox(height: 20),

            // Aktiver-toggle
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(14),
              ),
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Aktiver MQTT',
                    style: TextStyle(color: Colors.white)),
                subtitle: const Text('Send varsler til Home Assistant',
                    style: TextStyle(color: Colors.white38, fontSize: 12)),
                value: _enabled,
                activeThumbColor: AppTheme.amber,
                onChanged: (v) => setState(() => _enabled = v),
              ),
            ),
            const SizedBox(height: 20),

            if (_enabled) ...[
              _SectionLabel('BROKER'),
              _Field(
                ctrl: _brokerCtrl,
                label: 'Adresse',
                hint: '192.168.1.100',
                helper: 'IP-adressen eller hostname til HA/Mosquitto',
              ),
              const SizedBox(height: 12),
              _Field(
                ctrl: _portCtrl,
                label: 'Port',
                hint: '1883',
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                helper: 'Standard: 1883 (eller 8883 for TLS)',
              ),
              const SizedBox(height: 20),
              _SectionLabel('AUTENTISERING (valgfritt)'),
              _Field(
                ctrl: _userCtrl,
                label: 'Brukernavn',
                hint: 'mqtt_user',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _passCtrl,
                obscureText: _obscurePass,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: 'Passord',
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 14),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePass
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      color: Colors.white38,
                      size: 20,
                    ),
                    onPressed: () =>
                        setState(() => _obscurePass = !_obscurePass),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              _SectionLabel('TOPIC'),
              _Field(
                ctrl: _prefixCtrl,
                label: 'Topic-prefix',
                hint: 'wergeland/brygger',
                helper:
                    'Timer-hendelser publiseres til {prefix}/timer/{event}',
              ),
              const SizedBox(height: 24),
              _HAGuide(),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final MqttConnectionStatus status;
  final String? error;

  const _StatusBadge({required this.status, this.error});

  @override
  Widget build(BuildContext context) {
    final (color, icon, text) = switch (status) {
      MqttConnectionStatus.connected => (
          const Color(0xFF81C784),
          Icons.wifi,
          'Tilkoblet'
        ),
      MqttConnectionStatus.connecting => (
          AppTheme.amber,
          Icons.sync,
          'Kobler til…'
        ),
      MqttConnectionStatus.error => (
          Colors.red[400]!,
          Icons.wifi_off,
          error ?? 'Feil'
        ),
      MqttConnectionStatus.disconnected => (
          Colors.white38,
          Icons.wifi_off_outlined,
          'Frakoblet'
        ),
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                style: TextStyle(
                    color: color, fontSize: 13, fontWeight: FontWeight.w500)),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;

  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text,
          style: const TextStyle(
              color: Colors.white38, fontSize: 11, letterSpacing: 1.5)),
    );
  }
}

class _Field extends StatelessWidget {
  final TextEditingController ctrl;
  final String label;
  final String hint;
  final String? helper;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;

  const _Field({
    required this.ctrl,
    required this.label,
    required this.hint,
    this.helper,
    this.keyboardType,
    this.inputFormatters,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: ctrl,
      style: const TextStyle(color: Colors.white),
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: helper,
        helperStyle:
            const TextStyle(color: Colors.white30, fontSize: 11),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
    );
  }
}

class _HAGuide extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.home_outlined, color: AppTheme.amber, size: 16),
              SizedBox(width: 8),
              Text('Home Assistant-oppsett',
                  style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13)),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'Legg til denne automatiseringen i HA:',
            style: TextStyle(color: Colors.white54, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.surfaceVariant,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const SelectableText(
              'trigger:\n'
              '  - platform: mqtt\n'
              '    topic: wergeland/brygger/timer/hendelse\n'
              'action:\n'
              '  - service: notify.mobile_app\n'
              '    data:\n'
              '      title: "Bryggekalkulator"\n'
              '      message: >\n'
              '        {{ trigger.payload_json.navn }}',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 11,
                fontFamily: 'monospace',
                height: 1.5,
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Topics som sendes:\n'
            '  • {prefix}/timer/start\n'
            '  • {prefix}/timer/hendelse  (ved hver tilsetning)\n'
            '  • {prefix}/timer/ferdig',
            style: TextStyle(color: Colors.white38, fontSize: 11, height: 1.6),
          ),
        ],
      ),
    );
  }
}
