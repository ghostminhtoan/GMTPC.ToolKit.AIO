// Model dữ liệu cho một ứng dụng/công cụ có thể cài đặt
// Giữ nguyên catalog từ WPF GMTPC Tool (tên, URL, tham số cài đặt)

import 'sub_action.dart';

class AppItem {
  final String id;            // mã unique (VD: ChkInstallIDM)
  final String label;         // tên hiển thị
  final String? downloadUrl;  // link tải trực tiếp (nếu có)
  final String? installArgs;  // tham số cài silent (/S, /silent, ...)
  final String? category;     // nhóm (Popular, Office, ...)
  final bool multipart;       // là file nhiều part (game)
  final List<String>? parts;  // danh sách các part nếu multipart
  final String? finalName;    // tên file ghép cuối (VD: .iso)
  final List<SubAction> subActions; // các nút phụ (Child Buttons) của mục

  AppItem({
    required this.id,
    required this.label,
    this.downloadUrl,
    this.installArgs,
    this.category,
    this.multipart = false,
    this.parts,
    this.finalName,
    this.subActions = const <SubAction>[],
  });
}
