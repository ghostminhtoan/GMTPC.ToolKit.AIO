import 'dart:io';
import 'package:flutter/material.dart';
import '../constants/app_catalog.dart';
import '../models/app_item.dart';
import '../rust_bridge.dart';

/// Cửa sổ chính — port giao diện WPF GMTPC Tool sang Flutter + Rust FFI.
/// Dark theme, 12 tab, tab lồng Windows, download engine Rust qua FFI.
class MainWindow extends StatefulWidget {
  const MainWindow({super.key});

  @override
  State<MainWindow> createState() => _MainWindowState();
}

class _MainWindowState extends State<MainWindow>
    with SingleTickerProviderStateMixin {
  // ===================== Màu sắc / theme (giữ WPF) =====================
  static const Color bgDark = Color(0xFF0F0F0F);
  static const Color panelDark = Color(0xFF1F1F1F);
  static const Color accentBlue = Color(0xFF005FB8);
  static const Color textLight = Color(0xFFE6E6E6);
  static const Color borderGray = Color(0xFF7A7A7A);

  // ===================== Trạng thái =====================
  late TabController _tabController;
  late TabController _windowsSubController;

  int _selectedTab = 0; // chỉ mục tab chính
  int _selectedWindowsSubTab = 0; // chỉ mục tab con Windows
  final Map<String, bool> _checked = {}; // id checkbox -> checked

  // Download state
  bool _isDownloading = false;
  bool _paused = false;
  double _progress = 0;
  String _partInfo = '';
  String _speedText = '';
  String _progressText = '';
  String _secondaryProgress = '';
  int _segmentCount = 16;
  int _activeSegments = 0;

  final ProcessBridge _bridge = ProcessBridge();
  bool _rustLoaded = false;

  // Temp folder cho tải
  String _tempFolder = '';

  // Danh sách tab chính (header)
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

  // Tab con của Windows
  static const List<String> _windowsSubTabs = [
    'Windows Setup',
    'Windows - Microsoft',
    'Windows Mod MMT',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: _mainTabs.length,
      vsync: this,
      initialIndex: 0,
    );
    _windowsSubController = TabController(
      length: _windowsSubTabs.length,
      vsync: this,
      initialIndex: 0,
    );
    _tempFolder = _getGMTPCFolder();
    _initRust();
    _setBuildNumber();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _windowsSubController.dispose();
    super.dispose();
  }

  Future<void> _initRust() async {
    _rustLoaded = await _bridge.exists();
    setState(() {});
  }

  void _setBuildNumber() {
    final now = DateTime.now();
    _partInfo = 'Build: ${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} / ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
  }

  /// Thư mục GMTPC (tạm) — lấy từ %TEMP%\GMTPC
  String _getGMTPCFolder() {
    final temp = Platform.environment['TEMP'] ?? 'C:\\Temp';
    final dir = '$temp\\GMTPC';
    try {
      Directory(dir).createSync(recursive: true);
    } catch (_) {}
    return dir;
  }

  /// Kiểm tra có ít nhất 1 checkbox đang chọn (enable nút Install)
  bool get _hasChecked => _checked.values.any((v) => v == true);

  /// Toggle checkbox
  void _toggle(String id, bool? val) {
    setState(() {
      _checked[id] = val == true;
    });
  }

  /// Select all trong tab hiện tại
  void _selectAll() {
    final items = _currentTabItems();
    for (final a in items) {
      _checked[a.id] = true;
    }
    setState(() {});
  }

  /// Select none trong tab hiện tại
  void _selectNone() {
    final items = _currentTabItems();
    for (final a in items) {
      _checked[a.id] = false;
    }
    setState(() {});
  }

  /// Select none tất cả tab
  void _selectNoneAllTabs() {
    setState(() {
      _checked.clear();
      for (final a in AppCatalog.all) {
        _checked[a.id] = false;
      }
    });
  }

  /// Lấy danh sách item của tab đang chọn
  List<AppItem> _currentTabItems() {
    final header = _mainTabs[_selectedTab];
    if (header == 'Windows') {
      final sub = _windowsSubTabs[_selectedWindowsSubTab];
      return AppCatalog.byCategory(sub);
    }
    return AppCatalog.byCategory(header);
  }

  /// Cài đặt tất cả item đang chọn (theo thứ tự)
  Future<void> _installSelected() async {
    if (!_rustLoaded) {
      _showMsg('Rust download engine chưa sẵn sàng (DLL thiếu).', 'Lỗi');
      return;
    }
    if (!_hasChecked) return;

    setState(() {
      _isDownloading = true;
      _paused = false;
      _progress = 0;
      _activeSegments = 0;
      _partInfo = 'Bắt đầu cài đặt...';
      _speedText = '';
      _progressText = '';
    });

    final items = <AppItem>[];
    for (final a in AppCatalog.all) {
      if ((_checked[a.id] ?? false) == true) items.add(a);
    }

    for (final item in items) {
      if (!_isDownloading) break;
      await _installItem(item);
    }

    setState(() {
      _isDownloading = false;
      _progress = 1;
      _partInfo = 'Hoàn tất tất cả!';
    });
  }

  /// Cài đặt 1 item
  Future<void> _installItem(AppItem item) async {
    setState(() {
      _partInfo = 'Đang tải ${item.label}...';
      _speedText = '';
      _progressText = '';
    });

    // Nếu không có URL trực tiếp, mở trang download gốc (fallback)
    if (item.downloadUrl == null || item.downloadUrl!.isEmpty) {
      setState(() {
        _partInfo = '${item.label}: không có link trực tiếp.';
        _progressText = '';
      });
      await Future.delayed(const Duration(seconds: 1));
      return;
    }

    final dest = '$_tempFolder\\${_safeFileName(item.label)}';
    final segments = _segmentCount.clamp(1, 16);

    try {
      // Bắt đầu tải qua Rust CLI (stream JSON progress)
      await for (final p in _bridge.downloadStart(
        url: item.downloadUrl!,
        dest: dest,
        segments: segments,
      )) {
        if (!mounted || !_isDownloading) break;
        setState(() {
          _progress = p.totalBytes > 0 ? p.bytesDone / p.totalBytes : 0;
          _speedText = _formatBytes(p.speedBps) + '/s';
          _progressText = '${p.overallPercent.toStringAsFixed(0)}%';
          _activeSegments = p.activeSegments;
        });
        if (p.overallPercent >= 100 || _paused) break;
      }

      if (_paused) {
        await _bridge.cancel();
        setState(() {
          _partInfo = 'Đã tạm dừng.';
        });
        return;
      }

      // Chạy installer silent
      setState(() {
        _partInfo = 'Đang cài đặt ${item.label}...';
        _speedText = '';
      });

      final args = item.installArgs ?? '';
      await _runInstaller(dest, args);

      setState(() {
        _partInfo = '${item.label} hoàn tất!';
        _progressText = '';
      });

      // Xóa installer sau khi cài
      try {
        File(dest).delete();
      } catch (_) {}
    } catch (e) {
      setState(() {
        _partInfo = 'Lỗi ${item.label}: $e';
      });
    }
  }

  /// Chạy installer (silent) bằng Process
  Future<void> _runInstaller(String path, String args) async {
    if (!File(path).existsSync()) return;
    await Process.start(path, [args], runInShell: true);
    await Future.delayed(const Duration(seconds: 2));
  }

  String _safeFileName(String name) {
    return name.replaceAll(RegExp(r'[^\w\s-]'), '_') + '.exe';
  }

  String _formatBytes(double bps) {
    if (bps < 1024) return bps.toStringAsFixed(0);
    if (bps < 1024 * 1024) return (bps / 1024).toStringAsFixed(1) + ' KB';
    return (bps / 1024 / 1024).toStringAsFixed(1) + ' MB';
  }

  void _showMsg(String msg, String title) {
    showDialog(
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

  // ===================== Build UI =====================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgDark,
      body: Column(
        children: [
          _buildHeader(),
          Expanded(
            child: _buildTabs(),
          ),
          _buildCommandBar(),
          _buildProgressBar(),
        ],
      ),
    );
  }

  // ----- Header -----
  Widget _buildHeader() {
    return Container(
      color: panelDark,
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'GMTPC ToolKit',
                style: TextStyle(
                  color: Colors.yellow,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(width: 12),
              const Text(
                'Tác giả: Ma Minh Toàn 1993',
                style: TextStyle(color: Color(0xFF90EE90), fontSize: 13),
              ),
              const Spacer(),
              ElevatedButton(
                onPressed: () => _showMsg('Cảm ơn đã ủng hộ!', 'Ủng hộ'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green.shade800,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  textStyle: const TextStyle(fontSize: 9),
                ),
                child: const Text('Ủng hộ tác giả'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ----- Tabs -----
  Widget _buildTabs() {
    return Container(
      color: panelDark,
      child: Column(
        children: [
          // Tab bar chính
          Container(
            height: 24,
            color: Colors.yellow,
            child: TabBar(
              controller: _tabController,
              isScrollable: true,
              tabs: _mainTabs
                  .map((t) => Tab(text: t))
                  .toList(),
              onTap: (i) {
                setState(() {
                  _selectedTab = i;
                  _selectedWindowsSubTab = 0;
                });
              },
              labelColor: Colors.white,
              unselectedLabelColor: const Color(0xFFFFDEAD),
              indicatorColor: accentBlue,
              labelStyle: const TextStyle(fontSize: 10.5),
            ),
          ),
          // Tab con Windows (nếu chọn tab Windows)
          if (_selectedTab == _mainTabs.indexOf('Windows'))
            Container(
              height: 24,
              color: panelDark,
              child: TabBar(
                controller: _windowsSubController,
                isScrollable: true,
                tabs: _windowsSubTabs.map((t) => Tab(text: t)).toList(),
                onTap: (i) => setState(() => _selectedWindowsSubTab = i),
                labelColor: Colors.white,
                unselectedLabelColor: const Color(0xFFFFDEAD),
                indicatorColor: accentBlue,
                labelStyle: const TextStyle(fontSize: 10.5),
              ),
            ),
          // Nội dung tab
          Expanded(
            child: _buildTabContent(),
          ),
        ],
      ),
    );
  }

  Widget _buildTabContent() {
    final items = _currentTabItems();
    if (items.isEmpty) {
      return const Center(child: Text('Chưa có nội dung', style: TextStyle(color: textLight)));
    }

    return Scrollbar(
      child: ListView.builder(
        itemCount: items.length,
        itemBuilder: (_, i) {
          final item = items[i];
          final isChecked = _checked[item.id] ?? false;
          return Container(
            margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
            decoration: BoxDecoration(
              border: Border.all(color: borderGray),
              borderRadius: BorderRadius.circular(5),
              color: const Color(0xFF2B2B2B),
            ),
            child: CheckboxListTile(
              title: Text(
                item.label,
                style: const TextStyle(color: textLight, fontSize: 9.5),
              ),
              value: isChecked,
              onChanged: (v) => _toggle(item.id, v),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              dense: true,
              activeColor: accentBlue,
              checkColor: Colors.white,
              secondary: item.downloadUrl != null
                  ? Tooltip(
                      message: item.downloadUrl!,
                      child: const Icon(Icons.link, size: 16, color: borderGray),
                    )
                  : null,
            ),
          );
        },
      ),
    );
  }

  // ----- Command bar -----
  Widget _buildCommandBar() {
    final isSysInfo = _mainTabs[_selectedTab] == 'System Information';
    if (isSysInfo) return const SizedBox.shrink();

    return Container(
      color: Colors.transparent,
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _cmdBtn('Select All', _selectAll, 67),
              const SizedBox(width: 6),
              _cmdBtn('Select None', _selectNone, 77),
              const SizedBox(width: 6),
              _cmdBtn(
                'Select none\nfor all tabs',
                _selectNoneAllTabs,
                102,
                bg: Colors.teal.shade800,
                twoLine: true,
              ),
              const SizedBox(width: 6),
              _cmdBtn(
                'Install',
                _isDownloading ? null : _installSelected,
                50,
                bg: Colors.blue.shade900,
                enabled: _hasChecked && !_isDownloading,
              ),
              const SizedBox(width: 6),
              _cmdBtn(
                'Pause',
                _paused ? null : () => setState(() => _paused = true),
                47,
                bg: Colors.orange.shade800,
                enabled: _isDownloading,
              ),
              const SizedBox(width: 6),
              _cmdBtn(
                'Stop',
                () => setState(() {
                  _isDownloading = false;
                  _paused = false;
                }),
                45,
                bg: Colors.red.shade900,
                enabled: _isDownloading,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 210,
                decoration: BoxDecoration(
                  border: Border.all(color: borderGray),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Row(
                  children: [
                    const SizedBox(width: 6),
                    const Text('Temp folder', style: TextStyle(color: textLight, fontSize: 10)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _tempFolder,
                        style: const TextStyle(color: textLight, fontSize: 10),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    _cmdBtn('Open folder', () {}, 75, bg: Colors.teal.shade800),
                    const SizedBox(width: 6),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _cmdBtn('Refresh Color', () {}, 84, bg: Colors.purple.shade900),
              const SizedBox(width: 8),
              SizedBox(
                width: 362,
                height: 56,
                child: _cmdBtn(
                  'Mạng chậm thì chọn nút rồi click\nvào đây để đến trang download gốc',
                  () {},
                  362,
                  bg: Colors.green.shade900,
                  twoLine: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _cmdBtn(String label, VoidCallback? onPressed, double width,
      {Color bg = const Color(0xFF2B2B2B), bool twoLine = false, bool enabled = true}) {
    return SizedBox(
      width: width,
      height: twoLine ? 40 : 28,
      child: ElevatedButton(
        onPressed: (enabled && onPressed != null) ? onPressed : null,
        style: ElevatedButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: textLight,
          shadowColor: Colors.transparent,
          elevation: 0,
          padding: EdgeInsets.zero,
        ),
        child: twoLine
            ? Text(label,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 9),
                maxLines: 2,
                overflow: TextOverflow.ellipsis)
            : Text(label, style: const TextStyle(fontSize: 11)),
      ),
    );
  }

  // ----- Progress bar -----
  Widget _buildProgressBar() {
    final isSysInfo = _mainTabs[_selectedTab] == 'System Information';
    if (isSysInfo) return const SizedBox.shrink();

    return Container(
      color: panelDark,
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            _partInfo,
            style: const TextStyle(color: Colors.yellow, fontWeight: FontWeight.bold, fontSize: 14),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: _progress,
              minHeight: 20,
              backgroundColor: const Color(0xFF3E3E3E),
              valueColor: AlwaysStoppedAnimation(accentBlue),
            ),
          ),
          const SizedBox(height: 5),
          Text(_speedText,
              style: const TextStyle(color: Colors.cyan, fontWeight: FontWeight.bold, fontSize: 13)),
          const SizedBox(height: 2),
          Text(_progressText,
              style: const TextStyle(color: Color(0xFFCCCCCC), fontWeight: FontWeight.bold, fontSize: 13)),
          const SizedBox(height: 2),
          Text(_secondaryProgress,
              style: const TextStyle(color: Color(0xFF999999), fontStyle: FontStyle.italic, fontSize: 12)),
          const SizedBox(height: 10),
          Row(
            children: [
              const Text('Build: ', style: TextStyle(color: Color(0xFFF0F0F0), fontSize: 12)),
              Text(
                _partInfo.contains('Build:') ? _partInfo : 'Build: ----',
                style: const TextStyle(color: Color(0xFFF0F0F0), fontSize: 12),
              ),
              const Spacer(),
              const Text('Segments:', style: TextStyle(color: Color(0xFFF0F0F0), fontSize: 11)),
              const SizedBox(width: 6),
              DropdownButton<int>(
                value: _segmentCount,
                items: [1, 2, 4, 8, 16]
                    .map((s) => DropdownMenuItem(value: s, child: Text('$s', style: const TextStyle(fontSize: 11))))
                    .toList(),
                onChanged: (v) => setState(() => _segmentCount = v ?? 16),
                style: const TextStyle(fontSize: 11),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: Container(
                    height: 18,
                    color: const Color(0xFF2B2B2B),
                    child: Row(
                      children: List.generate(16, (i) {
                        final active = i < _activeSegments;
                        return Expanded(
                          child: Container(
                            color: active ? accentBlue : const Color(0xFF3E3E3E),
                          ),
                        );
                      }),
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
}
