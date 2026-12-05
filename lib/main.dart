import 'package:flutter/material.dart';

import 'state/observer_controller.dart';
import 'theme/app_theme.dart';
import 'ui/home_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const LargeOrderApp());
}

class LargeOrderApp extends StatefulWidget {
  const LargeOrderApp({super.key});

  @override
  State<LargeOrderApp> createState() => _LargeOrderAppState();
}

class _LargeOrderAppState extends State<LargeOrderApp> {
  late final ObserverController _controller;

  @override
  void initState() {
    super.initState();
    _controller = ObserverController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Exness Large Order Observer',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      home: HomePage(controller: _controller),
    );
  }
}
