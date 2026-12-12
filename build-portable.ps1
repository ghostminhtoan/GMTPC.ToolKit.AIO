# Build GMTPC ToolKit AIO dang SINGLE-FILE PORTABLE:
#   publish\GMTPC.ToolKit.AIO.exe  <- 1 file duy nhat, copy vao bat ky folder nao cung chay.
# Khi chay, exe tu giai nen runtime vao publish\.portable.GMTPC.ToolKit.AIO\runtime\
# va app luu du lieu tai/cai dat trong .portable.GMTPC.ToolKit.AIO\GMTPC (portable mode).
#
# Cach dung:
#   powershell -ExecutionPolicy Bypass -File build-portable.ps1              # build Flutter + Rust + exe portable
#   powershell -ExecutionPolicy Bypass -File build-portable.ps1 -SkipFlutterBuild
param([switch]$SkipFlutterBuild)

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
if ([string]::IsNullOrEmpty($root)) { $root = (Get-Location).Path }
Set-Location -LiteralPath $root

$flutter = 'R:\tools\flutter\bin\flutter.bat'
$csc = 'C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$releaseDir = Join-Path $root 'build\windows\x64\runner\Release'
$publishDir = Join-Path $root 'publish'
$singleExe = Join-Path $publishDir 'GMTPC.ToolKit.AIO.exe'

# 1. Build Flutter release (khong update Flutter SDK)
if (-not $SkipFlutterBuild) {
    & $flutter build windows --release
    if ($LASTEXITCODE -ne 0) { throw "flutter build windows failed ($LASTEXITCODE)" }
}
if (-not (Test-Path (Join-Path $releaseDir 'gmtpctoolkit_aio.exe'))) {
    throw "Thieu build\windows\x64\runner\Release\gmtpctoolkit_aio.exe - hay bo -SkipFlutterBuild"
}

# 2. Rust downloader (build neu chua co)
$downloader = Join-Path $root 'rust_core\target\release\gmtp_downloader.exe'
if (-not (Test-Path $downloader)) {
    cargo build --release --manifest-path (Join-Path $root 'rust_core\Cargo.toml')
    if ($LASTEXITCODE -ne 0) { throw "cargo build failed ($LASTEXITCODE)" }
}

# 3. Stage payload: Flutter Release + gmtp_downloader.exe (cung thu muc voi inner exe)
$stage = Join-Path $env:TEMP ("gmtpc-portable-stage-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Force -Path $stage | Out-Null
try {
    Copy-Item -Path "$releaseDir\*" -Destination $stage -Recurse -Force
    Copy-Item -LiteralPath $downloader -Destination $stage -Force

    # 4. Dong goi payload.zip + lay SHA256 lam "phien ban" runtime
    $payloadZip = Join-Path $env:TEMP ("gmtpc-payload-" + [guid]::NewGuid().ToString('N').Substring(0, 8) + ".zip")
    Compress-Archive -Path "$stage\*" -DestinationPath $payloadZip -CompressionLevel Optimal
    $hash = (Get-FileHash -LiteralPath $payloadZip -Algorithm SHA256).Hash
    Write-Host "Payload SHA256: $hash"

    # 5. Sinh Launcher.cs (thay token hash) + bien dich bang csc .NET Framework
    $launcherSrc = Join-Path $root 'portable_launcher\Launcher.cs'
    $generated = Join-Path $env:TEMP ("gmtpc-Launcher-" + [guid]::NewGuid().ToString('N').Substring(0, 8) + ".cs")
    (Get-Content -LiteralPath $launcherSrc -Raw -Encoding UTF8).Replace('__PAYLOAD_HASH__', $hash) |
        Set-Content -LiteralPath $generated -Encoding UTF8
    New-Item -ItemType Directory -Force -Path $publishDir | Out-Null
    & $csc /nologo /target:winexe /optimize+ "/out:$singleExe" "/resource:$payloadZip,payload.zip" `
        /r:System.IO.Compression.dll /r:System.Windows.Forms.dll $generated
    if ($LASTEXITCODE -ne 0) { throw "csc compile failed ($LASTEXITCODE)" }

    # 6. Don publish: chi con 1 file exe (+ folder .portable neu da tung chay).
    #    Cac file Flutter roi (dll/data/exe cu) o root publish bi xoa de dung chuan 1-file.
    foreach ($leftover in @('gmtpctoolkit_aio.exe', 'flutter_windows.dll',
                            'screen_retriever_windows_plugin.dll', 'window_manager_plugin.dll',
                            'gmtp_downloader.exe')) {
        $p = Join-Path $publishDir $leftover
        if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force }
    }
    $dataDir = Join-Path $publishDir 'data'
    if (Test-Path -LiteralPath $dataDir) { Remove-Item -LiteralPath $dataDir -Recurse -Force }

    Write-Host "Xong: $singleExe"
    Write-Host "Copy RIENG file exe nay vao bat ky folder nao (Desktop/USB/...) roi chay la du."
    Write-Host "Folder .portable.GMTPC.ToolKit.AIO se duoc tao ngay canh exe khi chay."
    Get-Item -LiteralPath $singleExe | Select-Object FullName, Length
}
finally {
    if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
}
