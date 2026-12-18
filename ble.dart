// BLE: подключение к пульту (BR-XXXXXX) и обмен командами (строчный протокол)
import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';

class Ble {
  static final Ble i = Ble._();
  Ble._();

  static const svcUuid = "9d410001-3fa6-4e9b-b3e3-b6b9b6d3b001";
  static const rxUuid = "9d410002-3fa6-4e9b-b3e3-b6b9b6d3b001";
  static const txUuid = "9d410003-3fa6-4e9b-b3e3-b6b9b6d3b001";

  BluetoothDevice? dev;
  BluetoothCharacteristic? _rx, _tx;
  final Queue<String> _queue = ListQueue<String>();
  String _acc = '';
  String info = '';

  bool get connected => dev?.isConnected ?? false;

  // ---------- поиск ----------
  Stream<ScanResult> scanForRemotes({Duration d = const Duration(seconds: 8)}) async* {
    await FlutterBluePlus.stopScan();
    await FlutterBluePlus.startScan(timeout: d, withNames: ['BR-']);
    await for (final r in FlutterBluePlus.scanResults) {
      for (final s in r) {
        if (s.advertisementData.advName.startsWith('BR-')) yield s;
      }
    }
  }

  // ---------- соединение ----------
  Future<void> connect(BluetoothDevice d) async {
    dev = d;
    await d.connect(timeout: const Duration(seconds: 12), autoConnect: false);
    await d.requestMtu(247).catchError((_) => 0);
    final svcs = await d.discoverServices();
    final svc = svcs.firstWhere(
      (s) => s.uuid.str.toString() == svcUuid,
      orElse: () => throw Exception('Сервис пульта не найден'),
    );
    _rx = svc.characteristics.firstWhere((c) => c.uuid.str.toString() == rxUuid);
    _tx = svc.characteristics.firstWhere((c) => c.uuid.str.toString() == txUuid);
    await _rx!.setNotifyValue(true);
    _tx!.onValueReceived.listen((v) => _onData(Uint8List.fromList(v)));
  }

  Future<void> disconnect() async {
    try { await dev?.disconnect(); } catch (_) {}
    dev = null; _rx = null; _tx = null; _queue.clear(); _acc = '';
  }

  void _onData(Uint8List v) {
    _acc += String.fromCharCodes(v);
    while (_acc.contains('\n')) {
      final idx = _acc.indexOf('\n');
      _queue.add(_acc.substring(0, idx));
      _acc = _acc.substring(idx + 1);
    }
  }

  Future<String> readLine({Duration timeout = const Duration(seconds: 8)}) async {
    final sw = Stopwatch()..start();
    while (sw.elapsed < timeout) {
      if (_queue.isNotEmpty) return _queue.removeFirst();
      await Future.delayed(const Duration(milliseconds: 15));
    }
    throw TimeoutException('Пульт не ответил');
  }

  Future<String> sendCmd(String cmd, {Duration timeout = const Duration(seconds: 8)}) async {
    if (!connected) throw Exception('Пульт не подключён');
    // длинные команды дробим, промежуточные куски заканчиваются '\'
    final bytes = Uint8List.fromList(cmd.codeUnits);
    const chunk = 180;
    for (int i = 0; i < bytes.length; i += chunk) {
      final end = (i + chunk >= bytes.length) ? bytes.length : i + chunk;
      final last = end >= bytes.length;
      final b = BytesBuilder();
      b.add(bytes.sublist(i, end));
      if (!last) b.add('\\'.codeUnits);
      await _rx!.write(b.toBytes(), withoutResponse: true);
      await Future.delayed(const Duration(milliseconds: 15));
    }
    return readLine(timeout: timeout);
  }

  // ---------- высокоуровневые операции ----------
  Future<Map<String, String>> info() async {
    final r = await sendCmd('INFO');
    info = r;
    final map = <String, String>{};
    for (final kv in r.split(' ')) {
      final p = kv.split('=');
      if (p.length == 2) map[p[0]] = p[1];
    }
    return map;
  }

  Future<String> deviceId() async => (await info())['id'] ?? '';

  Future<int> batteryMv() async {
    final r = await sendCmd('BAT');
    final m = RegExp(r'BAT (\d+)mV').firstMatch(r);
    return m != null ? int.parse(m.group(1)!) : 0;
  }

  Future<Map<int, List<int>>> listSlots() async {
    // возврат: slot -> [freq, edges]
    final r = await sendCmd('LIST');
    final out = <int, List<int>>{};
    if (!r.startsWith('LIST')) return out;
    for (final e in r.split(' ').skip(1)) {
      final p = e.split(':');
      if (p.length == 3) out[int.parse(p[0])] = [int.parse(p[1]), int.parse(p[2])];
    }
    return out;
  }

  Future<void> putSlot(int slot, int freq, String levels, List<int> durs) async {
    await sendCmd('PUT $slot $freq $levels ${durs.join(",")}', timeout: const Duration(seconds: 20));
  }

  Future<String> sendSlot(int slot) => sendCmd('SEND $slot');
  Future<String> lock() => sendCmd('LOCK');
  Future<String> pair(String keyHex) => sendCmd('PAIR $keyHex');
  Future<String> lease(String token, int exp, int nowEpoch) =>
      sendCmd('LEASE $token $exp $nowEpoch', timeout: const Duration(seconds: 10));

  /// Захват кода: CAP ON → ждём cap=done в INFO → CAP GET (CAP, DUR, END)
  Future<(int, String, List<int>)?> capture({Duration maxWait = const Duration(seconds: 30)}) async {
    await sendCmd('CAP ON');
    final sw = Stopwatch()..start();
    while (sw.elapsed < maxWait) {
      await Future.delayed(const Duration(milliseconds: 500));
      try {
        final m = await info();
        if (m['cap'] == 'done') break;
      } catch (_) {}
    }
    if (sw.elapsed >= maxWait) { await sendCmd('CAP OFF'); return null; }
    final capLine = await sendCmd('CAP GET');
    if (!capLine.startsWith('CAP ')) return null;
    final p = capLine.split(' ');
    final freq = int.tryParse(p[1]) ?? 433920000;
    final levels = p[2];
    final durLine = await readLine();          // "DUR ..."
    final durs = durLine.startsWith('DUR ')
        ? durLine.substring(4).split(',').where((s) => s.isNotEmpty).map(int.parse).toList()
        : <int>[];
    await readLine();                          // "END"
    return (freq, levels, durs);
  }
}
