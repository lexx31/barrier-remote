// Карта: маркеры шлагбаумов, ближайший, кнопка «Открыть»
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';

import '../models.dart';
import '../services/session.dart';
import '../services/ble.dart';
import 'add_barrier_screen.dart';
import 'revoked_screen.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});
  @override
  State<MapScreen> createState() => MapScreenState();
}

class MapScreenState extends State<MapScreen> {
  final mapCtrl = MapController();
  String status = '';
  bool opening = false;

  Future<Position?> _myPos() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return null;
      return await Geolocator.getCurrentPosition();
    } catch (_) { return null; }
  }

  Future<void> openBarrier(Barrier b) async {
    if (opening) return;
    setState(() { opening = true; status = 'Проверка доступа...'; });
    try {
      if (!Ble.i.connected) {
        setState(() => status = 'Пульт не подключён — вкладка «Пульт»');
        return;
      }
      await Session.i.ensureLease(); // AccessRevokedException → экран «Доступ отозван»
      int? slot = Session.i.slots[b.id];
      if (slot == null) {
        setState(() => status = 'Синхронизация кодов...');
        await Session.i.syncToDevice();
        slot = Session.i.slots[b.id];
      }
      if (slot == null) { setState(() => status = 'У этого шлагбаума нет кода на пульте'); return; }
      setState(() => status = 'Передача кода...');
      final r = await Ble.i.sendSlot(slot);
      setState(() { status = r.startsWith('OK') ? 'Открыто: ${b.name}' : 'Ошибка пульта: $r'; });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(status)));
    } on AccessRevokedException {
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const RevokedScreen()), (_) => false);
    } catch (e) {
      setState(() => status = 'Ошибка: $e');
    } finally {
      setState(() => opening = false);
    }
  }

  void showBarrierSheet(Barrier b) {
    showModalBottomSheet(
      context: context,
      builder: (_) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(b.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Text(b.note, style: const TextStyle(color: Colors.grey)),
          Text(b.hasCode ? 'Код загружен' : 'Кода нет — запишите его с пульта во вкладке «Пульт»'),
          const SizedBox(height: 14),
          FilledButton.icon(
            icon: opening ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.lock_open),
            label: const Text('Открыть'),
            onPressed: opening ? null : () { Navigator.pop(context); openBarrier(b); },
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bars = Session.i.barriers;
    final points = bars.where((b) => b.point != null).map((b) => b.point!).toList();
    final center = points.isNotEmpty ? points.first : const LatLng(55.7558, 37.6173);
    return Scaffold(
      appBar: AppBar(title: const Text('Карта шлагбаумов'), actions: [
        IconButton(icon: const Icon(Icons.gps_fixed), tooltip: 'Моё местоположение', onPressed: () async {
          final p = await _myPos();
          if (p != null) mapCtrl.move(LatLng(p.latitude, p.longitude), 16);
        }),
        IconButton(icon: const Icon(Icons.refresh), tooltip: 'Обновить', onPressed: () async {
          await Session.i.refreshBarriers();
          setState(() {});
        }),
      ]),
      body: Column(children: [
        Expanded(child: FlutterMap(
          mapController: mapCtrl,
          options: MapOptions(initialCenter: center, initialZoom: 14,
            onTap: (_, p) async {
              // долгое касание? FlutterMap: onTap даёт точку — добавить шлагбаум через меню
            },
          ),
          children: [
            TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'ru.barrier.remote'),
            MarkerLayer(markers: [
              for (final b in bars.where((b) => b.point != null))
                Marker(
                  point: b.point!, width: 44, height: 44,
                  child: GestureDetector(onTap: () => showBarrierSheet(b), child: const Icon(Icons.location_on, size: 42, color: Color(0xFF2563EB))),
                ),
            ]),
          ],
        )),
        Container(
          width: double.infinity, color: Theme.of(context).colorScheme.surfaceContainerHighest,
          padding: const EdgeInsets.all(10),
          child: Column(children: [
            Text(status.isEmpty ? 'Нажмите на маркер шлагбаума' : status, textAlign: TextAlign.center),
            const SizedBox(height: 6),
            FilledButton.icon(
              onPressed: bars.isEmpty ? null : () {
                final b = bars.first;
                showBarrierSheet(b);
              },
              icon: const Icon(Icons.lock_open), label: const Text('Открыть ближайший'),
            ),
          ]),
        ),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add_location_alt), label: const Text('Добавить шлагбаум'),
        onPressed: () async {
          final p = await _myPos();
          if (!mounted) return;
          await Navigator.of(context).push(MaterialPageRoute(builder: (_) => AddBarrierScreen(myPos: p)));
          setState(() {});
        },
      ),
    );
  }
}

// экран «Доступ отозван» показывается через revoked_screen.dart (RevokedScreen)
