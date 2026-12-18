// Вход/регистрация (email + пароль). Код приглашения применяем после регистрации.
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/cloud.dart';
import '../services/session.dart';
import '../main.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final email = TextEditingController();
  final pass = TextEditingController();
  String err = '';
  bool busy = false;

  Future<void> _go() async {
    setState(() { busy = true; err = ''; });
    try {
      final prefs = await SharedPreferences.getInstance();
      final invite = prefs.getString('invite_code');
      final isNew = invite != null && invite.isNotEmpty;
      try {
        if (isNew) {
          await Cloud.i.signUp(email.text.trim(), pass.text);
        } else {
          await Cloud.i.signIn(email.text.trim(), pass.text);
        }
      } catch (e) {
        // при регистрации «User already registered» — пробуем войти
        await Cloud.i.signIn(email.text.trim(), pass.text);
      }
      if (isNew) {
        final r = await Cloud.i.joinWithInvite(invite);
        await prefs.remove('invite_code');
        if (r != 'ok' && r != 'already') { setState(() { err = r; busy = false; }); return; }
      }
      final prof = await Cloud.i.myProfile();
      if (prof != null && prof['is_active'] != true) {
        setState(() { err = 'Доступ заблокирован администратором.'; busy = false; });
        return;
      }
      Session.i.profile = prof;
      await Session.i.refreshBarriers();
      if (!mounted) return;
      await restartApp(context);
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
          TextField(controller: email, decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          TextField(controller: pass, obscureText: true, decoration: const InputDecoration(labelText: 'Пароль', border: OutlineInputBorder())),
          const SizedBox(height: 16),
          SizedBox(width: double.infinity, child: FilledButton(onPressed: busy ? null : _go, child: Text(busy ? 'Подождите...' : 'Войти / Зарегистрироваться'))),
          if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text(err, style: const TextStyle(color: Colors.red))),
          const SizedBox(height: 12),
          const Text('Впервые? QR-приглашение от администратора вы уже сканировали — здесь просто придумайте email и пароль, доступ откроется автоматически.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
        ]),
      )),
    );
  }
}
