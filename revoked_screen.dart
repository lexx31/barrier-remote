// Экран «Доступ отозван»: показывается уволенному сотруднику
import 'package:flutter/material.dart';
import 'qr_screen.dart';

class RevokedScreen extends StatelessWidget {
  const RevokedScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(Icons.block, size: 72, color: Colors.red),
            const SizedBox(height: 16),
            const Text('Доступ отозван', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            const Text(
              'Администратор отключил ваш доступ. Данные шлагбаумов удалены с телефона, '
              'пульту отправлена команда очистки. При вопросах обратитесь к администратору.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            OutlinedButton(
              onPressed: () {
                Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const QrScreen()), (_) => false);
              },
              child: const Text('Сканировать новый QR'),
            ),
          ]),
        ),
      ),
    );
  }
}
