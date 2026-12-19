import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import '../constants/app_catalog.dart';
import '../models/app_item.dart';
import '../models/sub_action.dart';
import '../post_install.dart';
import '../rust_bridge.dart';
import '../window_fit.dart';

/// Cửa sổ chính — port giao diện WPF GMTPC Tools sang Flutter.
///
/// - Tab rời nền tối #262626, tab active chữ vàng.
/// - Lưới app tối đa 4 cột trong khung viền vàng, card có sub-action.
/// - Scale DPI toàn app (dropdown -/+ , Ctrl +/- , Ctrl + mouse wheel).
/// - Tự động resize cửa sổ theo nội dung tab, clamp theo vùng làm việc màn hình
///   (trừ Taskbar); nội dung vượt quá thì cuộn trong vùng lưới.
class MainWindow extends StatefulWidget {
  const MainWindow({super.key});

  @override
  State<MainWindow> createState() => _MainWindowState();
}

class _MainWindowState extends State<MainWindow> {
  // ===================== Màu sắc (Modern Dark Neon) =====================
  static const Color bgDark = Color(0xFF0B101B);
  static const Color bgDarkEnd = Color(0xFF101829);
  static const Color sidebarBg = Color(0xFF0D1320);
  static const Color panelDark = Color(0xFF131B2E);
  static const Color cardBg = Color(0xFF131B2E);
  static const Color cardSelectedBg = Color(0xFF162238);
  static const Color tabBg = Color(0xFF161F30);
  static const Color tabBorder = Color(0xFF25324B);
  static const Color tabActive = Color(0xFF38BDF8);
  static const Color tabInactive = Color(0xFF94A3B8);
  static const Color accentBlue = Color(0xFF0EA5E9);
  static const Color accentCyan = Color(0xFF22D3EE);
  static const Color accentPurple = Color(0xFF8B5CF6);
  static const Color textLight = Color(0xFFE2E8F0);
  static const Color borderGray = Color(0xFF2A364F);
  static const Color cyanInfo = Color(0xFF22D3EE);

  bool get _isDark => _darkThemeWindows;
  Color get _bg1 => _isDark ? bgDark : const Color(0xFFF4F7FB);
  Color get _bg2 => _isDark ? bgDarkEnd : const Color(0xFFEEF2F9);
  Color get _bg3 =>
      _isDark ? const Color(0xFF0D1322) : const Color(0xFFEBF0FA);
  Color get _sidebarBg => _isDark ? sidebarBg : Colors.white;
  Color get _cardBg => _isDark ? cardBg : Colors.white;
  Color get _cardSelectedBg =>
      _isDark ? cardSelectedBg : const Color(0xFFF3F6FF);
  Color get _surfaceBg => _isDark ? tabBg : Colors.white;
  Color get _textPrimary => _isDark ? textLight : const Color(0xFF0F172A);
  Color get _textMuted => _isDark ? tabInactive : const Color(0xFF475569);
  Color get _border => _isDark ? borderGray : const Color(0xFFCBD5E1);
  Color get _cmdBarBg => _isDark ? const Color(0xFF121929) : Colors.white;
  Color get _cmdBtnBg =>
      _isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9);
  Color get _cmdBtnFg => _isDark ? Colors.white : const Color(0xFF1E293B);

  // ===================== Kích thước thiết kế (scale = 1.0) =====================
  static const double _designWidth = 1140;
  static const double _headerH = 64;
  static const double _tabH = 38;
  static const double _subTabH = 30;
  static const double _commandH = 118;
  static const double _footerH = 82;
  static const double _chromeH = 40; // title bar + viền cửa sổ
  static const double _rowH = 44;
  static const double _subRowH = 74; // hàng có nút phụ trong card
  static const double _sidebarBaseH = 440; // chiều cao tối thiểu để hiện full 7 tab menu + header + footer sidebar
  static const int _cols = 3;

  static const List<String> _mainTabs = [
    'System Information',
    'Popular',
    'Office & Browser',
    'Media & Subtitle',
    'System & Partition',
    'Gaming & Remote',
    'Windows',
  ];

  static const List<String> _windowsSubTabs = [
    'Windows Setup',
    'Windows - Microsoft',
    'Windows Mod MMT',
  ];

  static const List<int> _scalePercents = [
    70,
    80,
    90,
    100,
    110,
    120,
    130,
    150,
    175,
    200,
  ];

  // ===================== Trạng thái =====================
  int _selectedTab = 0; // mặc định mở tab System Information
  int _selectedWindowsSubTab = 0;
  final Map<String, bool> _checked = {};

  double _scaleFactor = 1.0; // mặc định 100% để hiển thị toàn bộ checkbox
  bool _darkThemeWindows = true;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  // Keys đo chiều cao thật của từng khối để resize cửa sổ vừa khít nội dung
  final GlobalKey _headerKey = GlobalKey();
  final GlobalKey _tabsBlockKey = GlobalKey();
  final GlobalKey _tabsRowKey = GlobalKey();
  final GlobalKey _commandKey = GlobalKey();
  final GlobalKey _footerKey = GlobalKey();
  final GlobalKey _normalCardKey = GlobalKey();
  final GlobalKey _subCardKey = GlobalKey();

  Size? _visibleSize;
  Offset _visiblePosition = Offset.zero;
  bool _fitting = false;

  bool _isDownloading = false;
  bool _paused = false;
  double _progress = 0;
  String _statusText = '';
  String _speedText = '';
  String _progressText = '';
  String _buildText = '';
  int _segmentCount = 16;
  int _activeSegments = 0;

  // Thông tin hệ thống (GPU, CPU, RAM, Mainboard)
  bool _sysInfoLoaded = false;
  String _gpuInfo = 'Đang tải thông tin GPU...';
  String _cpuInfo = 'Đang tải thông tin CPU...';
  String _ramInfo = 'Đang tải thông tin RAM...';
  String _mbInfo = 'Đang tải thông tin Mainboard...';

  final ProcessBridge _bridge = ProcessBridge();
  bool _rustLoaded = false;

  String _selectedDrive = 'C:\\';
  List<String> _drives = ['C:\\'];
  String _tempFolder = '';

  /// Portable mode: thư mục `.portable.GMTPC.ToolKit.AIO` chứa toàn bộ dữ liệu
  /// của app. Bật khi launcher single-file truyền biến GMTPC_PORTABLE_DIR,
  /// hoặc khi exe nằm trong cây thư mục có tên `.portable.GMTPC.ToolKit.AIO`.
  String? _portableDir;

  String? _detectPortableDir() {
    final envDir = Platform.environment['GMTPC_PORTABLE_DIR'];
    if (envDir != null && envDir.isNotEmpty) return envDir;
    try {
      var dir = File(Platform.resolvedExecutable).parent;
      for (var i = 0; i < 6; i++) {
        final normalized = dir.path.replaceAll('\\', '/');
        if (normalized.endsWith('/.portable.GMTPC.ToolKit.AIO') ||
            normalized.endsWith('.portable.GMTPC.ToolKit.AIO')) {
          return dir.path;
        }
        final parent = dir.parent;
        if (parent.path == dir.path) break;
        dir = parent;
      }
    } catch (_) {}
    return null;
  }

  bool get _isSysInfoTab => _mainTabs[_selectedTab] == 'System Information';
  bool get _isWindowsTab => _mainTabs[_selectedTab] == 'Windows';
  bool get _hasChecked => _checked.values.any((v) => v);

  /// Nhân kích thước thiết kế với scaleFactor hiện tại.
  double d(double v) => v * _scaleFactor;

  int get _scalePercent => (_scaleFactor * 100).round();

  @override
  void initState() {
    super.initState();
    _buildText = _makeBuildText();
    _initDrives();
    _initRust();
    _initVisible();
    _loadSysInfo();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _autoScaleToFitScreen(),
    );
  }

  Future<void> _loadSysInfo() async {
    if (_sysInfoLoaded) return;
    _sysInfoLoaded = true;
    const script = r'''
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$ErrorActionPreference = 'SilentlyContinue'
$gpus = Get-CimInstance Win32_VideoController
$gpuText = ($gpus | ForEach-Object -Begin { $i = 1 } -Process {
  $vram = if ($_.AdapterRAM) { "{0:N2} GB" -f ($_.AdapterRAM / 1GB) } else { "N/A" }
  "=== GPU $i ===`nTên: $($_.Name)`nDriver Version: $($_.DriverVersion)`nDisplay memory (VRAM): $vram`nVideo Processor: $($_.VideoProcessor)`nĐộ phân giải: $($_.CurrentHorizontalResolution) x $($_.CurrentVerticalResolution)"
  $i++
}) -join "`n`n"

$cpus = Get-CimInstance Win32_Processor
$cpuText = ($cpus | ForEach-Object -Begin { $i = 1 } -Process {
  $arch = switch ($_.Architecture) { 9 { "x64" } 0 { "x86" } 12 { "ARM64" } default { $_.Architecture } }
  "=== CPU $i ===`nTên: $($_.Name)`nHãng sản xuất: $($_.Manufacturer)`nKiến trúc: $arch`nSocket: $($_.SocketDesignation)`nSố nhân: $($_.NumberOfCores)`nSố luồng: $($_.NumberOfLogicalProcessors)`nBase clock: $($_.MaxClockSpeed) MHz`nXung hiện tại: $($_.CurrentClockSpeed) MHz`nCache L2: $($_.L2CacheSize) KB`nCache L3: $($_.L3CacheSize) KB`nVirtualization: $($_.VirtualizationFirmwareEnabled)"
  $i++
}) -join "`n`n"

$rams = Get-CimInstance Win32_PhysicalMemory
$totalRam = ($rams | Measure-Object -Property Capacity -Sum).Sum / 1GB
$ramSlots = ($rams | ForEach-Object -Begin { $i = 1 } -Process {
  $cap = "{0:N2} GB" -f ($_.Capacity / 1GB)
  "=== RAM Slot $i ===`nDung lượng: $cap`nHãng sản xuất: $($_.Manufacturer)`nPart Number: $($_.PartNumber)`nSerial: $($_.SerialNumber)`nBank: $($_.BankLabel)`nVị trí: $($_.DeviceLocator)`nTốc độ: $($_.Speed) MHz"
  $i++
}) -join "`n`n"
$ramText = "Tổng RAM vật lý: {0:N2} GB`n`n$ramSlots" -f $totalRam

$mb = Get-CimInstance Win32_BaseBoard | Select-Object -First 1
$bios = Get-CimInstance Win32_BIOS | Select-Object -First 1
$cs = Get-CimInstance Win32_ComputerSystem | Select-Object -First 1
$mbText = "Hãng sản xuất: $($mb.Manufacturer)`nModel: $($mb.Product)`nSerial: $($mb.SerialNumber)`nVersion: $($mb.Version)`nTrạng thái: $($mb.Status)`n`nBIOS: $($bios.Manufacturer)`nBIOS Version: $($bios.SMBIOSBIOSVersion)`n`nSystem: $($cs.Manufacturer)`nSystem Model: $($cs.Model)"

Write-Output "---GPU---"
Write-Output $gpuText
Write-Output "---CPU---"
Write-Output $cpuText
Write-Output "---RAM---"
Write-Output $ramText
Write-Output "---MB---"
Write-Output $mbText
''';
    try {
      final res = await Process.run(
        'powershell',
        ['-NoProfile', '-NonInteractive', '-Command', script],
        stdoutEncoding: utf8,
      );
      if (!mounted) return;
      final out = res.stdout.toString();
      String extract(String start, String? end) {
        final sIdx = out.indexOf(start);
        if (sIdx < 0) return 'Không có dữ liệu';
        final from = sIdx + start.length;
        final eIdx = end != null ? out.indexOf(end, from) : out.length;
        final slice = (eIdx > from ? out.substring(from, eIdx) : out.substring(from)).trim();
        return slice.isEmpty ? 'Không có dữ liệu' : slice;
      }

      setState(() {
        _gpuInfo = extract('---GPU---', '---CPU---');
        _cpuInfo = extract('---CPU---', '---RAM---');
        _ramInfo = extract('---RAM---', '---MB---');
        _mbInfo = extract('---MB---', null);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _gpuInfo = 'Lỗi đọc GPU: $e';
        _cpuInfo = 'Lỗi đọc CPU: $e';
        _ramInfo = 'Lỗi đọc RAM: $e';
        _mbInfo = 'Lỗi đọc Mainboard: $e';
      });
    }
  }

  Future<void> _restartToBios() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _cardBg,
        title: Text('Restart to BIOS', style: TextStyle(color: _textPrimary)),
        content: Text(
          'Máy tính sẽ khởi động lại ngay và vào thẳng BIOS/UEFI. Tiếp tục?',
          style: TextStyle(color: _textPrimary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
            child: const Text('Khởi động lại', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (ok == true) {
      await Process.run('shutdown', ['/r', '/fw', '/t', '0']);
    }
  }

  Future<void> _initVisible() async {
    try {
      final visible = await getVisibleDisplay();
      _visibleSize = visible.visibleSize;
      _visiblePosition = visible.visiblePosition;
    } catch (_) {
      _visibleSize = getWorkAreaSize();
    }
  }

  String _makeBuildText() {
    final now = DateTime.now();
    String p2(int n) => n.toString().padLeft(2, '0');
    return '${now.year}-${p2(now.month)}-${p2(now.day)} / ${p2(now.hour)}:${p2(now.minute)}:${p2(now.second)}';
  }

  void _initDrives() {
    final found = <String>[];
    for (var c = 65; c <= 90; c++) {
      final root = '${String.fromCharCode(c)}:\\';
      try {
        if (Directory(root).existsSync()) found.add(root);
      } catch (_) {}
    }
    if (found.isEmpty) found.add('C:\\');
    _drives = found;
    _portableDir = _detectPortableDir();
    final temp = Platform.environment['TEMP'] ?? 'C:\\Temp';
    final letter = temp.length >= 2 ? temp[0] : 'C';
    _selectedDrive = found.contains('$letter:\\') ? '$letter:\\' : found.first;
    _applyDrive(_selectedDrive);
  }

  void _applyDrive(String root) {
    _selectedDrive = root;
    // Portable mode: dữ liệu nằm trong .portable.GMTPC.ToolKit.AIO\GMTPC
    // cạnh exe — không phụ thuộc ổ đĩa, copy folder đi là chạy tiếp được.
    _tempFolder = _portableDir != null
        ? '$_portableDir\\GMTPC'
        : '${root}GMTPC';
    try {
      Directory(_tempFolder).createSync(recursive: true);
    } catch (_) {}
  }

  Future<void> _initRust() async {
    _rustLoaded = await _bridge.exists();
    if (mounted) setState(() {});
  }

  // ===================== Scale DPI =====================

  void _setScale(double v) {
    final snapped = (v.clamp(0.7, 2.0) * 20).round() / 20; // bước 5%
    if ((snapped - _scaleFactor).abs() < 0.001) return;
    if (snapped > _scaleFactor && _visibleSize != null) {
      final ratio = snapped / _scaleFactor;
      final estH = (_measuredGridHeight(_currentTabItems()) +
              (_isSysInfoTab ? 0.0 : d(_commandH) + d(_footerH)) +
              d(_headerH) +
              d(48)) *
          ratio;
      if (estH > _visibleSize!.height) return;
    }
    setState(() => _scaleFactor = snapped);
    WidgetsBinding.instance.addPostFrameCallback((_) => _autoFitWindow());
  }

  void _zoomIn() => _setScale(_scaleFactor + 0.1);
  void _zoomOut() => _setScale(_scaleFactor - 0.1);

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    if (!ctrl) return KeyEventResult.ignored;
    final k = event.logicalKey;
    if (k == LogicalKeyboardKey.equal ||
        k == LogicalKeyboardKey.numpadAdd ||
        k == LogicalKeyboardKey.add) {
      _zoomIn();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.minus ||
        k == LogicalKeyboardKey.numpadSubtract) {
      _zoomOut();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.digit0 || k == LogicalKeyboardKey.numpad0) {
      _setScale(1.0);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    if (!HardwareKeyboard.instance.isControlPressed) return;
    // Lăn lên = zoom in, lăn xuống = zoom out
    if (event.scrollDelta.dy < 0) {
      _zoomIn();
    } else if (event.scrollDelta.dy > 0) {
      _zoomOut();
    }
  }

  // ===================== Auto-fit cửa sổ =====================

  List<AppItem> _currentTabItems() {
    final List<AppItem> base;
    switch (_selectedTab) {
      case 1:
        base = AppCatalog.byCategory('Popular');
        break;
      case 2:
        base = [
          ...AppCatalog.byCategory('Office'),
          ...AppCatalog.byCategory('Browser'),
        ];
        break;
      case 3:
        base = [
          ...AppCatalog.byCategory('Multimedia'),
          ...AppCatalog.byCategory('Subtitle'),
        ];
        break;
      case 4:
        base = [
          ...AppCatalog.byCategory('System'),
          ...AppCatalog.byCategory('Partition'),
          ...AppCatalog.byCategory('Driver'),
        ];
        break;
      case 5:
        base = [
          ...AppCatalog.byCategory('Gaming'),
          ...AppCatalog.byCategory('Remote Desktop'),
        ];
        break;
      case 6:
        base = [
          ...AppCatalog.byCategory('Windows Setup'),
          ...AppCatalog.byCategory('Windows - Microsoft'),
          ...AppCatalog.byCategory('Windows Mod MMT'),
        ];
        break;
      default:
        base = const [];
        break;
    }
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return base;
    return base
        .where((it) => it.label.toLowerCase().contains(q))
        .toList();
  }

  double? _heightOf(GlobalKey key) => key.currentContext?.size?.height;
  double? _widthOf(GlobalKey key) => key.currentContext?.size?.width;

  /// Chiều cao lưới theo số đo thật của card (fallback theo hằng số thiết kế).
  double _measuredGridHeight(List<AppItem> items) {
    if (_isSysInfoTab) return d(540);
    if (items.isEmpty) return d(56);
    final normalH = _heightOf(_normalCardKey) ?? d(_rowH);
    final subH = _heightOf(_subCardKey) ?? d(_rowH + _subRowH);
    var total = 0.0;
    var rows = 0;
    for (var i = 0; i < items.length; i += _cols) {
      rows++;
      final rowItems = items.skip(i).take(_cols);
      total += rowItems.any((e) => e.subActions.isNotEmpty) ? subH : normalH;
    }
    total += (rows - 1) * d(8); // runSpacing
    return total + d(16) + d(3); // padding cuộn + viền khung vàng
  }

  /// Đo chiều cao THẬT của toàn bộ nội dung (header/tab/command/footer/card)
  /// rồi resize cửa sổ để hiển thị 100% checkbox. Chỉ khi chạm trần
  /// visibleSize (đã trừ Taskbar) mới giữ nguyên khung và cuộn trong lưới.
  /// Giữ nguyên vị trí neo hiện tại, chỉ dịch lên/trái nếu đáy/phải tràn
  /// ra khỏi vùng hiển thị.
  Future<void> _autoFitWindow() async {
    if (!mounted || _fitting) return;
    _fitting = true;
    try {
      if (_visibleSize == null) {
        final visible = await getVisibleDisplay();
        _visibleSize = visible.visibleSize;
        _visiblePosition = visible.visiblePosition;
      }
      final visible = _visibleSize ?? const Size(1280, 720);
      final items = _currentTabItems();

      final headerH = _heightOf(_headerKey) ?? d(_headerH);
      final tabsBlockH =
          _heightOf(_tabsBlockKey) ??
          d(_tabH + (_isWindowsTab ? _subTabH + 4 : 0));
      final commandH = _isSysInfoTab
          ? 0.0
          : (_heightOf(_commandKey) ?? d(_commandH));
      final footerH = _isSysInfoTab
          ? 0.0
          : (_heightOf(_footerKey) ?? d(_footerH));
      final gridH = _measuredGridHeight(items);

      // header + khoảng cách d(8) + padding panel d(8)*2 + tabs + gap d(6)
      // + lưới + command + footer
      final neededContentH = math.max(
        headerH +
            d(8) +
            d(16) +
            tabsBlockH +
            d(6) +
            gridH +
            commandH +
            footerH,
        d(_sidebarBaseH + 32),
      );

      // Phần khung cửa sổ (title bar + viền): đo từ kích thước cửa sổ thật
      var chromeH = _chromeH;
      var chromeW = 16.0;
      try {
        final body = MediaQuery.of(context).size;
        final winSize = await windowManager.getSize();
        if (!mounted) return;
        if (winSize.height > 0) {
          chromeH = (winSize.height - body.height).clamp(24.0, 90.0);
        }
        if (winSize.width > 0) {
          chromeW = (winSize.width - body.width).clamp(0.0, 40.0);
        }
      } catch (_) {}

      final tabsNaturalW = _widthOf(_tabsRowKey) ?? 0;
      final neededContentW = math.max(
        _designWidth * _scaleFactor,
        tabsNaturalW + d(32),
      );

      final targetW = (neededContentW + chromeW).clamp(560.0, visible.width);
      final targetH = (neededContentH + chromeH).clamp(420.0, visible.height);

      await windowManager.setSize(Size(targetW, targetH));

      // Giữ neo hiện tại; chỉ dịch khi tràn khỏi vùng hiển thị khả dụng
      try {
        final pos = await windowManager.getPosition();
        var x = pos.dx;
        var y = pos.dy;
        final maxX = _visiblePosition.dx + visible.width - targetW;
        final maxY = _visiblePosition.dy + visible.height - targetH;
        if (x > maxX) x = maxX;
        if (y > maxY) y = maxY;
        if (x < _visiblePosition.dx) x = _visiblePosition.dx;
        if (y < _visiblePosition.dy) y = _visiblePosition.dy;
        if (x != pos.dx || y != pos.dy) {
          await windowManager.setPosition(Offset(x, y));
        }
      } catch (_) {}
    } catch (_) {
      // Bỏ qua lỗi resize (không chặn UI)
    } finally {
      _fitting = false;
    }
  }

  Future<void> _autoScaleToFitScreen() async {
    if (!mounted) return;
    if (_visibleSize == null) {
      final visible = await getVisibleDisplay();
      _visibleSize = visible.visibleSize;
      _visiblePosition = visible.visiblePosition;
    }
    if (!mounted) return;
    final vis = _visibleSize ?? const Size(1280, 720);
    final items = _currentTabItems();

    // Tính chiều cao nội dung ở scale 1.0
    final curScale = _scaleFactor;
    final gridH1 = _measuredGridHeight(items) / curScale;
    final headerH1 = (_heightOf(_headerKey) ?? d(_headerH)) / curScale;
    final tabsH1 =
        (_heightOf(_tabsBlockKey) ?? (_isWindowsTab ? _subTabH + 4.0 : 0.0)) /
            curScale;
    final cmdH1 = _isSysInfoTab
        ? 0.0
        : ((_heightOf(_commandKey) ?? d(_commandH)) / curScale);
    final footH1 = _isSysInfoTab
        ? 0.0
        : ((_heightOf(_footerKey) ?? d(_footerH)) / curScale);
    final baseH = math.max(
      headerH1 + 8 + 16 + tabsH1 + 6 + gridH1 + cmdH1 + footH1,
      _sidebarBaseH + 32,
    );

    const chromeH = 40.0;
    const chromeW = 16.0;
    final maxScaleH = (vis.height - chromeH) / baseH;
    final maxScaleW = (vis.width - chromeW) / _designWidth;
    final best = math.min(maxScaleH, maxScaleW).clamp(0.7, 2.0);
    final snapped = (best * 20).floor() / 20.0;

    if ((snapped - _scaleFactor).abs() >= 0.001) {
      setState(() => _scaleFactor = snapped);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _autoFitWindow());
  }

  void _selectTab(int index) {
    setState(() {
      _selectedTab = index;
      _selectedWindowsSubTab = 0;
      _scaleFactor = 1.0;
    });
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _autoScaleToFitScreen(),
    );
  }

  void _selectWindowsSubTab(int index) {
    setState(() {
      _selectedWindowsSubTab = index;
      _scaleFactor = 1.0;
    });
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _autoScaleToFitScreen(),
    );
  }

  // ===================== Chọn app / cài đặt =====================

  void _toggle(String id, bool value) {
    setState(() => _checked[id] = value);
  }

  void _selectAll() {
    setState(() {
      for (final a in _currentTabItems()) {
        _checked[a.id] = true;
      }
    });
  }

  void _selectNone() {
    setState(() {
      for (final a in _currentTabItems()) {
        _checked[a.id] = false;
      }
    });
  }

  void _selectNoneAllTabs() {
    setState(() {
      _checked.clear();
      for (final a in AppCatalog.all) {
        _checked[a.id] = false;
      }
    });
  }

  Future<void> _installSelected() async {
    if (!_rustLoaded) {
      _showMsg(
        'Rust download engine chưa sẵn sàng (thiếu gmtp_downloader.exe).',
        'Lỗi',
      );
      return;
    }
    if (!_hasChecked) return;

    setState(() {
      _isDownloading = true;
      _paused = false;
      _progress = 0;
      _activeSegments = 0;
      _statusText = 'Bắt đầu cài đặt...';
      _speedText = '';
      _progressText = '';
    });

    final items = <AppItem>[];
    for (final a in AppCatalog.all) {
      if ((_checked[a.id] ?? false)) items.add(a);
    }

    for (final item in items) {
      if (!_isDownloading) break;
      await _installItem(item);
      if (!_isDownloading || _paused) break;
      if (mounted) {
        setState(() => _checked[item.id] = false);
      }
    }

    if (mounted) {
      setState(() {
        _isDownloading = false;
        _progress = 1;
        _statusText = 'Hoàn tất tất cả!';
        _progressText = '';
        _speedText = '';
      });
    }
  }

  Future<void> _installItem(AppItem item) async {
    setState(() {
      _statusText = 'Đang tải ${item.label}...';
      _speedText = '';
      _progressText = '';
    });

    if (item.downloadUrl == null || item.downloadUrl!.isEmpty) {
      if (postInstallIds.contains(item.id)) {
        // Các app không có installer riêng (vd: Activate/Deactivate/Pause Windows, Foxit)
        // chỉ có logic post-install — chạy trực tiếp.
        await runPostInstall(
          item.id,
          PostInstallContext(
            tempFolder: _tempFolder,
            desktopPath: _desktopPath,
            setStatus: (m) => setState(() => _statusText = m),
          ),
        );
        return;
      }
      setState(() => _statusText = '${item.label}: không có link trực tiếp.');
      await Future.delayed(const Duration(seconds: 1));
      return;
    }

    final dest = '$_tempFolder${_safeFileName(item.label)}';
    final segments = _segmentCount.clamp(1, 16);

    // IDM (WPF Step 1-2): đóng IDM đang chạy + xoá IDMan.exe.bak trước khi tải.
    if (item.id == 'ChkInstallIDM') {
      await prepareIdmInstall(
        PostInstallContext(
          tempFolder: _tempFolder,
          desktopPath: _desktopPath,
          setStatus: (m) => setState(() => _statusText = m),
        ),
      );
    }

    try {
      await for (final p in _bridge.downloadStart(
        url: item.downloadUrl!,
        dest: dest,
        segments: segments,
      )) {
        if (!mounted || !_isDownloading) break;
        setState(() {
          _progress = p.totalBytes > 0 ? p.bytesDone / p.totalBytes : 0;
          _speedText = '${_formatBytes(p.speedBps)}/s';
          _progressText = '${p.overallPercent}%';
          _activeSegments = p.activeSegments;
        });
        if (p.overallPercent >= 100 || _paused) break;
      }

      if (_paused) {
        await _bridge.cancel();
        if (mounted) setState(() => _statusText = 'Đã tạm dừng.');
        return;
      }

      setState(() {
        _statusText = 'Đang cài đặt ${item.label}...';
        _speedText = '';
      });

      await _runInstaller(dest, item.installArgs ?? '');

      // Chạy logic "sau khi cài" (post-install) — installer đã chạy xong.
      await runPostInstall(
        item.id,
        PostInstallContext(
          tempFolder: _tempFolder,
          desktopPath: _desktopPath,
          setStatus: (m) => setState(() => _statusText = m),
        ),
      );

      if (mounted) {
        setState(() {
          _statusText = '${item.label} hoàn tất!';
          _progressText = '';
        });
      }

      try {
        File(dest).delete();
      } catch (_) {}
    } catch (e) {
      if (mounted) setState(() => _statusText = 'Lỗi ${item.label}: $e');
    }
  }

  Future<void> _runInstaller(String path, String args) async {
    if (!File(path).existsSync()) return;
    // Tách chuỗi argument như ProcessStartInfo.Arguments của WPF
    // (vd: "/s /a /u /o /quiet /skipdlgst" -> từng token riêng).
    final argList = args.split(' ').where((a) => a.isNotEmpty).toList();
    final proc = await Process.start(path, argList, runInShell: true);
    await proc.exitCode; // Chờ installer kết thúc (Process.WaitForExit)
    await Future.delayed(const Duration(seconds: 2));
  }

  String _safeFileName(String name) {
    final safe = name.replaceAll(RegExp(r'[^\w\s-]'), '_');
    return '$safe.exe';
  }

  String _formatBytes(double bps) {
    if (bps < 1024) return bps.toStringAsFixed(0);
    if (bps < 1024 * 1024) return '${(bps / 1024).toStringAsFixed(1)} KB';
    return '${(bps / 1024 / 1024).toStringAsFixed(1)} MB';
  }

  void _showMsg(String msg, String title) {
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: panelDark,
        title: Text(title, style: const TextStyle(color: textLight)),
        content: Text(msg, style: const TextStyle(color: textLight)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK', style: TextStyle(color: accentBlue)),
          ),
        ],
      ),
    );
  }

  void _runSubAction(AppItem item, SubAction sa) {
    if (sa.id == 'BtnFixIDMExtension') {
      _fixIdmExtension(sa.urls);
      return;
    }
    switch (sa.type) {
      case SubActionType.openUrls:
        for (final url in sa.urls) {
          _openUrl(url);
        }
        break;
      case SubActionType.downloadAndRun:
        _downloadAndRun(sa);
        break;
      case SubActionType.downloadRunWithArgs:
        _downloadRunWithArgs(sa);
        break;
      case SubActionType.downloadToDesktop:
        _downloadToDesktop(sa);
        break;
      case SubActionType.runPowerShellRunAs:
        _runPowerShellRunAs(sa);
        break;
      case SubActionType.runKeyDialog:
        _showNetLimiterKeyDialog();
        break;
      case SubActionType.runExternalFile:
        _runExternalFile(sa);
        break;
      case SubActionType.runBidPatchAndOpenBid:
        _runBidPatchAndOpenBid();
        break;
      case SubActionType.defenderControl:
        _runDefenderControl();
        break;
    }
  }

  Future<void> _fixIdmExtension(List<String> urls) async {
    final pf86 = Platform.environment['ProgramFiles(x86)'] ?? r'C:\Program Files (x86)';
    final pf = Platform.environment['ProgramFiles'] ?? r'C:\Program Files';
    final candidates = [
      '$pf86\\Internet Download Manager\\IDMan.exe',
      '$pf\\Internet Download Manager\\IDMan.exe',
    ];
    String? idmPath;
    for (final path in candidates) {
      if (await File(path).exists()) {
        idmPath = path;
        break;
      }
    }

    for (var i = 1; i <= 5; i++) {
      if (mounted) {
        setState(
          () => _statusText = 'Đang tắt và mở lại IDM ($i/5) để fix extension...',
        );
      }
      try {
        await Process.run('taskkill', ['/f', '/im', 'IDMan.exe']);
      } catch (_) {}
      await Future.delayed(const Duration(milliseconds: 500));

      if (idmPath != null) {
        try {
          await Process.start(idmPath, [], mode: ProcessStartMode.detached);
        } catch (_) {}
      }
      await Future.delayed(const Duration(seconds: 1));
    }

    for (final url in urls) {
      _openUrl(url);
    }
    if (mounted) {
      setState(
        () => _statusText = 'Đã tắt/mở IDM 5 lần và mở trang cài extension.',
      );
    }
  }

  // ---------- Helpers chung cho các SubAction handler ----------

  String get _desktopPath {
    final home = Platform.environment['USERPROFILE'];
    if (home == null || home.isEmpty) return '';
    return '$home\\Desktop';
  }

  Future<void> _openUrl(String url) async {
    try {
      await Process.start('rundll32', ['url.dll,FileProtocolHandler', url]);
    } catch (_) {}
  }

  Future<void> _downloadFile(String url, String dest) async {
    var current = url;
    final client = HttpClient();
    try {
      for (var i = 0; i < 5; i++) {
        final request = await client.getUrl(Uri.parse(current));
        final response = await request.close();
        final status = response.statusCode;
        if (status == 301 || status == 302 || status == 307 || status == 308) {
          final location = response.headers.value(HttpHeaders.locationHeader);
          if (location == null || location.isEmpty) break;
          final resolved = Uri.parse(location);
          current = resolved.isAbsolute
              ? location
              : resolved.resolve(current).toString();
          continue;
        }
        if (status != 200) {
          throw Exception('HTTP $status for $current');
        }
        final sink = File(dest).openWrite();
        await for (final chunk in response) {
          sink.add(chunk);
        }
        await sink.close();
        return;
      }
    } finally {
      client.close();
    }
  }

  bool _processExistsByName(String name) {
    try {
      // tasklist báo IMAGENAME dạng 'IDMan.exe'/'BID.exe' — chuẩn hoá '.exe'
      // + so khớp không phân biệt hoa thường (như GetProcessesByName của WPF).
      final exe = name.toLowerCase().endsWith('.exe') ? name : '$name.exe';
      final res = Process.runSync('tasklist', [
        '/FI',
        'IMAGENAME eq $exe',
        '/FO',
        'CSV',
        '/NH',
      ]);
      final out = (res.stdout as String).toLowerCase();
      return out.contains('"${exe.toLowerCase()}"');
    } catch (_) {
      return false;
    }
  }

  Future<void> _waitForProcessExitByName(String name) async {
    while (_processExistsByName(name)) {
      await Future.delayed(const Duration(milliseconds: 500));
    }
  }

  Future<bool> _isAdmin() async {
    try {
      final res = await Process.run('powershell.exe', [
        '-NoProfile',
        '-Command',
        'if ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent().IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { exit 0 } else { exit 1 }',
      ]);
      return res.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  // ---------- Handler từng loại SubAction ----------

  Future<void> _downloadAndRun(SubAction sa) async {
    final dest = '$_tempFolder/${sa.fileName ?? sa.label}';
    setState(() => _statusText = 'Đang tải ${sa.fileName ?? sa.label}...');
    try {
      await _downloadFile(sa.url!, dest);
      setState(
        () => _statusText =
            '${sa.fileName ?? sa.label} đã tải xong. Đang chạy...',
      );
      final proc = await Process.start(dest, const []);
      final code = await proc.exitCode;
      setState(
        () => _statusText = code == 0
            ? '${sa.fileName ?? sa.label} hoàn tất!'
            : 'Mã lỗi: $code',
      );
      try {
        File(dest).delete();
      } catch (_) {}
    } catch (e) {
      setState(() => _statusText = 'Lỗi: $e');
    }
  }

  Future<void> _downloadRunWithArgs(SubAction sa) async {
    final dest = '$_tempFolder/${sa.fileName ?? sa.label}';
    setState(() => _statusText = 'Đang tải ${sa.fileName ?? sa.label}...');
    try {
      await _downloadFile(sa.url!, dest);
      setState(
        () => _statusText =
            '${sa.fileName ?? sa.label} đã tải xong. Đang chạy...',
      );
      final proc = await Process.start(dest, [sa.args!]);
      final code = await proc.exitCode;
      setState(
        () => _statusText = code == 0
            ? '${sa.fileName ?? sa.label} hoàn tất!'
            : 'Mã lỗi: $code',
      );
      try {
        File(dest).delete();
      } catch (_) {}
    } catch (e) {
      setState(() => _statusText = 'Lỗi: $e');
    }
  }

  Future<void> _downloadToDesktop(SubAction sa) async {
    final dest = '$_desktopPath/${sa.fileName ?? sa.label}';
    setState(
      () => _statusText = 'Đang tải ${sa.fileName ?? sa.label} về Desktop...',
    );
    try {
      await _downloadFile(sa.url!, dest);
      setState(
        () => _statusText = '${sa.fileName ?? sa.label} đã tải về Desktop!',
      );
    } catch (e) {
      setState(() => _statusText = 'Lỗi: $e');
    }
  }

  Future<void> _runExternalFile(SubAction sa) async {
    final path = sa.fixedPath!;
    if (!File(path).existsSync()) {
      setState(() => _statusText = 'Không tìm thấy file: $path');
      return;
    }
    setState(() => _statusText = 'Đang chạy file...');
    final proc = await Process.start(path, const []);
    final code = await proc.exitCode;
    setState(() => _statusText = code == 0 ? 'Hoàn tất' : 'Mã lỗi: $code');
  }

  Future<void> _runPowerShellRunAs(SubAction sa) async {
    if (!await _isAdmin()) {
      setState(() => _statusText = 'Cần quyền Administrator để chạy lệnh này.');
      return;
    }
    final c = sa.command!;
    final start = c.indexOf('"');
    final end = c.lastIndexOf('"');
    final command = c.substring(start + 1, end);
    setState(() => _statusText = 'Đang chạy lệnh...');
    try {
      final proc = await Process.start('powershell.exe', [
        '-NoProfile',
        '-ExecutionPolicy',
        'Bypass',
        '-Command',
        command,
      ]);
      final code = await proc.exitCode;
      setState(
        () => _statusText = code == 0 ? 'Lệnh đã chạy xong!' : 'Mã lỗi: $code',
      );
    } catch (e) {
      setState(() => _statusText = 'Lỗi: $e');
    }
  }

  Widget _keyRow(String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: TextEditingController(text: value),
              readOnly: true,
              style: TextStyle(color: textLight, fontSize: d(11)),
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
              ),
            ),
          ),
          IconButton(
            icon: Icon(Icons.copy, size: d(14), color: textLight),
            onPressed: () async {
              try {
                await Clipboard.setData(ClipboardData(text: value));
                setState(() => _statusText = 'Đã copy: $value');
              } catch (_) {}
            },
          ),
        ],
      ),
    );
  }

  void _showNetLimiterKeyDialog() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: panelDark,
        title: const Text('NetLimiter Key', style: TextStyle(color: textLight)),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _keyRow('Vladimir Putin #2'),
              const SizedBox(height: 4),
              _keyRow('XLEVD-PNASB-6A3BD-Z72GJ-SPAH7'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK', style: TextStyle(color: textLight)),
          ),
        ],
      ),
    );
  }

  Future<void> _runBidPatchAndOpenBid() async {
    setState(() => _statusText = 'Click vào nút Install rồi tắt');
    await Future.delayed(const Duration(seconds: 1));
    setState(() => _statusText = 'Đang tải BID patch...');
    const patchUrl =
        'https://github.com/ghostminhtoan/MMT/releases/download/activate/Bulk.image.downloader.patch.exe';
    final patchPath = '$_tempFolder/Bulk.image.downloader.patch.exe';
    try {
      await _downloadFile(patchUrl, patchPath);
      setState(() => _statusText = 'Đang chạy BID patch...');
      final proc = await Process.start(patchPath, const []);
      final code = await proc.exitCode;
      setState(
        () => _statusText = code == 0 ? 'Patch BID hoàn tất!' : 'Mã lỗi: $code',
      );
      try {
        File(patchPath).delete();
      } catch (_) {}
      setState(() => _statusText = 'Đang chờ BID tắt...');
      await _waitForProcessExitByName('BID');
      await Future.delayed(const Duration(seconds: 1));
      final bidExe =
          '${Platform.environment['ProgramFiles']}\\Bulk Image Downloader\\BID.exe';
      if (File(bidExe).existsSync()) {
        setState(() => _statusText = 'Đang mở BID...');
        try {
          await Process.start(bidExe, const []);
        } catch (_) {}
      } else {
        setState(() => _statusText = 'Không tìm thấy BID.exe');
      }
    } catch (e) {
      setState(() => _statusText = 'Lỗi: $e');
    }
  }

  Future<void> _runDefenderControl() async {
    setState(() => _statusText = 'Bật tắt quá trình Defender Control...');
    if (await _isAdmin()) {
      await _addDefenderExclusion(_tempFolder);
      await _addDefenderExclusion(
        '${Platform.environment['ProgramFiles(x86)']}\\DefenderControl',
      );
    }
    const vbsUrl =
        'https://raw.githubusercontent.com/ghostminhtoan/MMT/refs/heads/main/windefend%20off.vbs';
    final vbsPath = '$_tempFolder/windefend off.vbs';
    try {
      await _downloadFile(vbsUrl, vbsPath);
      setState(() => _statusText = 'Đang chạy windefend off.vbs...');
      final proc = await Process.start('cscript.exe', ['"$vbsPath"']);
      await proc.exitCode;
      try {
        File(vbsPath).delete();
      } catch (_) {}
    } catch (e) {
      setState(() => _statusText = 'Lỗi: $e');
    }
    final proceed = await _confirmDefenderControl();
    if (proceed ?? false) {
      const exeUrl =
          'https://raw.githubusercontent.com/ghostminhtoan/MMT/main/Defender%20Control.exe';
      final exePath = '$_tempFolder/Defender Control.exe';
      try {
        await _downloadFile(exeUrl, exePath);
        setState(() => _statusText = 'Đang chạy Defender Control...');
        final proc = await Process.start(exePath, ['/s -p1111']);
        await proc.exitCode;
        try {
          File(exePath).delete();
        } catch (_) {}
      } catch (e) {
        setState(() => _statusText = 'Lỗi: $e');
      }
    }
    setState(() => _statusText = 'hoàn thành quá trình Defender Control!');
  }

  Future<bool?> _confirmDefenderControl() async {
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: panelDark,
        title: const Text(
          'Defender Control',
          style: TextStyle(color: textLight),
        ),
        content: const Text(
          'Nếu đã tắt tamper protection thì bấm Yes để tải Defender Control vào',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('No', style: TextStyle(color: textLight)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Yes', style: TextStyle(color: textLight)),
          ),
        ],
      ),
    );
  }

  Future<void> _addDefenderExclusion(String path) async {
    final full = 'Add-MpPreference -ExclusionPath "$path" -Force';
    try {
      final proc = await Process.start('powershell.exe', [
        '-NoProfile',
        '-Command',
        full,
      ]);
      await proc.exitCode;
    } catch (_) {}
  }

  void _openFolder() {
    try {
      Process.start('explorer', [_tempFolder]);
    } catch (_) {}
  }

  // ===================== Build =====================

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerSignal: _onPointerSignal,
        child: Scaffold(
          backgroundColor: _bg1,
          body: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [_bg1, _bg2, _bg3],
              ),
            ),
            child: Column(
              children: [
                _buildTitleBar(),
                Expanded(
                  child: Row(
                    children: [
                      _buildSidebar(),
                      Expanded(
                        child: Column(
                          children: [
                            _buildTopBar(),
                            Expanded(child: _buildTabsPanel()),
                            if (!_isSysInfoTab) ...[
                              _buildCommandBar(),
                              _buildFooter(),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _panel({required Widget child, Key? key}) {
    return Container(
      key: key,
      margin: EdgeInsets.symmetric(horizontal: d(8)),
      decoration: BoxDecoration(
        color: panelDark.withAlpha(180),
        borderRadius: BorderRadius.circular(d(12)),
      ),
      child: child,
    );
  }

  // ----- Custom Title Bar (nút Close luôn màu đỏ) -----
  Widget _buildTitleBar() {
    return Container(
      height: d(32),
      color: _isDark ? const Color(0xFF090D16) : const Color(0xFFE2E8F0),
      child: Row(
        children: [
          Expanded(
            child: DragToMoveArea(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: d(12)),
                child: Row(
                  children: [
                    Icon(Icons.flutter_dash, size: d(15), color: accentCyan),
                    SizedBox(width: d(8)),
                    Text(
                      'GMTPC Tools',
                      style: TextStyle(
                        color: _textPrimary,
                        fontSize: d(12),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // Nút Minimize
          InkWell(
            onTap: () => windowManager.minimize(),
            child: SizedBox(
              width: d(44),
              height: d(32),
              child: Icon(
                Icons.remove,
                size: d(16),
                color: _textPrimary,
              ),
            ),
          ),
          // Nút Close luôn màu đỏ kể cả khi không hover
          Material(
            color: const Color(0xFFDC2626),
            child: InkWell(
              onTap: () => windowManager.close(),
              hoverColor: const Color(0xFFB91C1C),
              child: SizedBox(
                width: d(46),
                height: d(32),
                child: Icon(
                  Icons.close,
                  size: d(16),
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  IconData _tabIcon(int index) {
    switch (index) {
      case 0:
        return Icons.info_outline_rounded;
      case 1:
        return Icons.star_border_rounded;
      case 2:
        return Icons.work_outline_rounded;
      case 3:
        return Icons.video_library_outlined;
      case 4:
        return Icons.settings_outlined;
      case 5:
        return Icons.sports_esports_outlined;
      case 6:
        return Icons.window_outlined;
      default:
        return Icons.apps_rounded;
    }
  }

  // ----- Left Sidebar -----
  Widget _buildSidebar() {
    return Container(
      width: d(220),
      decoration: BoxDecoration(
        color: _sidebarBg,
        border: Border(right: BorderSide(color: _border.withAlpha(140))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(d(16), d(16), d(16), d(12)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ShaderMask(
                  shaderCallback: (bounds) => const LinearGradient(
                    colors: [accentCyan, accentPurple],
                  ).createShader(bounds),
                  child: Text(
                    'GMTPC Tools',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: d(20),
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
                SizedBox(height: d(4)),
                Row(
                  children: [
                    Icon(
                      Icons.flutter_dash,
                      size: d(13),
                      color: accentCyan,
                    ),
                    SizedBox(width: d(5)),
                    Expanded(
                      child: Text(
                        'Tác giả: Ma Minh Toàn 1993',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: _textMuted,
                          fontSize: d(10.5),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: EdgeInsets.symmetric(horizontal: d(10), vertical: d(4)),
              itemCount: _mainTabs.length,
              itemBuilder: (context, i) {
                final active = i == _selectedTab;
                return Padding(
                  padding: EdgeInsets.only(bottom: d(3)),
                  child: InkWell(
                    onTap: () => _selectTab(i),
                    borderRadius: BorderRadius.circular(d(8)),
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: d(12),
                        vertical: d(8.5),
                      ),
                      decoration: BoxDecoration(
                        gradient: active
                            ? const LinearGradient(
                                colors: [accentBlue, accentPurple],
                              )
                            : null,
                        borderRadius: BorderRadius.circular(d(8)),
                        boxShadow: active
                            ? [
                                BoxShadow(
                                  color: accentBlue.withAlpha(70),
                                  blurRadius: d(10),
                                  offset: Offset(0, d(2)),
                                ),
                              ]
                            : null,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _tabIcon(i),
                            size: d(16),
                            color: active ? Colors.white : _textMuted,
                          ),
                          SizedBox(width: d(10)),
                          Expanded(
                            child: Text(
                              _mainTabs[i],
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: active ? Colors.white : _textPrimary,
                                fontSize: d(12),
                                fontWeight:
                                    active ? FontWeight.w600 : FontWeight.normal,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(d(12), d(8), d(12), d(12)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: d(36),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF10B981), Color(0xFF059669)],
                    ),
                    borderRadius: BorderRadius.circular(d(8)),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF10B981).withAlpha(60),
                        blurRadius: d(8),
                        offset: Offset(0, d(2)),
                      ),
                    ],
                  ),
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Process.start('cmd', [
                        '/c',
                        'start',
                        '',
                        'https://tinyurl.com/gmtpcdonate',
                      ]);
                    },
                    icon: Icon(Icons.favorite_border, size: d(15)),
                    label: Text(
                      'Ủng hộ tác giả',
                      style: TextStyle(
                        fontSize: d(12),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      foregroundColor: Colors.white,
                      shadowColor: Colors.transparent,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(d(8)),
                      ),
                    ),
                  ),
                ),
                SizedBox(height: d(10)),
                Row(
                  children: [
                    GestureDetector(
                      onTap: () => setState(
                        () => _darkThemeWindows = !_darkThemeWindows,
                      ),
                      child: Container(
                        width: d(36),
                        height: d(20),
                        padding: EdgeInsets.all(d(3)),
                        alignment: _darkThemeWindows
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        decoration: BoxDecoration(
                          color: _darkThemeWindows
                              ? accentBlue
                              : const Color(0xFF2A364F),
                          borderRadius: BorderRadius.circular(d(10)),
                        ),
                        child: Container(
                          width: d(14),
                          height: d(14),
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: d(8)),
                    Expanded(
                      child: Text(
                        'Dark Theme Windows',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: _textPrimary, fontSize: d(11)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ----- Top Bar -----
  Widget _buildTopBar() {
    return Container(
      key: _headerKey,
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(d(16), d(12), d(16), d(8)),
      child: Wrap(
        spacing: d(12),
        runSpacing: d(8),
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // Search box
          ConstrainedBox(
            constraints: BoxConstraints(minWidth: d(180), maxWidth: d(260)),
            child: Container(
              height: d(34),
              decoration: BoxDecoration(
                color: _surfaceBg,
                borderRadius: BorderRadius.circular(d(8)),
                border: Border.all(color: _border),
              ),
              child: TextField(
                controller: _searchController,
                onChanged: (v) => setState(() => _searchQuery = v),
                style: TextStyle(color: _textPrimary, fontSize: d(12)),
                decoration: InputDecoration(
                  hintText: 'Tìm kiếm ứng dụng...',
                  hintStyle: TextStyle(
                    color: _textMuted.withAlpha(150),
                    fontSize: d(12),
                  ),
                  prefixIcon: Icon(
                    Icons.search,
                    size: d(16),
                    color: _textMuted,
                  ),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(vertical: d(8)),
                ),
              ),
            ),
          ),
          // Defender info badge
          Container(
            padding: EdgeInsets.symmetric(horizontal: d(12), vertical: d(6)),
            decoration: BoxDecoration(
              color: _isDark ? const Color(0xFF0F2434) : const Color(0xFFECFEFF),
              borderRadius: BorderRadius.circular(d(8)),
              border: Border.all(
                color: _isDark ? accentCyan.withAlpha(120) : const Color(0xFFA5F3FC),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.verified_user_outlined,
                  size: d(16),
                  color: _isDark ? accentCyan : const Color(0xFF0891B2),
                ),
                SizedBox(width: d(8)),
                Text(
                  'Windows Defender: không cần tắt\n• Antivirus khác phải tắt',
                  style: TextStyle(
                    color: _isDark ? accentCyan : const Color(0xFF0891B2),
                    fontSize: d(10.5),
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: d(12)),
          // Scale DPI control
          Container(
            padding: EdgeInsets.symmetric(horizontal: d(8), vertical: d(4)),
            decoration: BoxDecoration(
              color: _surfaceBg,
              borderRadius: BorderRadius.circular(d(8)),
              border: Border.all(color: _border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Scale DPI:',
                  style: TextStyle(color: _textMuted, fontSize: d(11)),
                ),
                SizedBox(width: d(6)),
                _smallBtn('-', onPressed: _zoomOut, width: d(26)),
                SizedBox(width: d(4)),
                _scaleDropdown(),
                SizedBox(width: d(4)),
                _smallBtn('+', onPressed: _zoomIn, width: d(26)),
              ],
            ),
          ),
          SizedBox(width: d(10)),
          // Refresh Color button
          Container(
            height: d(34),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [accentPurple, Color(0xFF6366F1)],
              ),
              borderRadius: BorderRadius.circular(d(8)),
            ),
            child: ElevatedButton.icon(
              onPressed: () => setState(() {}),
              icon: Icon(Icons.palette_outlined, size: d(15)),
              label: Text(
                'Refresh Color',
                style: TextStyle(fontSize: d(11.5), fontWeight: FontWeight.w600),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                foregroundColor: Colors.white,
                shadowColor: Colors.transparent,
                elevation: 0,
                padding: EdgeInsets.symmetric(horizontal: d(12)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(d(8)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _scaleDropdown() {
    final nearest = _scalePercents.reduce(
      (a, b) => (_scalePercent - a).abs() <= (_scalePercent - b).abs() ? a : b,
    );
    return Container(
      height: d(26),
      padding: EdgeInsets.symmetric(horizontal: d(6)),
      decoration: BoxDecoration(
        color: const Color(0xFF2B2B2B),
        border: Border.all(color: borderGray),
        borderRadius: BorderRadius.circular(d(4)),
      ),
      child: DropdownButton<int>(
        value: nearest,
        isDense: true,
        underline: const SizedBox.shrink(),
        dropdownColor: panelDark,
        style: TextStyle(color: textLight, fontSize: d(11)),
        items: _scalePercents
            .map((p) => DropdownMenuItem(value: p, child: Text('$p%')))
            .toList(),
        onChanged: (v) {
          if (v != null) _setScale(v / 100);
        },
      ),
    );
  }

  Widget _smallBtn(
    String label, {
    required VoidCallback onPressed,
    Color bg = const Color(0xFF2B2B2B),
    double? width,
  }) {
    return SizedBox(
      width: width,
      height: d(26),
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: textLight,
          shadowColor: Colors.transparent,
          elevation: 0,
          minimumSize: const Size(0, 0),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: EdgeInsets.symmetric(horizontal: d(8)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(d(4)),
            side: const BorderSide(color: borderGray),
          ),
        ),
        child: Text(label, style: TextStyle(fontSize: d(11))),
      ),
    );
  }

  // ----- Lưới -----
  Widget _buildTabsPanel() {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: d(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(key: _tabsBlockKey, height: 0),
          Expanded(child: _buildGridFrame()),
        ],
      ),
    );
  }

  Widget _buildTabRow(
    List<String> tabs,
    int selected,
    ValueChanged<int> onTap, {
    Key? rowKey,
  }) {
    return SizedBox(
      height: d(30),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          key: rowKey,
          children: [
            for (var i = 0; i < tabs.length; i++) ...[
              if (i > 0) SizedBox(width: d(3)),
              _tabButton(tabs[i], i == selected, () => onTap(i)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _tabButton(String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: d(30),
        padding: EdgeInsets.symmetric(horizontal: d(10)),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: tabBg,
          border: Border.all(
            color: active ? tabActive : tabBorder,
            width: active ? d(1.4) : d(1),
          ),
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(d(5)),
            topRight: Radius.circular(d(5)),
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          style: TextStyle(
            color: active ? tabActive : tabInactive,
            fontSize: d(11),
            fontWeight: active ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }

  Widget _buildGridFrame() {
    return _isSysInfoTab ? _buildSysInfo() : _buildGrid();
  }

  Widget _buildSysInfo() {
    return Padding(
      padding: EdgeInsets.only(bottom: d(12)),
      child: Column(
        children: [
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: _sysInfoCard(
                    title: 'GPU',
                    content: _gpuInfo,
                    borderColor: const Color(0xFF0EA5E9),
                    bgTint: _isDark
                        ? const Color(0xFF0C2233)
                        : const Color(0xFFF0F9FF),
                  ),
                ),
                SizedBox(width: d(10)),
                Expanded(
                  child: _sysInfoCard(
                    title: 'CPU',
                    content: _cpuInfo,
                    borderColor: const Color(0xFF8B5CF6),
                    bgTint: _isDark
                        ? const Color(0xFF1A1633)
                        : const Color(0xFFF5F3FF),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: d(10)),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: _sysInfoCard(
                    title: 'RAM',
                    content: _ramInfo,
                    borderColor: const Color(0xFF10B981),
                    bgTint: _isDark
                        ? const Color(0xFF0D241C)
                        : const Color(0xFFECFDF5),
                  ),
                ),
                SizedBox(width: d(10)),
                Expanded(
                  child: _sysInfoCard(
                    title: 'Mainboard',
                    content: _mbInfo,
                    borderColor: const Color(0xFFF59E0B),
                    bgTint: _isDark
                        ? const Color(0xFF26190D)
                        : const Color(0xFFFFFBEB),
                    headerAction: SizedBox(
                      height: d(24),
                      child: ElevatedButton(
                        onPressed: _restartToBios,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFB91C1C),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: EdgeInsets.symmetric(horizontal: d(10)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(d(4)),
                          ),
                        ),
                        child: Text(
                          'Restart to BIOS',
                          style: TextStyle(fontSize: d(10.5)),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sysInfoCard({
    required String title,
    required String content,
    required Color borderColor,
    required Color bgTint,
    Widget? headerAction,
  }) {
    return Container(
      padding: EdgeInsets.all(d(10)),
      decoration: BoxDecoration(
        color: bgTint,
        borderRadius: BorderRadius.circular(d(8)),
        border: Border.all(color: borderColor.withAlpha(_isDark ? 160 : 180)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                title,
                style: TextStyle(
                  color: _textPrimary,
                  fontSize: d(12.5),
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (headerAction != null) ...[
                SizedBox(width: d(12)),
                headerAction,
              ],
            ],
          ),
          SizedBox(height: d(6)),
          Expanded(
            child: Container(
              padding: EdgeInsets.all(d(8)),
              decoration: BoxDecoration(
                color: _isDark
                    ? Colors.black.withAlpha(70)
                    : Colors.white.withAlpha(200),
                borderRadius: BorderRadius.circular(d(6)),
                border: Border.all(color: borderColor.withAlpha(90)),
              ),
              child: SingleChildScrollView(
                child: SelectableText(
                  content,
                  style: TextStyle(
                    color: _textPrimary,
                    fontFamily: 'Consolas',
                    fontSize: d(11.5),
                    height: 1.4,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGrid() {
    final items = _currentTabItems();
    if (items.isEmpty) {
      return const Center(
        child: Text('Chưa có nội dung', style: TextStyle(color: textLight)),
      );
    }
    // Card đầu tiên mỗi loại được gắn key để đo chiều cao thật khi auto-fit
    String? firstNormalId;
    String? firstSubId;
    for (final it in items) {
      if (it.subActions.isNotEmpty) {
        firstSubId ??= it.id;
      } else {
        firstNormalId ??= it.id;
      }
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final spacing = d(8);
        final cellW =
            (constraints.maxWidth - spacing * (_cols - 1) - d(16)) / _cols;
        return SingleChildScrollView(
          padding: EdgeInsets.all(d(8)),
          child: Wrap(
            spacing: spacing,
            runSpacing: spacing,
            children: [
              for (final item in items)
                SizedBox(
                  width: cellW,
                  child: _buildAppCard(
                    item,
                    cardKey: item.id == firstSubId
                        ? _subCardKey
                        : item.id == firstNormalId
                        ? _normalCardKey
                        : null,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAppCard(AppItem item, {Key? cardKey}) {
    final checked = _checked[item.id] ?? false;
    return Container(
      key: cardKey,
      decoration: BoxDecoration(
        gradient: checked
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [accentCyan, accentPurple],
              )
            : null,
        color: checked ? null : _border,
        borderRadius: BorderRadius.circular(d(12)),
        boxShadow: checked
            ? [
                BoxShadow(
                  color: accentCyan.withAlpha(45),
                  blurRadius: d(12),
                  offset: Offset(0, d(2)),
                ),
              ]
            : null,
      ),
      padding: EdgeInsets.all(checked ? d(1.5) : d(1)),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: d(12), vertical: d(10)),
        decoration: BoxDecoration(
          color: checked ? _cardSelectedBg : _cardBg,
          borderRadius: BorderRadius.circular(d(10.5)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              onTap: () => _toggle(item.id, !checked),
              borderRadius: BorderRadius.circular(d(6)),
              child: Row(
                children: [
                  _customCheckbox(checked),
                  SizedBox(width: d(10)),
                  Expanded(
                    child: Text(
                      item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: checked && _isDark ? Colors.white : _textPrimary,
                        fontSize: d(12.5),
                        fontWeight:
                            checked ? FontWeight.w600 : FontWeight.normal,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (item.subActions.isNotEmpty) ...[
              SizedBox(height: d(8)),
              Wrap(
                spacing: d(6),
                runSpacing: d(4),
                children: [
                  for (final sa in item.subActions) _subActionButton(item, sa),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _subActionButton(AppItem item, SubAction sa) {
    return OutlinedButton(
      onPressed: () => _runSubAction(item, sa),
      style: OutlinedButton.styleFrom(
        backgroundColor: _isDark
            ? const Color(0xFF2E2459)
            : const Color(0xFFEDE9FE),
        foregroundColor: _isDark
            ? const Color(0xFFE2E8F0)
            : const Color(0xFF4C1D95),
        side: BorderSide(
          color: _isDark ? const Color(0xFF6D54B5) : const Color(0xFFC4B5FD),
        ),
        minimumSize: const Size(0, 0),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: EdgeInsets.symmetric(horizontal: d(8), vertical: d(3)),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(d(6)),
        ),
      ),
      child: Text(
        sa.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: d(10.5)),
      ),
    );
  }

  Widget _customCheckbox(bool checked) {
    final size = d(18);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: checked
            ? (_isDark ? const Color(0xFF06B6D4) : const Color(0xFF2563EB))
            : (_isDark ? const Color(0xFF0F172A) : Colors.white),
        border: Border.all(
          color: checked
              ? (_isDark ? const Color(0xFF22D3EE) : const Color(0xFF2563EB))
              : (_isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8)),
          width: d(1.2),
        ),
        borderRadius: BorderRadius.circular(d(5)),
      ),
      child: checked
          ? Icon(Icons.check, size: d(13), color: Colors.white)
          : null,
    );
  }

  // ----- Command bar -----
  Widget _buildCommandBar() {
    return Container(
      key: _commandKey,
      margin: EdgeInsets.fromLTRB(d(16), d(6), d(16), d(6)),
      padding: EdgeInsets.symmetric(horizontal: d(16), vertical: d(10)),
      decoration: BoxDecoration(
        color: _cmdBarBg,
        borderRadius: BorderRadius.circular(d(14)),
        border: Border.all(color: _border),
        boxShadow: _isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withAlpha(12),
                  blurRadius: d(12),
                  offset: Offset(0, d(4)),
                ),
              ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: d(8),
            runSpacing: d(6),
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _cmdBtn('Select All', _selectAll, bg: _cmdBtnBg, fg: _cmdBtnFg),
              _cmdBtn('Select None', _selectNone, bg: _cmdBtnBg, fg: _cmdBtnFg),
              _cmdBtn(
                'Select none for all tabs',
                _selectNoneAllTabs,
                bg: _cmdBtnBg,
                fg: _cmdBtnFg,
              ),
              _cmdBtn(
                'Install',
                _isDownloading ? null : _installSelected,
                bg: const Color(0xFF0EA5E9),
                icon: Icons.download_rounded,
                enabled: _hasChecked && !_isDownloading,
              ),
              _cmdBtn(
                'Pause',
                _isDownloading && !_paused
                    ? () => setState(() => _paused = true)
                    : null,
                bg: const Color(0xFFD97706),
                icon: Icons.pause_rounded,
                enabled: _isDownloading && !_paused,
              ),
              _cmdBtn(
                'Stop',
                _isDownloading
                    ? () => setState(() {
                        _isDownloading = false;
                        _paused = false;
                      })
                    : null,
                bg: const Color(0xFFDC2626),
                icon: Icons.stop_rounded,
                enabled: _isDownloading,
              ),
            ],
          ),
          SizedBox(height: d(10)),
          Wrap(
            spacing: d(12),
            runSpacing: d(8),
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              _tempFolderBox(),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: d(380)),
                child: SizedBox(
                  height: d(42),
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF10B981), Color(0xFF059669)],
                      ),
                      borderRadius: BorderRadius.circular(d(8)),
                    ),
                    child: ElevatedButton.icon(
                      onPressed: _openSelectedPage,
                      icon: Icon(Icons.open_in_new_rounded, size: d(16)),
                      label: Text(
                        'Mạng chậm thì chọn nút rồi click\nvào đây để đến trang download gốc',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: d(11), height: 1.2),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        foregroundColor: Colors.white,
                        shadowColor: Colors.transparent,
                        elevation: 0,
                        minimumSize: const Size(0, 0),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: EdgeInsets.symmetric(horizontal: d(12)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(d(8)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _openSelectedPage() {
    AppItem? first;
    for (final a in AppCatalog.all) {
      if ((_checked[a.id] ?? false) && (a.downloadUrl ?? '').isNotEmpty) {
        first = a;
        break;
      }
    }
    final url = first?.downloadUrl;
    if (url == null) {
      _showMsg('Hãy tick chọn một ứng dụng trước.', 'Trang download gốc');
      return;
    }
    try {
      Process.start('rundll32', ['url.dll,FileProtocolHandler', url]);
    } catch (_) {}
  }

  Widget _tempFolderBox() {
    return Container(
      width: d(300),
      padding: EdgeInsets.all(d(6)),
      decoration: BoxDecoration(
        border: Border.all(color: borderGray),
        borderRadius: BorderRadius.circular(d(6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Temp folder',
            style: TextStyle(color: textLight, fontSize: d(10)),
          ),
          SizedBox(height: d(4)),
          Row(
            children: [
              Expanded(child: _driveDropdown()),
              SizedBox(width: d(6)),
              _cmdBtn('Open folder', _openFolder, bg: const Color(0xFF007A87)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _driveDropdown() {
    return Container(
      height: d(28),
      padding: EdgeInsets.symmetric(horizontal: d(6)),
      decoration: BoxDecoration(
        color: const Color(0xFF2B2B2B),
        border: Border.all(color: borderGray),
        borderRadius: BorderRadius.circular(d(4)),
      ),
      child: DropdownButton<String>(
        value: _selectedDrive,
        isDense: true,
        isExpanded: true,
        underline: const SizedBox.shrink(),
        dropdownColor: panelDark,
        style: TextStyle(color: textLight, fontSize: d(11)),
        items: _drives.map((root) {
          final free = getDiskFreeBytes(root);
          final label = free == null ? root : '$root (${formatGB(free)} free)';
          return DropdownMenuItem(
            value: root,
            child: Text(label, overflow: TextOverflow.ellipsis),
          );
        }).toList(),
        onChanged: (v) {
          if (v == null) return;
          setState(() => _applyDrive(v));
        },
      ),
    );
  }

  Widget _cmdBtn(
    String label,
    VoidCallback? onPressed, {
    Color? bg,
    Color fg = Colors.white,
    IconData? icon,
    double? height,
    bool twoLine = false,
    bool enabled = true,
  }) {
    final btnBg = bg ?? _cmdBtnBg;
    return SizedBox(
      height: height ?? d(32),
      child: ElevatedButton(
        onPressed: (enabled && onPressed != null) ? onPressed : null,
        style: ElevatedButton.styleFrom(
          backgroundColor: btnBg,
          foregroundColor: fg,
          shadowColor: Colors.transparent,
          elevation: 0,
          minimumSize: const Size(0, 0),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: EdgeInsets.symmetric(horizontal: d(12)),
          disabledBackgroundColor: btnBg.withValues(alpha: 0.45),
          disabledForegroundColor: fg.withValues(alpha: 0.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(d(8)),
            side: BorderSide(color: _border.withAlpha(140)),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: d(14)),
              SizedBox(width: d(5)),
            ],
            twoLine
                ? Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: d(10.5), height: 1.15),
                  )
                : Text(
                    label,
                    style: TextStyle(
                      fontSize: d(11.5),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
          ],
        ),
      ),
    );
  }

  // ----- Footer -----
  Widget _buildFooter() {
    final guidance = 'Tự giảm DPI để hiển thị toàn bộ: $_scalePercent%';
    final line1 = _isDownloading || _statusText.isNotEmpty
        ? (_statusText.isEmpty ? guidance : _statusText)
        : guidance;
    final line2 = _isDownloading
        ? [
            if (_speedText.isNotEmpty) _speedText,
            if (_progressText.isNotEmpty) _progressText,
          ].join('  •  ')
        : '';

    return Container(
      key: _footerKey,
      padding: EdgeInsets.fromLTRB(d(16), d(4), d(16), d(10)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(d(4)),
            child: LinearProgressIndicator(
              value: _progress <= 0 ? 0 : _progress,
              minHeight: d(6),
              backgroundColor:
                  _isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
              valueColor: const AlwaysStoppedAnimation<Color>(accentCyan),
            ),
          ),
          SizedBox(height: d(8)),
          Text(
            line1,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _isDark
                  ? const Color(0xFF34D399)
                  : const Color(0xFF059669),
              fontWeight: FontWeight.w600,
              fontSize: d(12),
            ),
          ),
          if (line2.isNotEmpty) ...[
            SizedBox(height: d(2)),
            Text(
              line2,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _isDark ? accentCyan : const Color(0xFF0891B2),
                fontStyle: FontStyle.italic,
                fontSize: d(11),
              ),
            ),
          ],
          SizedBox(height: d(6)),
          Wrap(
            spacing: d(10),
            runSpacing: d(4),
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Build: $_buildText',
                style: TextStyle(color: _textMuted, fontSize: d(11.5)),
              ),
              Text(
                '|',
                style: TextStyle(color: _border, fontSize: d(11.5)),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Segments:',
                    style: TextStyle(color: _textMuted, fontSize: d(11.5)),
                  ),
                  SizedBox(width: d(6)),
                  _segmentsDropdown(),
                ],
              ),
            ],
          ),
          if (_isDownloading) ...[
            SizedBox(height: d(6)),
            _segmentBar(),
          ],
        ],
      ),
    );
  }

  Widget _segmentsDropdown() {
    return Container(
      height: d(26),
      padding: EdgeInsets.symmetric(horizontal: d(6)),
      decoration: BoxDecoration(
        color: const Color(0xFF2B2B2B),
        border: Border.all(color: borderGray),
        borderRadius: BorderRadius.circular(d(4)),
      ),
      child: DropdownButton<int>(
        value: _segmentCount,
        isDense: true,
        underline: const SizedBox.shrink(),
        dropdownColor: panelDark,
        style: TextStyle(color: textLight, fontSize: d(11.5)),
        items: [
          1,
          2,
          4,
          8,
          16,
        ].map((s) => DropdownMenuItem(value: s, child: Text('$s'))).toList(),
        onChanged: (v) => setState(() => _segmentCount = v ?? 16),
      ),
    );
  }

  Widget _segmentBar() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(d(3)),
      child: Container(
        height: d(12),
        color: const Color(0xFF2B2B2B),
        child: Row(
          children: List.generate(16, (i) {
            return Expanded(
              child: Container(
                color: i < _activeSegments
                    ? accentBlue
                    : const Color(0xFF3E3E3E),
              ),
            );
          }),
        ),
      ),
    );
  }
}
