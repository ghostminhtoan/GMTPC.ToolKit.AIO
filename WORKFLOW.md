# WORKFLOW — GMTPC ToolKit AIO (Flutter + Rust)

> 📍 **File này nằm ở Git repo root.** Đây là workspace đúng để mở Kilo session.
> Thư mục cha `GMTPC.Tool all\WORKFLOW.md` trỏ vào file này.
> Không mở session tại thư mục cha `GMTPC.Tool all\` — không có `.git` →
> Kilo báo lỗi checkpoint: "File checkpoints require a Git repository".

## Nhận diện repo (kiểm tra đầu session)

- Repo: `https://github.com/ghostminhtoan/GMTPC.ToolKit.AIO`
- Git user: `ghostminhtoan <ghostminhtoan@gmail.com>`
- Remote: `origin` → GitHub, branch: `master`
- `git status -sb` phải sạch và báo `## master...origin/master` trước khi edit.
- Nếu Kilo báo workspace không phải Git repo: **dừng lại, chuyển session**
  (`tools.kilo.session_move`) sang thư mục chứa file `WORKFLOW.md` này rồi mới làm tiếp.

## Cấu trúc project

| Đường dẫn | Nội dung |
|---|---|
| `lib/main.dart` | Entry point Flutter, khởi tạo cửa sổ (neo top-left, size theo `visibleSize`) |
| `lib/ui/main_window.dart` | UI chính: header, tab rời, lưới 4 cột khung vàng, command bar, footer |
| `lib/constants/app_catalog.dart` | Catalog app port từ WPF |
| `lib/models/app_item.dart` | Model `AppItem` (gồm `subActionLabel`) |
| `lib/rust_bridge.dart` | Dart gọi Rust CLI `gmtp_downloader.exe` qua `Process.start`, parse JSON tiến độ |
| `lib/window_fit.dart` | Win32 work-area + `screen_retriever` visibleSize/visiblePosition |
| `rust_core/src/main.rs` | Rust CLI downloader tải phân đoạn (segmented) |
| `publish/` | Output đóng gói standalone Windows (`.gitignore` đã loại) |

Tham chiếu gốc: `..\ (WPF) GMTPC.TOOL\` (chỉ đọc, không edit nhầm vào đây).

## Toolchain (dùng lại, không tải mới)

- Flutter: `R:\tools\flutter\bin\flutter.bat`
- Pub cache: `R:\HDD R\ZC SYMLINK\USERS\Antigravity code\.pub-cache`
  - Nếu `flutter analyze` báo `Target of URI doesn't exist` cho `window_manager` /
    `screen_retriever_*`: cache pkg bị rỗng → xóa thư mục pkg rỗng đó trong
    `.pub-cache\hosted\pub.dev\` rồi chạy lại `flutter pub get`.
- Windows only.

## Lệnh chuẩn

```powershell
# Phân tích (phải 0 error / 0 warning)
R:\tools\flutter\bin\flutter.bat analyze

# Build release
R:\tools\flutter\bin\flutter.bat build windows --release

# Rust core (khi sửa rust_core)
cargo build --release --manifest-path rust_core\Cargo.toml
```

Đóng gói `publish/`: copy toàn bộ `build\windows\x64\runner\Release\*`
(bằng `Copy-Item -Path`, không dùng `-LiteralPath` với wildcard `*`)
+ `rust_core\target\release\gmtp_downloader.exe`.

Lưu ý build: sau khi move thư mục project, xóa `build/` + `.dart_tool/` cũ
và tạo lại `build\native_assets\windows\` nếu CMake báo thiếu —
cache cũ trỏ đường dẫn cũ sẽ làm build lỗi.

## UI / cửa sổ — các bất biến đã chốt (đừng phá)

1. Tab rời nền `#262626`, tab active chữ/viền vàng; lưới tối đa 4 cột trong
   khung viền vàng mảnh; card có sub-action (Defender Control,
   Activate NetLimiter, backup restore mklink MMT).
2. **Hiển thị 100% checkbox:** cửa sổ tự resize theo chiều cao *đo thật*
   sau render (header/tab/command/footer + lưới theo số hàng).
   Chỉ cuộn trong lưới khi đã chạm trần `visibleSize`.
3. **Vị trí/size:** luôn neo trong `visiblePosition`/`visibleSize`
   (đã trừ Taskbar, không dùng `size` toàn màn hình); đáy cửa sổ
   không bao giờ tràn xuống đè Taskbar.
4. **Zoom DPI:** mặc định **100%**; đồng bộ dropdown `-`/`+`,
   Ctrl+`+`/`-`/`=`/0, Ctrl+lăn chuột. Zoom in → tăng size cửa sổ trước,
   chạm trần mới cuộn nội dung.

## Git / checkpoint

- Mọi thay đổi đều được checkpoint tự động **chỉ khi session ở đúng repo này**.
- Quy trình chốt thay đổi: `analyze` 0 error → build → chạy kiểm tra →
  `git add` các file đã sửa → commit message dạng
  `feat:` / `fix:` / `refactor:` (tiếng Việt, ngắn gọn) → push `master`.
- Không commit `build/`, `publish/`, `.dart_tool/` (đã có trong `.gitignore`).

## Ngôn ngữ

- Luôn trả lời bằng **tiếng Việt**.
- Tên app: **GMTPC ToolKit AIO**; thư mục: `(Flutter) GMTPC ToolKit AIO`.
