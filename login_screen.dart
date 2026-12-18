// Вход/регистрация (email + пароль). Код приглашения применяем после регистрации.
// ВЕРСИЯ ИСПРАВЛЕННАЯ (2026-12-18): надёжная регистрация + русские подсказки об ошибках.
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide Session; // Session — наш класс из services/session.dart

import '../services/cloud.dart';
import '../services/session.dart';
import '../main.dart';

class LoginScreen extends StatefulWidget {
  final String? initialError;
  const LoginScreen({super.key, this.initialError});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final email = TextEditingController();
  final pass = TextEditingController();
  String err = '';
  bool busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialError != null && widget.initialError!.isNotEmpty) {
      err = widget.initialError!;
    }
  }

  String _authHint(String raw) {
    final m = raw.toLowerCase();
    if (m.contains('invalid login credentials')) {
      return 'Неверный email или пароль. Если аккаунта ещё нет — на предыдущем экране отсканируйте QR-приглашение.';
    }
    if (m.contains('email not confirmed')) {
      return 'Включено подтверждение почты. В Supabase: Authentication → Sign In / Providers → выключите «Confirm email», затем войдите снова.';
    }
    if (m.contains('already registered')) {
      return 'Такой email уже зарегистрирован — войдите с вашим паролем.';
    }
    if (m.contains('failed to fetch') || m.contains('clientexception')) {
      return 'Нет связи с облаком. Проверьте интернет и попробуйте снова.';
    }
    return raw;
  }

  Future<void> _go() async {
    setState(() { busy = true; err = ''; });
    try {
      final e = email.text.trim();
      if (e.isEmpty || pass.text.isEmpty) {
        setState(() { err = 'Введите email и пароль.'; busy = false; });
        return;
      }
      final prefs = await SharedPreferences.getInstance();
      final invite = prefs.getString('invite_code') ?? '';
      final isNew = invite.isNotEmpty;

      if (isNew) {
        // Регистрация. «Уже зарегистрирован» — не ошибка, ниже просто войдём.
        try {
          await Cloud.i.signUp(e, pass.text);
        } on AuthException catch (ae) {
          final m = ae.message.toLowerCase();
          if (!(m.contains('already registered') || m.contains('already been registered'))) rethrow;
        }
        if (!Cloud.i.signedIn) {
          try {
            await Cloud.i.signIn(e, pass.text);
          } on AuthException catch (ae) {
            if (ae.message.toLowerCase().contains('email not confirmed')) {
              throw Exception('Включено подтверждение почты. В Supabase: Authentication → Sign In / Providers → выключите «Confirm email» и войдите снова. Приглашение сохранено — сканировать заново не нужно.');
            }
            rethrow;
          }
        }
      } else {
        await Cloud.i.signIn(e, pass.text);
      }

      if (!Cloud.i.signedIn) {
        throw Exception('Вход не выполнен: сервер не создал сессию. Проверьте, что в Supabase выключен «Confirm email».');
      }

      if (isNew) {
        final rs = await Cloud.i.joinWithInvite(invite);
        if (rs == 'ok' || rs == 'already') {
          await prefs.remove('invite_code');
        } else {
          await prefs.remove('invite_code');
          throw Exception('Приглашение не принято ($rs). Попросите у администратора новый QR — затем войдите теми же email и паролем.');
        }
      }

      final prof = await Cloud.i.myProfile();
      if (prof == null) {
        throw Exception('Профиль не найден в облаке. Попросите администратора проверить шаг 3 инструкции (назначение профиля).');
      }
      if (prof['is_active'] != true) {
        setState(() { err = 'Доступ заблокирован администратором.'; busy = false; });
        return;
      }
      Session.i.profile = prof;
      await Session.i.refreshBarriers();
      if (!mounted) return;
      await restartApp(context);
    } on AuthException catch (e) {
      setState(() { err = _authHint(e.message); busy = false; });
    } catch (e) {
      setState(() { err = '$e'; busy = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Вход')),
      body: Center(child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(children: [
          const Text('Пульт шлагбаумов', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 20),
          TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          TextField(controller: pass, obscureText: true, decoration: const InputDecoration(labelText: 'Пароль', border: OutlineInputBorder())),
          const SizedBox(height: 16),
          SizedBox(width: double.infinity, child: FilledButton(onPressed: busy ? null : _go, child: Text(busy ? 'Подождите...' : 'Войти / Зарегистрироваться'))),
          if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text(err, style: const TextStyle(color: Colors.red))),
          const SizedBox(height: 12),
          const Text('Впервые? Отсканируйте QR-приглашение от администратора на предыдущем экране — затем придумайте здесь email и пароль.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
        ]),
      )),
    );
  }
}
