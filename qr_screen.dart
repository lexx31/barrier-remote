// Экран QR: первое подключение (приглашение) и привязка пульта (админ)
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';

import '../services/cloud.dart';
import '../services/session.dart';
import '../services/ble.dart';
import '../main.dart';

class QrScreen extends StatefulWidget {
  final String? error;
  const QrScreen({super.key, this.error});
  @override
  State<QrScreen> createState() => _QrScreenState();
}

class _QrScreenState extends State<QrScreen> {
  String status = '';
  bool busy = false;

  Future<void> _handle(String raw) async {
    if (busy) return;
    busy = true;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final prefs = await SharedPreferences.getInstance();
      if (j['t'] == 'join') {
        // QR приглашения: конфигурация + код
        await prefs.setString('sb_url', j['u']);
        await prefs.setString('sb_key', j['k']);
        Session.i.url = j['u']; Session.i.key = j['k'];
        Cloud.i.init(j['u'], j['k']);
        setState(() => status = 'Регистрация...');
        // если сессии нет — попросим email/пароль на следующем экране,
        // код приглашения сохраняем, чтобы применить после регистрации
        await prefs.setString('invite_code', j['c']);
        if (!mounted) return;
        await restartApp(context);
      } else if (j['t'] == 'pair') {
        // QR привязки пульта (показывает админ-панель)
        await prefs.setString('sb_url', j['u']);
        await prefs.setString('sb_key', j['k']);
        Cloud.i.init(j['u'], j['k']);
        setState(() => status = 'Поиск пульта ${j['id']}...');
        ScanResult? found;
        await for (final s in Ble.i.scanForRemotes()) {
          found = s;
          break;
        }
        if (found == null) { setState(() { status = 'Пульт не найден. Включите пульт и подойдите ближе.'; busy = false; }); return; }
        setState(() => status = 'Подключение...');
        await Ble.i.connect(found.device);
        final id = await Ble.i.deviceId();
        if (id != j['id']) { setState(() { status = 'Найден другой пульт ($id).'; busy = false; }); return; }
        setState(() => status = 'Запись ключа...');
        final r1 = await Ble.i.pair(j['key']);
        if (!r1.startsWith('OK')) { setState(() { status = 'Ошибка привязки: $r1'; busy = false; }); return; }
        setState(() => status = 'Выдача доступа...');
        final (tok, exp) = await Cloud.i.issueLease(j['id']);
        await Ble.i.lease(tok, exp, DateTime.now().millisecondsSinceEpoch ~/ 1000);
        await Ble.i.disconnect();
        setState(() => status = 'Пульт привязан!');
        if (!mounted) return;
        await restartApp(context);
      } else {
        setState(() => status = 'Неизвестный QR-код');
        busy = false;
      }
    } catch (e) {
      setState(() => status = 'Ошибка: $e');
      busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Сканирование QR')),
      body: Column(children: [
        if (widget.error != null)
          Padding(padding: const EdgeInsets.all(12), child: Text(widget.error!, style: const TextStyle(color: Colors.red))),
        Expanded(child: MobileScanner(
          onDetect: (capture) {
            for (final b in capture.barcodes) {
              if (b.rawValue != null) { _handle(b.rawValue!); break; }
            }
          },
        )),
        if (status.isNotEmpty) Padding(padding: const EdgeInsets.all(12), child: Text(status, style: const TextStyle(fontWeight: FontWeight.bold))),
        const Padding(
          padding: EdgeInsets.all(12),
          child: Text('Отсканируйте QR-код, выданный администратором.\nПервый вход: QR-приглашение (доступ к шлагбаумам).\nПривязка пульта: QR из админ-панели рядом с пультом.', textAlign: TextAlign.center),
        ),
      ]),
    );
  }
}
