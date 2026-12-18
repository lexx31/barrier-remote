// Сессия: конфиг, профиль, синхронизация шлагбаумов, слоты пульта, аренда доступа.
// При отзыве доступа сервером: стирает локальные данные и шлёт пульту LOCK.
import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'cloud.dart';
import 'ble.dart';
import '../models.dart';

class AccessRevokedException implements Exception {
  final String msg;
  AccessRevokedException(this.msg);
}

class Session {
  static final Session i = Session._();
  Session._();

  Map<String, dynamic>? profile;
  List<Barrier> barriers = [];
  // соответствие barrierId -> слот пульта
  Map<int, int> slots = {};
  // cfg
  String url = '', key = '';

  Future<void> loadCfg() async {
    final p = await SharedPreferences.getInstance();
    url = p.getString('sb_url') ?? '';
    key = p.getString('sb_key') ?? '';
    final s = p.getString('slot_map');
    if (s != null) slots = Map<int, int>.from((jsonDecode(s) as Map).map((k, v) => MapEntry(int.parse(k), v as int)));
  }

  Future<void> saveCfg() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('sb_url', url);
    await p.setString('sb_key', key);
  }

  Future<void> initCloud() async {
    Cloud.i.init(url, key);
    // сессия Supabase восстанавливается автоматически
    profile = await Cloud.i.myProfile();
  }

  Future<void> saveSlotMap() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('slot_map', jsonEncode(slots));
  }

  Future<void> wipeLocal() async {
    barriers = [];
    slots = {};
    final p = await SharedPreferences.getInstance();
    await p.remove('slot_map');
    await p.remove('sb_url'); await p.remove('sb_key');
  }

  Future<void> refreshBarriers() async {
    barriers = await Cloud.i.fetchBarriers();
  }

  /// Записать все коды в свободные слоты пульта.
  Future<String> syncToDevice() async {
    if (!Ble.i.connected) return 'Пульт не подключён';
    final used = await Ble.i.listSlots();
    final log = StringBuffer();
    for (final b in barriers.where((b) => b.hasCode)) {
      final cur = slots[b.id];
      final ok = cur != null && used.containsKey(cur);
      if (ok) continue;
      int free = -1;
      for (int s = 0; s < 6; s++) { if (!used.containsKey(s) && !slots.values.contains(s)) { free = s; break; } }
      if (free < 0) { log.writeln('Слоты пульта заполнены — не поместился: ${b.name}'); break; }
      final cd = b.code!;
      await Ble.i.putSlot(free, cd.freqHz, cd.levels, cd.durations);
      slots[b.id] = free;
      used[free] = [cd.freqHz, cd.edges];
      log.writeln('→ ${b.name}: записан в слот $free');
    }
    await saveSlotMap();
    return log.isEmpty ? 'Коды уже синхронизированы' : log.toString().trim();
  }

  /// Свежая аренда + запись в пульт. Кидаёт AccessRevokedException при отзыве.
  Future<void> ensureLease({String? deviceId}) async {
    String id = deviceId ?? '';
    if (id.isEmpty) {
      if (!Ble.i.connected) throw Exception('Пульт не подключён');
      id = await Ble.i.deviceId();
    }
    try {
      final (token, exp) = await Cloud.i.issueLease(id);
      if (Ble.i.connected) {
        await Ble.i.lease(token, exp, DateTime.now().millisecondsSinceEpoch ~/ 1000);
      }
    } on AccessRevoked {
      await onRevoked();
      throw AccessRevokedException('Доступ отозван администратором');
    }
  }

  /// Открыть шлагбаум: аренда → слот → SEND. Кидаёт AccessRevokedException при отзыве.
  Future<String> openBarrier(Barrier b) async {
    if (!Ble.i.connected) return 'Пульт не подключён — вкладка «Пульт»';
    await ensureLease();
    int? slot = slots[b.id];
    if (slot == null) {
      await syncToDevice();
      slot = slots[b.id];
    }
    if (slot == null) return 'У этого шлагбаума нет кода на пульте';
    final r = await Ble.i.sendSlot(slot);
    return r.startsWith('OK') ? 'Открыто: ${b.name}' : 'Ошибка пульта: $r';
  }

  /// Полная обработка «увольнения»: LOCK пульту + очистка телефона + выход.
  Future<void> onRevoked() async {
    try { if (Ble.i.connected) await Ble.i.lock(); } catch (_) {}
    try { await Ble.i.disconnect(); } catch (_) {}
    await wipeLocal();
    try { await Cloud.i.signOut(); } catch (_) {}
  }
}
