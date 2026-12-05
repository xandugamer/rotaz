import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'state/navigation_controller.dart';
import 'ui/screens/navigation_screen.dart';
import 'ui/theme/rotaz_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pt_BR', null);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: RotaZTheme.bgDark,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const RotaZApp());
}

class RotaZApp extends StatefulWidget {
  const RotaZApp({
    super.key,
    this.controller,
    this.autoInitialize = true,
  });

  final NavigationController? controller;
  final bool autoInitialize;

  @override
  State<RotaZApp> createState() => _RotaZAppState();
}

class _RotaZAppState extends State<RotaZApp> {
  late final NavigationController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? NavigationController();
    if (widget.autoInitialize) {
      _controller.initialize();
    }
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RotaZ',
      debugShowCheckedModeBanner: false,
      theme: RotaZTheme.buildTheme(),
      home: NavigationScreen(controller: _controller),
    );
  }
}
