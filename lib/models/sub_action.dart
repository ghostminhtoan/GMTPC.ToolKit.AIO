// Các nút phụ (Child Button) của từng mục, chuyển từ MainWindow.xaml của WPF.
// Mỗi AppItem có thể gán nhiều SubAction; mỗi SubAction có id (x:Name của
// button trong WPF), label (Content của button) và loại hành vi.

/// Loại hành vi của SubAction.
enum SubActionType {
  /// Mở danh sách URL (Process.Start từng URL).
  /// VD: BtnFixIDMExtension "Fix extension IDM"
  openUrls,

  /// Tải file rồi chạy file đó trực tiếp (không tham số).
  /// VD: BtnCrackIDM "Cờ rắck IDM"
  downloadAndRun,

  /// Tải file rồi chạy file đó với tham số.
  /// VD: Btn3DPNet "Run 3DP Net" (Arguments = "/y")
  downloadRunWithArgs,

  /// Tải file về Desktop.
  /// VD: BtnDownloadVietnameseProfile/Template/Shortcut, BtnBackupRestoreMklinkMMT
  downloadToDesktop,

  /// Chạy lệnh qua powershell.exe với quyền Administrator (runas).
  /// VD: BtnWinPEToHDD "WinPE to HDD"
  runPowerShellRunAs,

  /// Mở dialog key của NetLimiter (Vladimir Putin #2 / key XLEVD-...).
  /// VD: BtnActivateNetLimiter "Activate NetLimiter"
  runKeyDialog,

  /// Chạy file có sẵn tại đường dẫn cố định (không tải).
  /// VD: Btn3DPChip "Run 3DP Chip"
  runExternalFile,

  /// Pipeline BID: tải patch Bulk.image.downloader.patch.exe, chạy patch,
  /// chờ tiến trình BID tắt rồi mở BID.exe.
  /// VD: BtnRunBIDActivation "Run BID Activation"
  runBidPatchAndOpenBid,

  /// Bật tắt Defender Control: thêm exclusion cho Temp và
  /// %ProgramFiles(x86)%\DefenderControl, chạy windefend off.vbs (runas),
  /// hỏi Yes/No rồi tải và chạy Defender Control.exe với "/s -p1111".
  /// VD: BtnDefenderControl "Defender Control"
  defenderControl,
}

/// Một nút phụ của một mục (AppItem).
class SubAction {
  final String id; // x:Name của button trong WPF
  final String label; // Content của button
  final SubActionType type;
  final List<String> urls; // dùng cho type openUrls
  final String? url; // dùng cho downloadAndRun / downloadRunWithArgs / downloadToDesktop
  final String? fileName; // tên file khi tải (giá trị mặc định theo type)
  final String? args; // tham số khi chạy file đã tải (type downloadRunWithArgs)
  final String? fixedPath; // dùng cho type runExternalFile
  final String? command; // dùng cho type runPowerShellRunAs

  const SubAction({
    required this.id,
    required this.label,
    required this.type,
    this.urls = const <String>[],
    this.url,
    this.fileName,
    this.args,
    this.fixedPath,
    this.command,
  });
}
