// Домашний экран: нижние вкладки — Карта / Шлагбаумы / Пульт / Настройки
import 'package:flutter/material.dart';
import 'map_screen.dart';
import 'barriers_screen.dart';
import 'device_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int tab = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [const MapScreen(), const BarriersScreen(), const DeviceScreen(), const SettingsScreen()];
    return Scaffold(
      body: pages[tab],
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.map_outlined), selectedIcon: Icon(Icons.map), label: 'Карта'),
          NavigationDestination(icon: Icon(Icons.format_list_bulleted_outlined), selectedIcon: Icon(Icons.format_list_bulleted), label: 'Шлагбаумы'),
          NavigationDestination(icon: Icon(Icons.settings_remote_outlined), selectedIcon: Icon(Icons.settings_remote), label: 'Пульт'),
          NavigationDestination(icon: Icon(Icons.person_outlined), selectedIcon: Icon(Icons.person), label: 'Профиль'),
        ],
      ),
    );
  }
}
