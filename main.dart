// Пульт шлагбаумов — главный файл приложения
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'services/cloud.dart';
import 'services/session.dart';
import 'screens/qr_screen.dart';
import 'screens/login_screen.dart';
import 'screens/home_screen.dart';
import 'screens/revoked_screen.dart';

void main() {
  runApp(const BarrierApp());
}

class BarrierApp extends StatelessWidget {
  const BarrierApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Пульт шлагбаумов',
      theme: ThemeData(colorSchemeSeed: const Color(0xFF2563EB), useMaterial3: true, fontFamily: 'Roboto'),
      home: const Root(),
    );
  }
}

class Root extends StatefulWidget {
  const Root({super.key});
  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> {
  bool loading = true;
  Widget next = const SizedBox();

  @override
  void initState() {
    super.initState();
    Timer.run(_boot);
  }

  Future<void> _boot() async {
    await Session.i.loadCfg();
    // нет конфигурации — первый запуск: сканировать QR администратора
    if (Session.i.url.isEmpty || Session.i.key.isEmpty) {
      setState(() { loading = false; next = const QrScreen(); });
      return;
    }
    try {
      await Session.i.initCloud();
    } catch (e) {
      setState(() { loading = false; next = const QrScreen(error: 'Не удалось подключиться. Отсканируйте QR заново.'); });
      return;
    }
    if (!Cloud.i.signedIn) {
      setState(() { loading = false; next = const LoginScreen(); });
      return;
    }
    // проверка, что доступ ещё активен
    try {
      Session.i.profile = await Cloud.i.myProfile();
      if (Session.i.profile == null) {
        await Session.i.onRevoked();
        setState(() { loading = false; next = const QrScreen(error: 'Профиль не найден.'); });
        return;
      }
      if (Session.i.profile!['is_active'] != true) {
        await Session.i.onRevoked();
        setState(() { loading = false; next = const RevokedScreen(); });
        return;
      }
      await Session.i.refreshBarriers();
      setState(() { loading = false; next = const HomeScreen(); });
    } catch (e) {
      setState(() { loading = false; next = const LoginScreen(); });
    }
  }

  @override
  Widget build(BuildContext context) {
    return loading
        ? const Scaffold(body: Center(child: CircularProgressIndicator()))
        : next;
  }
}

/// Сохранить конфигурацию после успешного входа/сканирования и перезапустить Root.
Future<void> restartApp(BuildContext context) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
    MaterialPageRoute(builder: (_) => const Root()), (_) => false);
}
