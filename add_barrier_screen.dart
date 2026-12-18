// Добавление шлагбаума: название + точка на карте (код захватывается на вкладке «Пульт»)
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';

import '../models.dart';
import '../services/cloud.dart';

class AddBarrierScreen extends StatefulWidget {
  final Position? myPos;
  const AddBarrierScreen({super.key, this.myPos});
  @override
  State<AddBarrierScreen> createState() => _AddBarrierScreenState();
}

class _AddBarrierScreenState extends State<AddBarrierScreen> {
  final name = TextEditingController();
  final note = TextEditingController();
  LatLng? point;
  final mapCtrl = MapController();

  @override
  void initState() {
    super.initState();
    point = widget.myPos != null ? LatLng(widget.myPos!.latitude, widget.myPos!.longitude) : const LatLng(55.7558, 37.6173);
  }

  Future<void> save() async {
    if (name.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Введите название')));
      return;
    }
    await Cloud.i.addBarrier(name.text.trim(), point?.latitude, point?.longitude, null, note.text.trim());
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Шлагбаум добавлен. Код запишите на вкладке «Пульт».')));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Новый шлагбаум')),
      body: Column(children: [
        Expanded(child: FlutterMap(
          mapController: mapCtrl,
          options: MapOptions(
            initialCenter: point!, initialZoom: 16,
            onTap: (_, p) => setState(() => point = p),
          ),
          children: [
            TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'ru.barrier.remote'),
            if (point != null) MarkerLayer(markers: [
              Marker(point: point!, width: 44, height: 44, child: const Icon(Icons.location_on, size: 42, color: Colors.red)),
            ]),
          ],
        )),
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Название', border: OutlineInputBorder())),
            const SizedBox(height: 8),
            TextField(controller: note, decoration: const InputDecoration(labelText: 'Заметка (необязательно)', border: OutlineInputBorder())),
            const SizedBox(height: 8),
            Text('Координаты: ${point!.latitude.toStringAsFixed(6)}, ${point!.longitude.toStringAsFixed(6)}'),
            const SizedBox(height: 10),
            SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: save, icon: const Icon(Icons.save), label: const Text('Сохранить'))),
          ]),
        ),
      ]),
    );
  }
}

