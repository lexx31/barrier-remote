// Работа с Supabase: вход, приглашения, шлагбаумы, аренда доступа
// ВЕРСИЯ ИСПРАВЛЕННАЯ (2026-12-18): клиент создаётся один раз, сессия не теряется.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';

class AccessRevoked implements Exception {
  final String msg;
  AccessRevoked(this.msg);
  @override
  String toString() => msg;
}

class Cloud {
  static final Cloud i = Cloud._();
  Cloud._();
  SupabaseClient? _c;
  String? _url;
  String? _key;

  String _norm(String url) {
    var u = url.trim();
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    if (u.toLowerCase().endsWith('/rest/v1')) {
      u = u.substring(0, u.length - '/rest/v1'.length);
    }
    return u;
  }

  /// Клиент создаётся ОДИН раз за работу приложения.
  /// Повторный вызов с тем же адресом/ключом ничего не пересоздаёт —
  /// иначе теряется сессия пользователя (это был источник NOT_AUTHENTICATED).
  void init(String url, String key) {
    final u = _norm(url);
    final k = key.trim();
    if (_c != null && _url == u && _key == k) return;
    if (_c != null) {
      throw Exception('Настроено другое облако. Полностью закройте приложение и отсканируйте QR заново.');
    }
    Supabase.initialize(url: u, anonKey: k);
    _url = u;
    _key = k;
    _c = Supabase.instance.client;
  }

  /// Сохранённая сессия восстанавливается не мгновенно — ждём до 3 секунд.
  Future<void> waitSession() async {
    if (_c == null) return;
    for (int n = 0; n < 15; n++) {
      if (_c!.auth.currentSession != null) return;
      await Future.delayed(const Duration(milliseconds: 200));
    }
  }

  SupabaseClient get c => _c!;
  bool get ready => _c != null;
  bool get signedIn => _c?.auth.currentSession != null;

  Future<void> signIn(String email, String pass) =>
      c.auth.signInWithPassword(email: email, password: pass);

  Future<void> signUp(String email, String pass) =>
      c.auth.signUp(email: email, password: pass);

  Future<void> signOut() => c.auth.signOut();

  /// Подключение по коду приглашения. Возвращает 'ok' или 'already'.
  Future<String> joinWithInvite(String code) async {
    final r = await c.rpc('join_with_invite', params: {'p_code': code});
    return r.toString();
  }

  Future<Map<String, dynamic>?> myProfile() async {
    final uid = c.auth.currentUser?.id;
    if (uid == null) return null;
    return await c.from('profiles').select().eq('id', uid).maybeSingle();
  }

  /// Все доступные сотруднику шлагбаумы с кодами (RLS отфильтрует сам).
  Future<List<Barrier>> fetchBarriers() async {
    final bars = await c.from('barriers').select().order('name');
    final codes = await c.from('barrier_codes').select().order('created_at');
    final byBar = <int, Map<String, dynamic>>{};
    for (final cd in codes) {
      byBar[cd['barrier_id'] as int] = cd;
    }
    final list = <Barrier>[];
    for (final b in bars) {
      final cd = byBar[b['id']];
      list.add(Barrier(
        id: b['id'] as int,
        name: b['name'] as String,
        lat: (b['lat'] as num?)?.toDouble(),
        lng: (b['lng'] as num?)?.toDouble(),
        note: (b['note'] ?? '') as String,
        code: cd == null ? null : CodeData.fromJson(cd),
      ));
    }
    return list;
  }

  Future<Barrier> addBarrier(String name, double? lat, double? lng, CodeData? code, String note) async {
    final ins = await c
        .from('barriers')
        .insert({'name': name, 'lat': lat, 'lng': lng, 'note': note, 'created_by': c.auth.currentUser?.id})
        .select()
        .single();
    if (code != null && code.edges > 0) {
      await c.from('barrier_codes').insert({...code.toInsert(), 'barrier_id': ins['id'], 'added_by': c.auth.currentUser?.id});
    }
    return Barrier(id: ins['id'] as int, name: name, lat: lat, lng: lng, note: note, code: code);
  }

  Future<void> deleteBarrier(int id) async {
    await c.from('barriers').delete().eq('id', id);
  }

  /// Пульты текущего пользователя
  Future<List<String>> myDevices() async {
    final r = await c.rpc('my_devices');
    return (r as List).map((e) => e['device_id'] as String).toList();
  }

  /// Получить аренду доступа для пульта. Кидаёт AccessRevoked, если доступ отозван.
  Future<(String, int)> issueLease(String deviceId) async {
    try {
      final r = await c.rpc('issue_lease', params: {'p_device_id': deviceId});
      final row = (r as List).first as Map<String, dynamic>;
      return (row['token'] as String, (row['exp'] as num).toInt());
    } on PostgrestException catch (e) {
      final m = e.message.toUpperCase();
      if (m.contains('ACCESS_REVOKED') || m.contains('FORBIDDEN') || m.contains('DEVICE_UNKNOWN')) {
        throw AccessRevoked(e.message);
      }
      rethrow;
    }
  }
}
