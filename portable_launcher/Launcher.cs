// GMTPC ToolKit AIO — single-file portable launcher.
//
// File exe này nhúng toàn bộ payload của app Flutter (gmtpctoolkit_aio.exe +
// flutter_windows.dll + data/flutter_assets + gmtp_downloader.exe) dưới dạng
// ZIP. Chạy exe ở BẤT KỲ thư mục nào:
//   1. Giải nén payload vào ".portable.GMTPC.ToolKit.AIO\runtime" cạnh exe
//      (có kiểm tra hash: đúng phiên bản thì dùng lại, không giải nén lại).
//   2. Mở app với GMTPC_PORTABLE_DIR trỏ vào thư mục portable để app lưu dữ
//      liệu tải/cài đặt trong đó — không cần quyền Admin, không đụng registry.
// Chỉ cần 1 file exe này là chạy được; thư mục .portable.GMTPC.ToolKit.AIO là
// do exe TỰ tạo. Mã nguồn được build-portable.ps1 thay token __PAYLOAD_HASH__
// bằng SHA256 của payload.zip rồi biên dịch bằng csc (.NET Framework 4.0).
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Text;
using System.Windows.Forms;

internal static class Program
{
    private const string PayloadHash = "__PAYLOAD_HASH__";
    private const string PortableFolderName = ".portable.GMTPC.ToolKit.AIO";
    private const string InnerExeName = "gmtpctoolkit_aio.exe";

    [STAThread]
    private static int Main(string[] args)
    {
        try
        {
            string exeDir = Path.GetDirectoryName(Assembly.GetExecutingAssembly().Location);
            string portableDir = Path.Combine(exeDir, PortableFolderName);
            Directory.CreateDirectory(portableDir);

            string runtimeDir = EnsureRuntime(portableDir);
            string innerExe = Path.Combine(runtimeDir, InnerExeName);
            if (!File.Exists(innerExe))
                throw new FileNotFoundException("Không tìm thấy " + InnerExeName + " sau khi giải nén.", innerExe);

            var psi = new ProcessStartInfo();
            psi.FileName = innerExe;
            psi.Arguments = JoinArguments(args);
            psi.WorkingDirectory = runtimeDir;
            psi.UseShellExecute = false;
            psi.EnvironmentVariables["GMTPC_PORTABLE_DIR"] = portableDir;

            using (Process proc = Process.Start(psi))
            {
                proc.WaitForExit();
                return proc.ExitCode;
            }
        }
        catch (Exception ex)
        {
            MessageBox.Show(ex.Message, "GMTPC ToolKit AIO (portable)", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }

    private static string JoinArguments(string[] args)
    {
        var parts = new List<string>();
        foreach (string a in args)
        {
            if (a.IndexOf(' ') >= 0 || a.IndexOf('"') >= 0)
                parts.Add("\"" + a.Replace("\"", "\\\"") + "\"");
            else
                parts.Add(a);
        }
        return string.Join(" ", parts.ToArray());
    }

    /// <returns>Thư mục runtime chứa inner exe (đã sẵn sàng để chạy).</returns>
    private static string EnsureRuntime(string portableDir)
    {
        string runtimeDir = Path.Combine(portableDir, "runtime");
        string marker = Path.Combine(runtimeDir, ".payload.hash");
        string innerExe = Path.Combine(runtimeDir, InnerExeName);

        if (File.Exists(innerExe) && File.Exists(marker) &&
            File.ReadAllText(marker).Trim() == PayloadHash)
            return runtimeDir;

        byte[] zipBytes;
        Assembly asm = Assembly.GetExecutingAssembly();
        using (Stream res = asm.GetManifestResourceStream("payload.zip"))
        {
            if (res == null) throw new InvalidOperationException("Thiếu resource payload.zip trong exe.");
            using (var ms = new MemoryStream())
            {
                res.CopyTo(ms);
                zipBytes = ms.ToArray();
            }
        }

        string tmpDir = Path.Combine(portableDir, "runtime.tmp-" + Guid.NewGuid().ToString("N").Substring(0, 8));
        Directory.CreateDirectory(tmpDir);
        try
        {
            ExtractZip(zipBytes, tmpDir);
            File.WriteAllText(Path.Combine(tmpDir, ".payload.hash"), PayloadHash);

            if (!Directory.Exists(runtimeDir))
            {
                Directory.Move(tmpDir, runtimeDir);
                return runtimeDir;
            }

            // Thay runtime cũ (đổi phiên bản): xoá trước, nếu bị khoá (đang chạy)
            // thì dùng thư mục phụ để không phá app đang mở.
            try
            {
                Directory.Delete(runtimeDir, true);
                Directory.Move(tmpDir, runtimeDir);
                return runtimeDir;
            }
            catch
            {
                string altDir = Path.Combine(portableDir, "runtime-" + PayloadHash.Substring(0, 8));
                if (Directory.Exists(altDir)) Directory.Delete(altDir, true);
                Directory.Move(tmpDir, altDir);
                return altDir;
            }
        }
        catch
        {
            if (Directory.Exists(tmpDir)) { try { Directory.Delete(tmpDir, true); } catch { } }
            throw;
        }
    }

    // ---- Trích xuất ZIP tối thiểu (method 0=store, 8=deflate) ----
    // .NET Framework 4.0 không có System.IO.Compression.ZipArchive nên đọc
    // định dạng ZIP trực tiếp qua central directory.
    private static void ExtractZip(byte[] zip, string destRoot)
    {
        string rootFull = Path.GetFullPath(destRoot);
        if (!rootFull.EndsWith(Path.DirectorySeparatorChar.ToString()))
            rootFull += Path.DirectorySeparatorChar;

        int eocd = FindSignature(zip, 0x06054b50, Math.Max(0, zip.Length - 66000), zip.Length - 22);
        if (eocd < 0) throw new InvalidDataException("Payload không phải file ZIP hợp lệ (không thấy End of Central Directory).");

        int total = ReadU16(zip, eocd + 10);
        int cdOffset = ReadU32(zip, eocd + 16);
        int pos = cdOffset;

        for (int i = 0; i < total; i++)
        {
            if (ReadU32(zip, pos) != 0x02014b50)
                throw new InvalidDataException("Payload ZIP hỏng (sai Central Directory header).");
            int method = ReadU16(zip, pos + 10);
            uint compSize = (uint)ReadU32(zip, pos + 20);
            int nameLen = ReadU16(zip, pos + 28);
            int extraLen = ReadU16(zip, pos + 30);
            int commentLen = ReadU16(zip, pos + 32);
            uint localOffset = (uint)ReadU32(zip, pos + 42);
            // Compress-Archive có thể dùng '\' thay vì '/' trong tên entry.
            string entryName = Encoding.UTF8.GetString(zip, pos + 46, nameLen).Replace('\\', '/');

            string destPath = Path.GetFullPath(Path.Combine(destRoot, entryName.Replace('/', '\\')));
            bool insideRoot = destPath.StartsWith(rootFull, StringComparison.OrdinalIgnoreCase);
            if (!insideRoot)
                throw new InvalidDataException("Entry không an toàn trong payload: " + entryName);

            if (entryName.EndsWith("/"))
            {
                Directory.CreateDirectory(destPath);
            }
            else
            {
                Directory.CreateDirectory(Path.GetDirectoryName(destPath));
                int dataPos = (int)localOffset + 30
                            + ReadU16(zip, (int)localOffset + 26)
                            + ReadU16(zip, (int)localOffset + 28);
                ExtractEntry(zip, dataPos, (int)compSize, method, destPath);
            }

            pos += 46 + nameLen + extraLen + commentLen;
        }
    }

    private static void ExtractEntry(byte[] zip, int offset, int compSize, int method, string destPath)
    {
        if (method == 0)
        {
            using (var fs = new FileStream(destPath, FileMode.Create, FileAccess.Write))
                fs.Write(zip, offset, compSize);
        }
        else if (method == 8)
        {
            using (var src = new MemoryStream(zip, offset, compSize))
            using (var deflate = new DeflateStream(src, CompressionMode.Decompress))
            using (var fs = new FileStream(destPath, FileMode.Create, FileAccess.Write))
                deflate.CopyTo(fs);
        }
        else
        {
            throw new InvalidDataException("Phương thức nén không hỗ trợ trong payload: " + method);
        }
    }

    private static int FindSignature(byte[] data, uint sig, int from, int to)
    {
        for (int i = to; i >= from; i--)
        {
            if (ReadU32(data, i) == sig) return i;
        }
        return -1;
    }

    private static int ReadU16(byte[] d, int o)
    {
        return d[o] | (d[o + 1] << 8);
    }

    private static int ReadU32(byte[] d, int o)
    {
        return d[o] | (d[o + 1] << 8) | (d[o + 2] << 16) | (d[o + 3] << 24);
    }
}
