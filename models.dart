// Модель шлагбаума и данных кода
import 'package:latlong2/latlong.dart';

class CodeData {
  final int freqHz;
  final String levels; // '1'/'0' по сегментам
  final List<int> durations; // мкс
  CodeData({required this.freqHz, required this.levels, required this.durations});
  int get edges => levels.length;

  factory CodeData.fromJson(Map<String, dynamic> j) => CodeData(
        freqHz: (j['freq_hz'] ?? 433920000) as int,
        levels: (j['levels'] ?? '') as String,
        durations: ((j['durations'] ?? '') as String)
            .split(',')
            .where((s) => s.isNotEmpty)
            .map((s) => int.tryParse(s) ?? 0)
            .toList(),
      );

  Map<String, dynamic> toInsert() => {
        'freq_hz': freqHz,
        'levels': levels,
        'durations': durations.join(','),
        'edges': edges,
      };
}

class Barrier {
  final int id;
  final String name;
  final double? lat, lng;
  final String note;
  final CodeData? code; // первый (основной) код
  Barrier({required this.id, required this.name, this.lat, this.lng, this.note = '', this.code});

  bool get hasCode => code != null && code!.edges > 0;
  LatLng? get point => (lat != null && lng != null) ? LatLng(lat!, lng!) : null;
}
