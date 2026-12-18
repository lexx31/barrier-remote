// Список шлагбаумов + быстрое открытие из списка
import 'package:flutter/material.dart';
import '../models.dart';
import '../services/session.dart';
import 'revoked_screen.dart';

class BarriersScreen extends StatefulWidget {
  const BarriersScreen({super.key});
  @override
  State<BarriersScreen> createState() => _BarriersScreenState();
}

class _BarriersScreenState extends State<BarriersScreen> {
  String status = '';
  bool busy = false;

  Future<void> open(Barrier b) async {
    if (busy) return;
    setState(() { busy = true; status = 'Проверка доступа...'; });
    try {
      final r = await Session.i.openBarrier(b);
      setState(() => status = r);
    } on AccessRevokedException {
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const RevokedScreen()), (_) => false);
      return;
    } catch (e) {
      setState(() => status = 'Ошибка: $e');
    } finally {
      setState(() => busy = false);
    }
  }

  void sheet(Barrier b) {
    showModalBottomSheet(
      context: context,
      builder: (_) => StatefulBuilder(builder: (ctx, setSheet) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(b.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          Text(b.hasCode ? 'Код загружен' : 'Кода нет', style: const TextStyle(color: Colors.grey)),
          const SizedBox(height: 12),
          FilledButton.icon(
            icon: const Icon(Icons.lock_open),
            label: const Text('Открыть'),
            onPressed: () async { Navigator.pop(ctx); await open(b); },
          ),
        ]),
      )),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bars = Session.i.barriers;
    return Scaffold(
      appBar: AppBar(title: const Text('Шлагбаумы'), actions: [
        IconButton(icon: const Icon(Icons.refresh), onPressed: () async {
          await Session.i.refreshBarriers();
          setState(() {});
        }),
      ]),
      body: Column(children: [
        Expanded(
          child: bars.isEmpty
              ? const Center(child: Text('Пока пусто. Добавьте первый шлагбаум на карте.'))
              : ListView.builder(
                  itemCount: bars.length,
                  itemBuilder: (_, i) {
                    final b = bars[i];
                    final slot = Session.i.slots[b.id];
                    return ListTile(
                      title: Text(b.name),
                      subtitle: Text(b.hasCode
                          ? 'Код есть${slot != null ? ' · слот пульта $slot' : ' · синхронизируйте пульт'}'
                          : 'Кода нет — захватите пультом'),
                      trailing: const Icon(Icons.lock_open),
                      onTap: () => sheet(b),
                    );
                  }),
        ),
        if (status.isNotEmpty) Padding(padding: const EdgeInsets.all(10), child: Text(status)),
      ]),
    );
  }
}
