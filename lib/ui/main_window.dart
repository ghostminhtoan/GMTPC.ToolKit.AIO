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

  double _scaleFactor = 1.2;
  bool _darkThemeWindows = false;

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
    WidgetsBinding.instance.addPostFrameCallback((_) => _autoFitWindow());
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

  double _cellHeight(AppItem item) =>
      item.subActionLabel != null ? _rowH + _subRowH : _rowH;

  /// Chiều cao lưới (chưa nhân scale), gồm padding + khoảng cách hàng.
  double _gridHeight(List<AppItem> items) {
    if (items.isEmpty) return 56;
    var total = 0.0;
    for (var i = 0; i < items.length; i += _cols) {
      final rowItems = items.skip(i).take(_cols);
      total += rowItems.map(_cellHeight).reduce(math.max);
      if (i + _cols < items.length) total += 8;
    }
    return total + 16; // padding trên/dưới
  }

  Future<void> _autoFitWindow() async {
    if (!mounted) return;
    try {
      final work = getWorkAreaSize();
      final items = _currentTabItems();
      final contentH = _headerH +
          _tabH +
          (_isWindowsTab ? _subTabH : 0) +
          _gridHeight(items) +
          (_isSysInfoTab ? 0 : _commandH + _footerH) +
          24; // khoảng cách giữa các panel
      final targetW = (_designWidth * _scaleFactor).clamp(560.0, work.width);
      final targetH = (contentH * _scaleFactor + _chromeH)
          .clamp(420.0, work.height);
      await windowManager.setSize(Size(targetW, targetH));
    } catch (_) {
      // Bỏ qua lỗi resize (không chặn UI)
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

  Widget _panel({required Widget child}) {
    return Container(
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
                Transform.scale(
                  scale: _scaleFactor.clamp(0.8, 1.3),
                  child: Switch(
                    value: _darkThemeWindows,
                    onChanged: (v) => setState(() => _darkThemeWindows = v),
                    activeColor: accentBlue,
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
            _buildTabRow(_mainTabs, _selectedTab, _selectTab),
            if (_isWindowsTab) ...[
              SizedBox(height: d(4)),
              _buildTabRow(_windowsSubTabs, _selectedWindowsSubTab, _selectWindowsSubTab),
            ],
            SizedBox(height: d(6)),
            Expanded(child: _buildGridFrame()),
          ],
        ),
      ),
    );
  }

  Widget _buildTabRow(List<String> tabs, int selected, ValueChanged<int> onTap) {
    return SizedBox(
      height: d(30),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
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
                SizedBox(width: cellW, child: _buildAppCard(item)),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAppCard(AppItem item) {
    final checked = _checked[item.id] ?? false;
    return Container(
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
