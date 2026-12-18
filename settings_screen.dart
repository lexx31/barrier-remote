// Профиль/настройки: информация, проверка доступа, выход
import 'package:flutter/material.dart';
import '../services/cloud.dart';
import '../services/session.dart';
import 'revoked_screen.dart';
import '../main.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final p = Session.i.profile ?? {};
    return Scaffold(
      appBar: AppBar(title: const Text('Профиль')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(child: ListTile(
          leading: const Icon(Icons.person),
          title: Text((p['full_name'] as String?)?.isEmpty != false ? 'Сотрудник' : p['full_name']),
          subtitle: Text('${p['phone'] ?? ''}\n${Cloud.i.c.auth.currentUser?.email ?? ''}'),
          isThreeLine: true,
        )),
        const SizedBox(height: 8),
        Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Сервер: ${Session.i.url}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
          const SizedBox(height: 6),
          const Text('Доступ к шлагбаумам выдаёт администратор. При увольнении доступ отключается в панели администратора — приложение само удалит коды с телефона и пульта.', style: TextStyle(fontSize: 13)),
        ]))),
        const SizedBox(height: 8),
        FilledButton.tonalIcon(
          icon: const Icon(Icons.verified_user),
          label: const Text('Проверить доступ сейчас'),
          onPressed: () async {
            try {
              await Session.i.ensureLease();
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Доступ подтверждён: аренда на 48 ч получена')));
            } on AccessRevokedException {
              Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
                MaterialPageRoute(builder: (_) => const RevokedScreen()), (_) => false);
            } catch (e) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ошибка: $e')));
            }
          },
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          icon: const Icon(Icons.logout),
          label: const Text('Выйти из аккаунта'),
          onPressed: () async {
            try { await Cloud.i.signOut(); } catch (_) {}
            final s = Session.i;
            s.profile = null;
            if (!context.mounted) return;
            await restartApp(context);
          },
        ),
      ]),
    );
  }
}

