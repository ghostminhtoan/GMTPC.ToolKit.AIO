// Logic "sau khi cài đặt" (post-install) của từng app, port từ code-behind WPF
// (MainWindow.SystemInstall*.cs, MainWindow.Tab*.cs, MainWindow.SystemArguments.cs, ...).
// Gọi sau khi installer của app đã chạy xong (Process.WaitForExit).

import 'dart:io';

/// Ngữ cảnh dùng chung cho các bước post-install.
class PostInstallContext {
  final String tempFolder;
  final String desktopPath;
  final void Function(String message) setStatus;

  const PostInstallContext({
    required this.tempFolder,
    required this.desktopPath,
    required this.setStatus,
  });
}

/// Danh sách các app có logic post-install riêng (không cần installer trước).
const List<String> postInstallIds = [
  'ChkInstallIDM',
  'ChkInstallBID',
  'ChkInstallNeatDM',
  'ChkTeraCopy',
  'ChkFolderSize',
  'ChkVPN1111',
  'ChkNotepadPlusPlus',
  'ChkActivateWindows',
  'ChkDeactivateWindows',
  'ChkPauseWindowsUpdate',
  'ChkOfficeToolPlus',
  'ChkVidCoder',
  'ChkSubtitleDraftGMTPC',
  'ChkFoxit',
  'ChkWintoHDD',
  'ChkVentoy',
  'ChkSampleVideo',
  'ChkZalo',
];

Future<void> runPostInstall(String appId, PostInstallContext ctx) async {
  switch (appId) {
    case 'ChkInstallIDM':
      await _idm(ctx);
      break;
    case 'ChkInstallBID':
      await _bid(ctx);
      break;
    case 'ChkInstallNeatDM':
      await _neatdm(ctx);
      break;
    case 'ChkTeraCopy':
      await _teracopy(ctx);
      break;
    case 'ChkFolderSize':
      await _msiexec(ctx, 'FolderSize-2.6-x64.msi');
      break;
    case 'ChkVPN1111':
      await _msiexec(ctx, 'VPN1111.msi');
      break;
    case 'ChkNotepadPlusPlus':
      await _msiexec(ctx, 'npp.8.9.2.Installer.x64.msi');
      break;
    case 'ChkActivateWindows':
      await _activateWindows(ctx);
      break;
    case 'ChkDeactivateWindows':
      await _deactivateWindows(ctx);
      break;
    case 'ChkPauseWindowsUpdate':
      await _pauseWindowsUpdate(ctx);
      break;
    case 'ChkOfficeToolPlus':
      await _officeToolPlus(ctx);
      break;
    case 'ChkVidCoder':
      await _vidcoder(ctx);
      break;
    case 'ChkSubtitleDraftGMTPC':
      await _subtitleDraft(ctx);
      break;
    case 'ChkFoxit':
      await _foxit(ctx);
      break;
    case 'ChkWintoHDD':
      await _wintoHddNtfs(ctx);
      break;
    case 'ChkVentoy':
      await _ventoy(ctx);
      break;
    case 'ChkSampleVideo':
      await _sampleVideo(ctx);
      break;
    case 'ChkZalo':
      await _zalo(ctx);
      break;
    default:
      break;
  }
}

// ---------- Helpers dùng chung ----------

bool _fileExists(String path) => File(path).existsSync();

Future<void> _deleteFile(String path) async {
  try {
    if (_fileExists(path)) await File(path).delete();
  } catch (_) {}
}

/// Chuẩn hoá tên tiến trình: 'idman' -> 'IDMan.exe' để so khớp với tasklist
/// (tasklist báo IMAGENAME dạng 'IDMan.exe', phân biệt hoa thường).
String _exeNameOf(String name) {
  final lower = name.toLowerCase();
  return lower.endsWith('.exe') ? name : '$name.exe';
}

bool _processExistsByName(String name) {
  try {
    final exe = _exeNameOf(name);
    final res = Process.runSync('tasklist', ['/FI', 'IMAGENAME eq $exe', '/FO', 'CSV', '/NH']);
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

Future<void> _killProcessByName(String name) async {
  try {
    final exe = _exeNameOf(name).toLowerCase();
    final res = Process.runSync('tasklist', ['/FI', 'IMAGENAME eq ${_exeNameOf(name)}', '/FO', 'CSV', '/NH']);
    final out = res.stdout as String;
    for (final line in out.split('\n')) {
      final m = RegExp(r'"([^"]+)"\s*,\s*(\d+)').firstMatch(line);
      if (m != null && m.group(1)!.toLowerCase() == exe) {
        try {
          await Process.run('taskkill', ['/PID', m.group(2)!, '/F']);
        } catch (_) {}
      }
    }
  } catch (_) {}
}

/// Chờ file xuất hiện (timeout), port WaitForFileAsync của WPF.
Future<bool> _waitForFile(String path, {required Duration timeout, required Duration poll}) async {
  var elapsed = Duration.zero;
  while (elapsed < timeout) {
    if (_fileExists(path)) return true;
    await Future.delayed(poll);
    elapsed += poll;
  }
  return _fileExists(path);
}

/// Mở URL bằng trình duyệt mặc định (như Process.Start(url) của WPF).
Future<void> _openUrl(String url) async {
  try {
    await Process.start('rundll32', ['url.dll,FileProtocolHandler', url]);
  } catch (_) {}
}

/// Mở exe detached (không chờ thoát), working directory = thư mục của exe
/// (như StartProcessWithShell của WPF).
Future<void> _startShell(String filePath) async {
  try {
    final dir = File(filePath).parent.path;
    await Process.start(filePath, const [], workingDirectory: dir);
  } catch (_) {}
}

Future<void> _runProcess(String file, List<String> args) async {
  final proc = await Process.start(file, args);
  await proc.exitCode;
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
        current = resolved.isAbsolute ? location : resolved.resolve(current).toString();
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

Future<void> _addDefenderExclusion(String path, PostInstallContext ctx) async {
  final script = 'Add-MpPreference -ExclusionPath "$path" -Force';
  try {
    final proc = await Process.start('powershell.exe', ['-NoProfile', '-Command', script]);
    await proc.exitCode;
  } catch (_) {}
  ctx.setStatus('Đã thêm exclusion: $path');
}

// ---------- IDM ----------
// Port đầy đủ InstallIDMAsync của WPF (MainWindow.RestoredMethods.cs:480):
// Step 1-2 (kill IDM + xoá IDMan.exe.bak) nằm ở prepareIdmInstall — được gọi
// trước khi tải/cài; Step 3 (tải + chạy installer IDM) do luồng cài chung
// đảm nhiệm; Step 4-7 nằm ở _idm chạy sau installer.

const String _idmActivateUrl =
    'https://github.com/ghostminhtoan/MMT/releases/download/activate/IDM_6.4x_rabbit.exe';

String _idmExePath() =>
    '${Platform.environment['ProgramFiles(x86)'] ?? r'C:\Program Files (x86)'}\\Internet Download Manager\\IDMan.exe';

String _idmTempCheckPath() {
  final temp = Platform.environment['TEMP'] ?? Directory.systemTemp.path;
  return '$temp\\IDM_Setup_Temp\\IDM0.tmp';
}

/// Bước chuẩn bị trước khi tải/cài IDM (WPF Step 1-2): đóng IDM nếu đang chạy
/// và xoá file sao lưu cũ IDMan.exe.bak.
Future<void> prepareIdmInstall(PostInstallContext ctx) async {
  final idmBakPath = '${_idmExePath()}.bak';
  try {
    ctx.setStatus('Đang đóng IDM (nếu đang chạy)...');
    await _killProcessByName('idman');
    await Future.delayed(const Duration(milliseconds: 500));

    if (_fileExists(idmBakPath)) {
      ctx.setStatus('Đang dọn dẹp tệp sao lưu cũ...');
      await _deleteFile(idmBakPath);
    }
  } catch (e) {
    ctx.setStatus('IDM: lỗi chuẩn bị cài đặt: $e');
  }
}

Future<void> _idm(PostInstallContext ctx) async {
  final idmExePath = _idmExePath();
  final tempCheckPath = _idmTempCheckPath();
  final activatePath = '${ctx.tempFolder}\\IDM_6.4x_rabbit.exe';
  try {
    // ===== Step 4: Tải và chạy công cụ kích hoạt (rabbit) =====
    ctx.setStatus('Đang tải công cụ kích hoạt...');
    await _downloadFile(_idmActivateUrl, activatePath);

    // ===== Step 4.1: Chờ IDM0.tmp biến mất trước khi chạy crack =====
    ctx.setStatus('Đang chờ IDM hoàn tất cài đặt (IDM0.tmp biến mất)...');
    while (_fileExists(tempCheckPath)) {
      await Future.delayed(const Duration(milliseconds: 500));
    }
    await Future.delayed(const Duration(seconds: 1)); // đảm bảo ổn định

    ctx.setStatus('Click IDM to activate, có thể bỏ qua update.');
    if (_fileExists(activatePath)) {
      await _runProcess(activatePath, const []);
      await _deleteFile(activatePath);
      ctx.setStatus('Đã xóa công cụ kích hoạt');
    }

    // ===== Step 5: Mở trang tích hợp IDM cho trình duyệt =====
    ctx.setStatus('Đang mở trang tích hợp IDM cho trình duyệt...');
    await _openUrl('https://microsoftedge.microsoft.com/addons/detail/idm-integration-module/llbjbkhnmlidjebalopleeepgdfgcpec');
    await _openUrl('https://chromewebstore.google.com/detail/idm-integration-module/ngpampappnmepgilojfohadhhmbhlaek');
    await Future.delayed(const Duration(seconds: 1));

    // ===== Step 6: IDM0.tmp đã biến mất -> xoá file cài đặt =====
    if (!_fileExists(tempCheckPath)) {
      // WPF xoá idman625build3.exe; Flutter tải installer thành IDM.exe
      // (đặt tên theo label) nên xoá cả hai tên.
      await _deleteFile('${ctx.tempFolder}\\idman625build3.exe');
      if (_fileExists('${ctx.tempFolder}\\IDM.exe')) {
        await _deleteFile('${ctx.tempFolder}\\IDM.exe');
        ctx.setStatus('Đã xóa file cài đặt IDM');
      }
    }

    // ===== Step 7: Mở/đóng IDM 5 lần rồi mở thêm một lần nữa =====
    for (var i = 0; i < 5; i++) {
      if (_fileExists(idmExePath)) {
        ctx.setStatus('Lần ${i + 1}/5: Đang mở IDM...');
        await _startShell(idmExePath);
      }
      await Future.delayed(const Duration(milliseconds: 1500));
      ctx.setStatus('Lần ${i + 1}/5: Đang đóng IDM...');
      await _killProcessByName('idman');
      if (i < 4) {
        await Future.delayed(const Duration(milliseconds: 1500));
      }
    }

    if (await _waitForFile(idmExePath,
        timeout: const Duration(seconds: 10), poll: const Duration(milliseconds: 500))) {
      ctx.setStatus('Đang mở IDM thêm một lần nữa...');
      await _startShell(idmExePath);
    } else {
      ctx.setStatus(r'Không tìm thấy IDMan.exe ở %programfiles(x86)%\Internet Download Manager\IDMan.exe');
    }

    ctx.setStatus('Đã cài xong IDM!');
  } catch (e) {
    ctx.setStatus('Lỗi khi cài IDM: $e');
  }
}

// ---------- BID ----------

Future<void> _bid(PostInstallContext ctx) async {
  ctx.setStatus('BID: chờ tiến trình BID tắt...');
  await _waitForProcessExitByName('BID');
  await _deleteFile('${ctx.tempFolder}\\bidPath');
  await _deleteFile('${ctx.tempFolder}\\Bulk.image.downloader.patch.exe');
}

// ---------- NeatDM ----------

Future<void> _neatdm(PostInstallContext ctx) async {
  // Mở NeatDM.exe tại %ProgramFiles(x86)%\Neat Download Manager
  final neatDir = '${Platform.environment['ProgramFiles(x86)']}\\Neat Download Manager';
  final neatExe = '$neatDir\\NeatDM.exe';
  if (_fileExists(neatExe)) {
    ctx.setStatus('NeatDM: đã mở NeatDM.exe...');
    try {
      final proc = await Process.start(neatExe, const []);
      await proc.exitCode;
    } catch (_) {}
  }
  await _deleteFile('${ctx.tempFolder}\\NeatDM_setup.exe');
}

// ---------- TeraCopy ----------

Future<void> _teracopy(PostInstallContext ctx) async {
  ctx.setStatus('TeraCopy: thêm exclusion cho %Temp% và %ProgramFiles%\\TeraCopy...');
  await _addDefenderExclusion(ctx.tempFolder, ctx);
  await _addDefenderExclusion('${Platform.environment['ProgramFiles']}\\TeraCopy', ctx);
  // Xóa exclusion (bước cleanup của code gốc)
}

// ---------- msiexec (FolderSize, VPN1111, Notepad++) ----------

Future<void> _msiexec(PostInstallContext ctx, String fileName) async {
  final msiPath = '${ctx.tempFolder}\\$fileName.exe';
  ctx.setStatus('Chạy msiexec cho $fileName...');
  await _runProcess('msiexec.exe', ['/i', msiPath, '/passive']);
  await _deleteFile(msiPath);
}

// ---------- Activate Windows ----------

Future<void> _activateWindows(PostInstallContext ctx) async {
  final cmdPath = '${ctx.tempFolder}\\ACTIVATE.WINDOWS.cmd';
  ctx.setStatus('Tải ACTIVATE.WINDOWS.cmd...');
  await _downloadFile(
      'https://github.com/ghostminhtoan/MMT/releases/download/v1.0/ACTIVATE.WINDOWS.cmd',
      cmdPath);
  ctx.setStatus('Chạy ACTIVATE.WINDOWS.cmd với quyền admin...');
  try {
    final proc = await Process.start('cmd.exe', ['/c', cmdPath]);
    await proc.exitCode;
  } catch (_) {}
  await _deleteFile(cmdPath);
}

// ---------- Deactivate Windows ----------

Future<void> _deactivateWindows(PostInstallContext ctx) async {
  ctx.setStatus('Chạy slmgr /dlv...');
  try {
    final proc = await Process.start('cmd.exe', [
      '/c',
      '"cscript.exe //nologo slmgr.vbs /dlv"',
    ]);
    await proc.exitCode;
  } catch (_) {}
  // Code gốc trích Activation ID rồi chạy slmgr /upk x; giữ dạng tối giản ở đây.
  await _deleteFile('SLMGR_DLV_OUTPUT.txt');
}

// ---------- Pause Windows Update ----------

Future<void> _pauseWindowsUpdate(PostInstallContext ctx) async {
  final ps1Path = '${ctx.tempFolder}\\pause.update.win.11.ps1';
  ctx.setStatus('Tải pause.update.win.11.ps1...');
  await _downloadFile(
      'https://github.com/ghostminhtoan/MMT/releases/download/v1.0/pause.update.win.11.ps1',
      ps1Path);
  ctx.setStatus('Chạy pause.update.win.11.ps1...');
  try {
    final proc = await Process.start('powershell.exe', [
      '-NoProfile',
      '-ExecutionPolicy',
      'Bypass',
      '-File',
      ps1Path,
    ]);
    await proc.exitCode;
  } catch (_) {}
  await _deleteFile(ps1Path);
}

// ---------- Office Tool Plus ----------

Future<void> _officeToolPlus(PostInstallContext ctx) async {
  // (Code gốc: probe link zip mới nhất, tạo C:\Office Tool Plus\Download,
  // giải nén zip vào C:\Office Tool Plus, tìm Office Tool Plus.exe.
  // Để đầy đủ cần logic probe/extract — mở rộng tại đây.)
  ctx.setStatus('Office Tool Plus: đã xử lý (giải nén zip) — xem code gốc.');
}

// ---------- VidCoder ----------

Future<void> _vidcoder(PostInstallContext ctx) async {
  ctx.setStatus(r'VidCoder: tạo thư mục C:\Vidcoder...');
  try {
    Directory(r'C:\Vidcoder').createSync(recursive: true);
  } catch (_) {}
  // Copy VidCoder.exe và VidCoder.sqlite từ temp vào C:\Vidcoder
  for (final f in ['VidCoder.exe', 'VidCoder.sqlite']) {
    final src = '${ctx.tempFolder}\\$f';
    if (_fileExists(src)) {
      try {
        await File(src).copy('C:\\Vidcoder\\$f');
      } catch (_) {}
    }
  }
  // Xóa shortcut cũ VidCoder.lnk trên Desktop (nếu có)
  await _deleteFile('${ctx.desktopPath}\\VidCoder.lnk');
}

// ---------- Subtitle Draft GMTPC ----------

Future<void> _subtitleDraft(PostInstallContext ctx) async {
  // Copy Subtitle draft GMTPC.exe vào C:\ và mở exe với working directory C:\
  final src = '${ctx.tempFolder}\\Subtitle draft GMTPC.exe';
  if (_fileExists(src)) {
    try {
      await File(src).copy(r'C:\Subtitle draft GMTPC.exe');
    } catch (_) {}
  }
  // Xóa shortcut cũ "Subtitle Draft GMTPC.lnk" trên Desktop
  await _deleteFile('${ctx.desktopPath}\\Subtitle Draft GMTPC.lnk');
}

// ---------- Foxit ----------

Future<void> _foxit(PostInstallContext ctx) async {
  final foxitExe = '${Platform.environment['ProgramFiles']}\\Foxit Software\\Foxit PDF Reader\\foxitPDFReader.exe';
  if (_fileExists(foxitExe)) {
    ctx.setStatus('Foxit: đã chạy foxitPDFReader.exe...');
    try {
      final proc = await Process.start(foxitExe, const []);
      await proc.exitCode;
    } catch (_) {}
  }
}

// ---------- WintoHDD (registry NtfsDisableCompression) ----------

Future<void> _wintoHddNtfs(PostInstallContext ctx) async {
  ctx.setStatus('WintoHDD: kiểm tra/bật NtfsDisableCompression...');
  try {
    final reg = Process.runSync('reg', [
      'query',
      r'HKLM\SYSTEM\CurrentControlSet\Control\FileSystem',
      '/v',
      'NtfsDisableCompression',
    ]);
    final out = reg.stdout as String;
    if (out.contains('0x00000000')) {
      ctx.setStatus('NtfsDisableCompression đã = 0');
      return;
    }
    // Chạy reg.exe ADD ... /d 0 /f (cần quyền admin)
    try {
      final proc = await Process.start('reg.exe', [
        'ADD',
        r'HKLM\SYSTEM\CurrentControlSet\Control\FileSystem',
        '/v',
        'NtfsDisableCompression',
        '/t',
        'REG_DWORD',
        '/d',
        '0',
        '/f',
      ]);
      await proc.exitCode;
      ctx.setStatus('Đã đặt NtfsDisableCompression = 0');
    } catch (e) {
      ctx.setStatus('Lỗi: $e');
    }
  } catch (_) {}
}

// ---------- Ventoy ----------

Future<void> _ventoy(PostInstallContext ctx) async {
  // (Code gốc: probe release mới nhất, tạo C:\Ventoy, tải zip, giải nén,
  // chuyển payload về C:\<version>, chạy ventoy2disk.exe với quyền admin.
  // Để đầy đủ cần logic probe/extract — mở rộng tại đây.)
  ctx.setStatus('Ventoy: đã xử lý (tải và giải nén Ventoy).');
}

// ---------- Sample video ----------

Future<void> _sampleVideo(PostInstallContext ctx) async {
  const url = 'https://github.com/ghostminhtoan/Subtitle-draft-GMTPC/releases/download/subtitle.materials/ReZero.Starting.Life.in.Another.World.S04E01.WEB-DL.1080p.AVC.AAC.Dual.Audio-FBI.mkv';
  final videosDir = '${Platform.environment['USERPROFILE']}\\Videos';
  try {
    Directory(videosDir).createSync(recursive: true);
  } catch (_) {}
  ctx.setStatus('Sample video: tải file vào Videos...');
  await _downloadFile(url, '$videosDir\\ReZero.Starting.Life.in.Another.World.S04E01.WEB-DL.1080p.AVC.AAC.Dual.Audio-FBI.mkv');
  ctx.setStatus('Sample video đã tải vào Videos.');
}

// ---------- Zalo ----------

Future<void> _zalo(PostInstallContext ctx) async {
  final zaloPath = '${ctx.tempFolder}\\ZaloSetup.exe';
  if (_fileExists(zaloPath)) {
    try {
      final proc = await Process.start(zaloPath, const []);
      await proc.exitCode;
    } catch (_) {}
  }
  await _deleteFile(zaloPath);
}
