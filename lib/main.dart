import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';
import 'ui/main_window.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await windowManager.ensureInitialized();

  await windowManager.setBackgroundColor(const Color(0xFF0F0F0F));
  await windowManager.setMinimumSize(const Size(560, 480));
  await windowManager.setMaximumSize(const Size(1000, 800));
  await windowManager.setTitleBarStyle(TitleBarStyle.normal);
  await windowManager.setResizable(true);
  await windowManager.setMaximizable(false); // tắt nút maximize (giống WPF)
  await windowManager.center();
  await windowManager.show();
  await windowManager.focus();

  runApp(const GMTPCToolKitApp());
}

class GMTPCToolKitApp extends StatelessWidget {
  const GMTPCToolKitApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GMTPC ToolKit AIO',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: false,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0F0F0F),
        primaryColor: const Color(0xFF005FB8),
        textTheme: const TextTheme(
          bodyMedium: TextStyle(color: Color(0xFFE6E6E6), fontSize: 9.5),
          titleMedium: TextStyle(color: Color(0xFFE6E6E6), fontSize: 13),
        ),
        checkboxTheme: CheckboxThemeData(
          checkColor: MaterialStateProperty.all(Colors.white),
          fillColor: MaterialStateProperty.resolveWith<Color>((states) {
            if (states.contains(MaterialState.selected)) {
              return const Color(0xFF005FB8);
            }
            return const Color(0xFF1F1F1F);
          }),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF2B2B2B),
            foregroundColor: const Color(0xFFE6E6E6),
            shadowColor: Colors.transparent,
          ),
        ),
      ),
      home: const MainWindow(),
    );
  }
}
