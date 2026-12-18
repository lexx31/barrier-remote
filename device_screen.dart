// Вкладка «Пульт»: подключение по BLE, статус, захват кода, синхронизация
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../models.dart';
import '../services/cloud.dart';
import '../services/ble.dart';
import '../services/session.dart';
import 'revoked_screen.dart';

class DeviceScreen extends StatefulWidget {
  const DeviceScreen({super.key});
  @override
  State<DeviceScreen> createState() => _DeviceScreenState();
}

class _DeviceScreenState extends State<DeviceScreen> {
  String status = 'Пульт не подключён';
  Map<String, String> info = {};
  bool busy = false;
  bool scanning = false;

  Future<void> connectFlow() async {
    if (busy) return;
    setState(() { busy = true; scanning = true; status = 'Поиск пульта (BR-...) — включите пульт тумблером'; });
    try {
      ScanResult? found;
      await for (final s in Ble.i.scanForRemotes()) { found = s; break; }
      if (found == null) { setState(() { status = 'Пульт не найден. Подойдите ближе и попробуйте снова.'; }); return; }
      final nm = found.advertisementData.advName;
      setState(() => status = 'Подключение к ${nm.isEmpty ? 'пульту' : nm}...');
      await Ble.i.connect(found.device);
      info = await Ble.i.info();
      // авто-выдача свежей аренды (и проверка доступа)
      try {
        final id = info['id'] ?? '';
        final (tok, exp) = await Cloud.i.issueLease(id);
        await Ble.i.lease(tok, exp, DateTime.now().millisecondsSinceEpoch ~/ 1000);
        setState(() => status = 'Подключено, доступ подтверждён');
      } on AccessRevoked {
        if (!mounted) return;
        Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const RevokedScreen()), (_) => false);
        return;
      }
      await Session.i.syncToDevice();
      info = await Ble.i.info();
      setState(() {});
    } catch (e) {
      setState(() => status = 'Ошибка: $e');
    } finally {
      setState(() { busy = false; scanning = false; });
    }
  }

  Future<void> captureAndUpload() async {
    if (busy) return;
    setState(() { busy = true; status = 'Ожидание кода: поднесите ПУЛЬТ ШЛАГБАУМА к устройству (5-20 см) и нажмите кнопку на нём...'; });
    try {
      final res = await Ble.i.capture();
      if (res == null) { setState(() => status = 'Код не пойман. Попробуйте ещё раз, ближе к пульту шлагбаума.'); return; }
      final (freq, levels, durs) = res;
      // создать шлагбаум с этим кодом
      final nameCtrl = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Новый шлагбаум'),
          content: TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Название (напр. «КПП-2, выезд»)')),
          actions: [TextButton(onPressed: () => Navigator.pop(_, false), child: const Text('Отмена')),
                    FilledButton(onPressed: () => Navigator.pop(_, true), child: const Text('Сохранить в облако'))],
        ),
      );
      if (ok != true) { setState(() { status = 'Захваченный код не сохранён.'; }); return; }
      final b = await Cloud.i.addBarrier(
        nameCtrl.text.isEmpty ? 'Шлагбаум' : nameCtrl.text.trim(), null, null,
        CodeData(freqHz: freq, levels: levels, durations: durs), 'Захвачено пультом');
      Session.i.barriers.add(b);
      setState(() => status = 'Шлагбаум «${b.name}» сохранён в облаке. У других сотрудников появится после «Обновить».');
    } catch (e) {
      setState(() => status = 'Ошибка: $e');
    } finally {
      setState(() => busy = false);
    }
  }

  Future<void> syncNow() async {
    if (busy) return;
    setState(() { busy = true; status = 'Синхронизация кодов с пультом...'; });
    try {
      final r = await Session.i.syncToDevice();
      info = await Ble.i.info();
      setState(() => status = r);
    } catch (e) {
      setState(() => status = 'Ошибка: $e');
    } finally {
      setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final connected = Ble.i.connected;
    return Scaffold(
      appBar: AppBar(title: const Text('Пульт')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(connected ? Icons.bluetooth_connected : Icons.bluetooth_disabled,
                 color: connected ? Colors.blue : Colors.grey),
            const SizedBox(width: 10),
            Expanded(child: Text(status)),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            FilledButton(onPressed: busy ? null : connectFlow, child: Text(connected ? 'Переподключить' : 'Подключить пульт')),
            const SizedBox(width: 10),
            if (connected) OutlinedButton(onPressed: () async { await Ble.i.disconnect(); setState(() { info = {}; status = 'Отключено'; }); }, child: const Text('Отключить')),
          ]),
        ]))),
        if (connected) ...[
          Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Состояние пульта', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text('ID: ${info['id'] ?? '—'}'),
            Text('Прошивка: v${info['fw'] ?? '—'}'),
            FutureBuilder<int>(future: Ble.i.batteryMv(), builder: (_, s) {
              final mv = s.data ?? 0;
              final pct = mv > 0 ? ((mv - 3000) * 100 / 1200).clamp(0, 100).toStringAsFixed(0) : '?';
              return Text('Батарея: ${mv > 0 ? "$mv мВ (~$pct%)" : '—'}');
            }),
            Text('Ключ: ${info['key'] == '1' ? 'записан' : 'НЕ записан (нужна привязка QR)'}'),
            Text('Доступ (аренда): ${info['leaseOK'] == '1' ? 'подтверждён' : 'нужна свежая аренда — нажмите «Переподключить»'}'),
            Text('Слоты с кодами: ${info['slots'] ?? '—'} из 6'),
          ]))),
          const SizedBox(height: 8),
          FilledButton.icon(onPressed: busy ? null : captureAndUpload, icon: const Icon(Icons.graphic_eq), label: const Text('Записать новый шлагбаум (захват кода)')),
          const SizedBox(height: 10),
          OutlinedButton.icon(onPressed: busy ? null : syncNow, icon: const Icon(Icons.sync), label: const Text('Синхронизировать коды с пультом')),
        ],
        if (scanning) const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator())),
      ]),
    );
  }
}
