import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import '../constants/app_catalog.dart';
import '../models/app_item.dart';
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
  // ===================== Màu sắc (theo WPF) =====================
  static const Color bgDark = Color(0xFF0F0F0F);
  static const Color panelDark = Color(0xFF1F1F1F);
  static const Color tabBg = Color(0xFF262626);
  static const Color tabBorder = Color(0xFF4A4A4A);
  static const Color tabActive = Color(0xFFFFD60A);
  static const Color tabInactive = Color(0xFFD8A860);
  static const Color yellowFrame = Color(0xFFFFE600);
  static const Color accentBlue = Color(0xFF005FB8);
  static const Color textLight = Color(0xFFE6E6E6);
  static const Color borderGray = Color(0xFF7A7A7A);
  static const Color cyanInfo = Color(0xFF00C8C8);

  // ===================== Kích thước thiết kế (scale = 1.0) =====================
  static const double _designWidth = 990;
  static const double _headerH = 90;
  static const double _tabH = 38;
  static const double _subTabH = 30;
  static const double _commandH = 110;
  static const double _footerH = 138;
  static const double _chromeH = 40; // title bar + viền cửa sổ
  static const double _rowH = 30;
  static const double _subRowH = 32; // hàng có nút phụ trong card
  static const int _cols = 4;

  static const List<String> _mainTabs = [
    'System Information',
    'Popular',
    'Office',
    'Subtitle',
    'Multimedia',
    'System',
    'Partition',
    'Gaming',
    'Driver',
    'Browser',
    'Remote Desktop',
    'Windows',
  ];

  static const List<String> _windowsSubTabs = [
    'Windows Setup',
    'Windows - Microsoft',
    'Windows Mod MMT',
  ];

  static const List<int> _scalePercents = [
    70, 80, 90, 100, 110, 120, 130, 150, 175, 200,
  ];

  // ===================== Trạng thái =====================
  int _selectedTab = 5; // mở mặc định tab System (giống ảnh mẫu)
  int _selectedWindowsSubTab = 0;
  final Map<String, bool> _checked = {};

  double _scaleFactor = 1.0; // mặc định 100% để hiển thị toàn bộ checkbox
  bool _darkThemeWindows = false;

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

  final ProcessBridge _bridge = ProcessBridge();
  bool _rustLoaded = false;

  String _selectedDrive = 'C:\\';
  List<String> _drives = ['C:\\'];
  String _tempFolder = '';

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
    WidgetsBinding.instance.addPostFrameCallback((_) => _autoFitWindow());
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
    final temp = Platform.environment['TEMP'] ?? 'C:\\Temp';
    final letter = temp.length >= 2 ? temp[0] : 'C';
    _selectedDrive = found.contains('$letter:\\') ? '$letter:\\' : found.first;
    _applyDrive(_selectedDrive);
  }

  void _applyDrive(String root) {
    _selectedDrive = root;
    _tempFolder = '${root}GMTPC';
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
    if (_isWindowsTab) {
      return AppCatalog.byCategory(_windowsSubTabs[_selectedWindowsSubTab]);
    }
    return AppCatalog.byCategory(_mainTabs[_selectedTab]);
  }

  double? _heightOf(GlobalKey key) => key.currentContext?.size?.height;
  double? _widthOf(GlobalKey key) => key.currentContext?.size?.width;

  /// Chiều cao lưới theo số đo thật của card (fallback theo hằng số thiết kế).
  double _measuredGridHeight(List<AppItem> items) {
    if (items.isEmpty) return d(56);
    final normalH = _heightOf(_normalCardKey) ?? d(_rowH);
    final subH = _heightOf(_subCardKey) ?? d(_rowH + _subRowH);
    var total = 0.0;
    var rows = 0;
    for (var i = 0; i < items.length; i += _cols) {
      rows++;
      final rowItems = items.skip(i).take(_cols);
      total += rowItems.any((e) => e.subActionLabel != null) ? subH : normalH;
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
      final tabsBlockH = _heightOf(_tabsBlockKey) ??
          d(_tabH + (_isWindowsTab ? _subTabH + 4 : 0));
      final commandH = _isSysInfoTab ? 0.0 : (_heightOf(_commandKey) ?? d(_commandH));
      final footerH = _isSysInfoTab ? 0.0 : (_heightOf(_footerKey) ?? d(_footerH));
      final gridH = _measuredGridHeight(items);

      // header + khoảng cách d(8) + padding panel d(8)*2 + tabs + gap d(6)
      // + lưới + command + footer
      final neededContentH = headerH +
          d(8) +
          d(16) +
          tabsBlockH +
          d(6) +
          gridH +
          commandH +
          footerH;

      // Phần khung cửa sổ (title bar + viền): đo từ kích thước cửa sổ thật
      var chromeH = _chromeH;
      var chromeW = 16.0;
      try {
        final winSize = await windowManager.getSize();
        final body = MediaQuery.of(context).size;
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

      final targetW =
          (neededContentW + chromeW).clamp(560.0, visible.width);
      final targetH =
          (neededContentH + chromeH).clamp(420.0, visible.height);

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

  void _selectTab(int index) {
    setState(() {
      _selectedTab = index;
      _selectedWindowsSubTab = 0;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _autoFitWindow());
  }

  void _selectWindowsSubTab(int index) {
    setState(() => _selectedWindowsSubTab = index);
    WidgetsBinding.instance.addPostFrameCallback((_) => _autoFitWindow());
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
      _showMsg('Rust download engine chưa sẵn sàng (thiếu gmtp_downloader.exe).', 'Lỗi');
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
      setState(() => _statusText = '${item.label}: không có link trực tiếp.');
      await Future.delayed(const Duration(seconds: 1));
      return;
    }

    final dest = '$_tempFolder${_safeFileName(item.label)}';
    final segments = _segmentCount.clamp(1, 16);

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
    await Process.start(path, args.isEmpty ? const <String>[] : [args], runInShell: true);
    await Future.delayed(const Duration(seconds: 2));
  }

  String _safeFileName(String name) {
    return name.replaceAll(RegExp(r'[^\w\s-]'), '_') + '.exe';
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

  void _onSubAction(AppItem item) {
    _showMsg(
      'Nút phụ "${item.subActionLabel}" của ${item.label}:\n'
      'chức năng này sẽ được nối với logic gốc khi port tiếp.',
      item.subActionLabel ?? 'Hành động phụ',
    );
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
          backgroundColor: bgDark,
          body: Column(
            children: [
              _buildHeader(),
              SizedBox(height: d(8)),
              Expanded(child: _buildTabsPanel()),
              if (!_isSysInfoTab) ...[
                _buildCommandBar(),
                _buildFooter(),
              ],
            ],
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
        color: panelDark,
        borderRadius: BorderRadius.circular(d(8)),
      ),
      child: child,
    );
  }

  // ----- Header -----
  Widget _buildHeader() {
    return _panel(
      key: _headerKey,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: d(12), vertical: d(10)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'GMTPC Tools',
                  style: TextStyle(
                    color: Colors.yellow,
                    fontSize: d(20),
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(width: d(18)),
                Padding(
                  padding: EdgeInsets.only(top: d(6)),
                  child: Text(
                    'Tác giả: Ma Minh Toàn 1993',
                    style: TextStyle(color: const Color(0xFF7BC47F), fontSize: d(12)),
                  ),
                ),
                SizedBox(width: d(14)),
                Padding(
                  padding: EdgeInsets.only(top: d(3)),
                  child: _smallBtn(
                    'Ủng hộ tác giả',
                    bg: const Color(0xFF14632B),
                    onPressed: () => _showMsg('Cảm ơn đã ủng hộ tác giả!', 'Ủng hộ'),
                  ),
                ),
                const Spacer(),
                SizedBox(
                  width: d(250),
                  child: Text(
                    'Windows Defender: không cần tắt\nAntivirus khác phải tắt',
                    style: TextStyle(
                      color: cyanInfo,
                      fontSize: d(13),
                      height: 1.25,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: d(6)),
            Row(
              children: [
                SizedBox(width: d(190)),
                Text('Scale DPI:', style: TextStyle(color: textLight, fontSize: d(11))),
                SizedBox(width: d(6)),
                _smallBtn('-', onPressed: _zoomOut, width: d(26)),
                SizedBox(width: d(4)),
                _scaleDropdown(),
                SizedBox(width: d(4)),
                _smallBtn('+', onPressed: _zoomIn, width: d(26)),
                SizedBox(width: d(22)),
                // Toggle tự vẽ (kích thước scale tuyến tính, không bị chiều cao
                // tối thiểu mặc định của Switch phá vỡ phép đo auto-fit)
                GestureDetector(
                  onTap: () =>
                      setState(() => _darkThemeWindows = !_darkThemeWindows),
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
                          : const Color(0xFF3A3A3A),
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
               Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Dark Theme Windows',
                        style: TextStyle(color: textLight, fontSize: d(11))),
                    Text('Build: $_buildText',
                        style: TextStyle(color: textLight, fontSize: d(11))),
                  ],
                ),
              ],
            ),
          ],
        ),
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

  // ----- Tabs + lưới -----
  Widget _buildTabsPanel() {
    return _panel(
      child: Padding(
        padding: EdgeInsets.all(d(8)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              key: _tabsBlockKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildTabRow(_mainTabs, _selectedTab, _selectTab,
                      rowKey: _tabsRowKey),
                  if (_isWindowsTab) ...[
                    SizedBox(height: d(4)),
                    _buildTabRow(_windowsSubTabs, _selectedWindowsSubTab,
                        _selectWindowsSubTab),
                  ],
                ],
              ),
            ),
            SizedBox(height: d(6)),
            Expanded(child: _buildGridFrame()),
          ],
        ),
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
          border: Border.all(color: active ? tabActive : tabBorder, width: active ? d(1.4) : d(1)),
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
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: yellowFrame, width: d(1.5)),
        borderRadius: BorderRadius.circular(d(6)),
      ),
      child: _isSysInfoTab ? _buildSysInfo() : _buildGrid(),
    );
  }

  Widget _buildSysInfo() {
    final user = Platform.environment['USERNAME'] ?? '';
    final computer = Platform.environment['COMPUTERNAME'] ?? '';
    return SingleChildScrollView(
      padding: EdgeInsets.all(d(10)),
      child: Text(
        'GMTPC Tools\n'
        'Máy tính: $computer\n'
        'Người dùng: $user\n'
        'Hệ điều hành: ${Platform.operatingSystem} ${Platform.operatingSystemVersion}\n'
        'Thư mục tạm: $_tempFolder',
        style: TextStyle(color: textLight, fontSize: d(12), height: 1.5),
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
      if (it.subActionLabel != null) {
        firstSubId ??= it.id;
      } else {
        firstNormalId ??= it.id;
      }
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final spacing = d(8);
        final cellW = (constraints.maxWidth - spacing * (_cols - 1) - d(16)) / _cols;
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
      padding: EdgeInsets.symmetric(horizontal: d(6), vertical: d(5)),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        border: Border.all(color: borderGray),
        borderRadius: BorderRadius.circular(d(5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: () => _toggle(item.id, !checked),
            child: Row(
              children: [
                _customCheckbox(checked),
                SizedBox(width: d(6)),
                Expanded(
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: textLight, fontSize: d(11)),
                  ),
                ),
              ],
            ),
          ),
          if (item.subActionLabel != null) ...[
            SizedBox(height: d(6)),
            SizedBox(
              height: d(24),
              child: OutlinedButton(
                onPressed: () => _onSubAction(item),
                style: OutlinedButton.styleFrom(
                  foregroundColor: textLight,
                  side: const BorderSide(color: borderGray),
                  minimumSize: const Size(0, 0),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(d(4)),
                  ),
                ),
                child: Text(
                  item.subActionLabel!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: d(10.5)),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _customCheckbox(bool checked) {
    final size = d(17);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: checked ? accentBlue : const Color(0xFF141414),
        border: Border.all(color: checked ? accentBlue : textLight),
        borderRadius: BorderRadius.circular(d(3)),
      ),
      child: checked
          ? Icon(Icons.check, size: d(13), color: Colors.white)
          : null,
    );
  }

  // ----- Command bar -----
  Widget _buildCommandBar() {
    return Padding(
      key: _commandKey,
      padding: EdgeInsets.only(top: d(8), bottom: d(2)),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _cmdBtn('Select All', _selectAll, bg: const Color(0xFF2B2B2B)),
              SizedBox(width: d(6)),
              _cmdBtn('Select None', _selectNone, bg: const Color(0xFF2B2B2B)),
              SizedBox(width: d(6)),
              _cmdBtn(
                'Select none\nfor all tabs',
                _selectNoneAllTabs,
                bg: const Color(0xFF007A87),
                height: d(38),
                twoLine: true,
              ),
              SizedBox(width: d(6)),
              _cmdBtn(
                'Install',
                _isDownloading ? null : _installSelected,
                bg: const Color(0xFF0000B4),
                enabled: _hasChecked && !_isDownloading,
              ),
              SizedBox(width: d(6)),
              _cmdBtn(
                'Pause',
                _isDownloading && !_paused
                    ? () => setState(() => _paused = true)
                    : null,
                bg: const Color(0xFFD97700),
                enabled: _isDownloading && !_paused,
              ),
              SizedBox(width: d(6)),
              _cmdBtn(
                'Stop',
                _isDownloading
                    ? () => setState(() {
                          _isDownloading = false;
                          _paused = false;
                        })
                    : null,
                bg: const Color(0xFFB40000),
                enabled: _isDownloading,
              ),
            ],
          ),
          SizedBox(height: d(8)),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _tempFolderBox(),
              SizedBox(width: d(8)),
              Padding(
                padding: EdgeInsets.only(top: d(14)),
                child: _cmdBtn(
                  'Refresh Color',
                  () => setState(() {}),
                  bg: const Color(0xFF7B1FA2),
                ),
              ),
              SizedBox(width: d(8)),
              SizedBox(
                width: d(360),
                height: d(54),
                child: ElevatedButton(
                  onPressed: _openSelectedPage,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF007A1F),
                    foregroundColor: Colors.white,
                    shadowColor: Colors.transparent,
                    elevation: 0,
                    minimumSize: const Size(0, 0),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(d(5)),
                    ),
                  ),
                  child: Text(
                    'Mạng chậm thì chọn nút rồi click\nvào đây để đến trang download gốc',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: d(11.5)),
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
          Text('Temp folder', style: TextStyle(color: textLight, fontSize: d(10))),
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
    Color bg = const Color(0xFF2B2B2B),
    double? height,
    bool twoLine = false,
    bool enabled = true,
  }) {
    return SizedBox(
      height: height ?? d(28),
      child: ElevatedButton(
        onPressed: (enabled && onPressed != null) ? onPressed : null,
        style: ElevatedButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: textLight,
          shadowColor: Colors.transparent,
          elevation: 0,
          minimumSize: const Size(0, 0),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: EdgeInsets.symmetric(horizontal: d(12)),
          disabledBackgroundColor: bg.withOpacity(0.45),
          disabledForegroundColor: textLight.withOpacity(0.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(d(5)),
          ),
        ),
        child: twoLine
            ? Text(label,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: d(10.5), height: 1.15))
            : Text(label, style: TextStyle(fontSize: d(11.5))),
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
        : guidance;

    return _panel(
      key: _footerKey,
      child: Padding(
        padding: EdgeInsets.all(d(10)),
        child: Column(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(d(4)),
              child: LinearProgressIndicator(
                value: _progress <= 0 ? 0 : _progress,
                minHeight: d(16),
                backgroundColor: const Color(0xFF3E3E3E),
                valueColor: const AlwaysStoppedAnimation<Color>(accentBlue),
              ),
            ),
            SizedBox(height: d(10)),
            Text(
              line1,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: cyanInfo,
                fontWeight: FontWeight.bold,
                fontSize: d(13),
              ),
            ),
            SizedBox(height: d(2)),
            Text(
              line2,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: cyanInfo,
                fontStyle: FontStyle.italic,
                fontSize: d(11.5),
              ),
            ),
            SizedBox(height: d(8)),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('Build: $_buildText',
                    style: TextStyle(color: textLight, fontSize: d(12))),
                SizedBox(width: d(10)),
                Text('|', style: TextStyle(color: borderGray, fontSize: d(12))),
                SizedBox(width: d(10)),
                Text('Segments:',
                    style: TextStyle(color: textLight, fontSize: d(11.5))),
                SizedBox(width: d(6)),
                _segmentsDropdown(),
              ],
            ),
            SizedBox(height: d(6)),
            _segmentBar(),
          ],
        ),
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
        items: [1, 2, 4, 8, 16]
            .map((s) => DropdownMenuItem(value: s, child: Text('$s')))
            .toList(),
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
