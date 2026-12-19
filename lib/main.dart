import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import 'ui/main_window.dart';
import 'window_fit.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await windowManager.ensureInitialized();

  await windowManager.setTitle('GMTPC Tools');
  await windowManager.setBackgroundColor(const Color(0xFF0F0F0F));
  await windowManager.setMinimumSize(const Size(560, 420));
  await windowManager.setTitleBarStyle(
    TitleBarStyle.hidden,
    windowButtonVisibility: false,
  );
  await windowManager.setResizable(true);
  await windowManager.setMaximizable(false); // tắt nút maximize (giống WPF)

  // Kích thước khởi tạo: neo góc trên-trái của vùng hiển thị khả dụng
  // (visiblePosition/visibleSize của screen_retriever đã trừ Taskbar),
  // đủ chứa 100% nội dung tab mặc định (System) ở zoom 100%,
  // đồng thời không vượt quá vùng hiển thị. MainWindow sẽ đo lại chính xác
  // sau frame đầu và resize lại cho vừa khít.
  try {
    final visible = await getVisibleDisplay();
    final pos = visible.visiblePosition;
    final vis = visible.visibleSize;

    // Ước lượng hào phóng chiều cao nội dung tab System ở scale 1.0:
    // header 104 + tab 38 + lưới (3 hàng, 2 hàng có nút phụ) 200
    // + command 118 + footer 148 + khoảng cách 24 + chrome (title bar) 42.
    const estContentW = 990.0;
    const estContentH = 104 + 38 + 200 + 118 + 148 + 24;
    const chromeW = 16.0;
    const chromeH = 42.0;

    final targetW = math.min(estContentW + chromeW, vis.width);
    final targetH = math.min(estContentH + chromeH, vis.height);

    await windowManager.setPosition(pos);
    await windowManager.setSize(Size(targetW, targetH));
  } catch (_) {
    await windowManager.center();
  }

  await windowManager.show();
  await windowManager.focus();

  runApp(const GMTPCToolKitApp());
}

class GMTPCToolKitApp extends StatelessWidget {
  const GMTPCToolKitApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GMTPC Tools',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: false,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0F0F0F),
        primaryColor: const Color(0xFF005FB8),
        textTheme: const TextTheme(
          bodyMedium: TextStyle(color: Color(0xFFE6E6E6), fontSize: 11),
          titleMedium: TextStyle(color: Color(0xFFE6E6E6), fontSize: 13),
        ),
        checkboxTheme: CheckboxThemeData(
          checkColor: WidgetStateProperty.all(Colors.white),
          fillColor: WidgetStateProperty.resolveWith<Color>((states) {
            if (states.contains(WidgetState.selected)) {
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
