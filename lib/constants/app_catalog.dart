// Catalog ứng dụng — chuyển từ MainWindow.SystemArguments.cs (WPF)
// Mỗi mục: id, label, url, args, category, multipart (game nhiều part)

import 'package:gmtpctoolkit_aio/models/app_item.dart';
import 'package:gmtpctoolkit_aio/models/sub_action.dart';

class AppCatalog {
  static final List<AppItem> all = [
    // ---------------- Popular ----------------
    AppItem(
      id: 'ChkInstallIDM',
      label: 'IDM',
      downloadUrl: 'https://tinyurl.com/idmhcmvn',
      installArgs: '/s /a /u /o /quiet /skipdlgst',
      category: 'Popular',
      subActions: [
        SubAction(
          id: 'BtnFixIDMExtension',
          label: 'Fix extension IDM',
          type: SubActionType.openUrls,
          urls: [
            'https://microsoftedge.microsoft.com/addons/detail/idm-integration-module/llbjbkhnmlidjebalopleeepgdfgcpec',
            'https://chromewebstore.google.com/detail/idm-integration-module/ngpampappnmepgilojfohadhhmbhlaek',
          ],
        ),
        SubAction(
          id: 'BtnCrackIDM',
          label: 'Cờ rắck IDM',
          type: SubActionType.downloadAndRun,
          url: 'https://github.com/ghostminhtoan/MMT/releases/download/activate/IDM_6.4x_Crack.exe',
          fileName: 'IDM_6.4x_Crack.exe',
        ),
      ],
    ),
    AppItem(
      id: 'ChkInstallBID',
      label: 'Bulk Image Downloader',
      downloadUrl: 'https://bulkimagedownloader.com/files/bid_6_62_setup_x64.exe',
      installArgs: '',
      category: 'Popular',
      subActions: [
        SubAction(
          id: 'BtnRunBIDActivation',
          label: 'Run BID Activation',
          type: SubActionType.runBidPatchAndOpenBid,
        ),
      ],
    ),
    AppItem(
      id: 'ChkInstallNeatDM',
      label: 'Neat Download Manager',
      downloadUrl: 'https://neatdownloadmanager.com/file/NeatDM_setup.exe',
      installArgs: '/silent',
      category: 'Popular',
    ),
    AppItem(
      id: 'ChkInstallWinRAR',
      label: 'Winrar',
      downloadUrl: 'https://github.com/ghostminhtoan/MMT/releases/download/v1.0/WinRAR.exe',
      installArgs: '/silent /I /EN',
      category: 'Popular',
    ),
    AppItem(
      id: 'ChkActivateWindows',
      label: 'Tự động kích hoạt Windows',
      category: 'Popular',
    ),
    AppItem(
      id: 'ChkDeactivateWindows',
      label: 'Gỡ kích hoạt Windows',
      category: 'Popular',
    ),
    AppItem(
      id: 'ChkPauseWindowsUpdate',
      label: 'Pause Windows Update',
      category: 'Popular',
    ),
    AppItem(
      id: 'ChkVcredist',
      label: 'Vcredist 2005-2022',
      downloadUrl: 'https://github.com/ghostminhtoan/MMT/releases/download/v1.0/vcredist.all.in.one.by.MMT.Windows.Tech.exe',
      installArgs: '/passive',
      category: 'Popular',
    ),
    AppItem(
      id: 'ChkDirectX',
      label: 'Directx',
      downloadUrl: 'https://github.com/ghostminhtoan/MMT/releases/download/v1.0/DirectX.exe',
      installArgs: '/passive',
      category: 'Popular',
    ),
    AppItem(
      id: 'ChkJava',
      label: 'Java',
      downloadUrl: 'https://github.com/ghostminhtoan/MMT/releases/download/v1.0/java.exe',
      installArgs: '/s',
      category: 'Popular',
    ),
    AppItem(
      id: 'ChkOpenAL',
      label: 'OpenAL',
      downloadUrl: 'https://github.com/ghostminhtoan/MMT/releases/download/v1.0/oalinst.exe',
      installArgs: '/S',
      category: 'Popular',
    ),
    AppItem(
      id: 'ChkRevoUninstaller',
      label: 'Revo Uninstaller',
      downloadUrl: 'https://github.com/ghostminhtoan/MMT/releases/download/v1.0/RevoUninstallerPro.exe',
      installArgs: '/S',
      category: 'Popular',
    ),
    AppItem(
      id: 'ChkInstallZalo',
      label: 'Zalo',
      downloadUrl: 'https://zalo.me/download/zalo-pc?utm=90000',
      installArgs: '/s',
      category: 'Popular',
    ),

    // ---------------- Office ----------------
    AppItem(
      id: 'ChkOfficeToolPlus',
      label: 'Office Tool Plus',
      downloadUrl: 'https://github.com/YerongAI/Office-Tool/releases',
      category: 'Office',
    ),
    AppItem(
      id: 'ChkOfficeSoftmaker',
      label: 'Office Softmaker',
      downloadUrl: 'https://github.com/ghostminhtoan/MMT/releases/download/v1.0/Office.Softmaker.exe',
      installArgs: '/passive',
      category: 'Office',
    ),
    AppItem(
      id: 'ChkActivateOffice',
      label: 'Tự động kích hoạt Office',
      category: 'Office',
    ),
    AppItem(
      id: 'ChkGMTPCFonts',
      label: 'GMTPC Fonts',
      downloadUrl: 'https://github.com/ghostminhtoan/Subtitle-draft-GMTPC/releases/download/subtitle.materials/GMTPC-FONTS.exe',
      installArgs: '',
      category: 'Office',
    ),
    AppItem(
      id: 'ChkNotepadPlusPlus',
      label: 'Notepad++',
      downloadUrl: 'https://github.com/notepad-plus-plus/notepad-plus-plus/releases/download/v8.9.2/npp.8.9.2.Installer.x64.msi',
      installArgs: '/passive /norestart',
      category: 'Office',
    ),

    // ---------------- Subtitle ----------------
    AppItem(
      id: 'ChkSubtitleEdit',
      label: 'Subtitle Edit',
      downloadUrl: 'https://github.com/ghostminhtoan/Subtitle-draft-GMTPC/releases/download/subtitle.materials/Subtitle.Edit.-.GMTPC.portable.exe',
      installArgs: '/passive',
      category: 'Subtitle',
      subActions: [
        SubAction(
          id: 'BtnDownloadVietnameseProfile',
          label: 'Profile',
          type: SubActionType.downloadToDesktop,
          url: 'https://github.com/ghostminhtoan/Subtitle-draft-GMTPC/releases/download/subtitle.materials/vietnamese.profile.profile',
          fileName: 'vietnamese.profile.profile',
        ),
        SubAction(
          id: 'BtnDownloadMultipleReplace',
          label: 'Template',
          type: SubActionType.downloadToDesktop,
          url: 'https://github.com/ghostminhtoan/Subtitle-draft-GMTPC/releases/download/subtitle.materials/multiple_replace.template',
          fileName: 'multiple_replace.template',
        ),
        SubAction(
          id: 'BtnDownloadShortcutMMT',
          label: 'Shortcut',
          type: SubActionType.downloadToDesktop,
          url: 'https://github.com/ghostminhtoan/Subtitle-draft-GMTPC/releases/download/subtitle.materials/shortcut.MMT.xml',
          fileName: 'shortcut.MMT.xml',
        ),
      ],
    ),
    AppItem(
      id: 'ChkVidCoder',
      label: 'VidCoder',
      downloadUrl: 'https://github.com/ghostminhtoan/MMT/releases/download/v1.0/vidcoder.exe',
      category: 'Subtitle',
    ),
    AppItem(
      id: 'ChkBoilsoftVideoSplitter',
      label: 'Boilsoft Video Splitter',
      downloadUrl: 'https://github.com/ghostminhtoan/MMT/releases/download/v1.0/BoilsoftVideoSplitter.8.3.3.by.elchupacabra.exe',
      installArgs: '/S',
      category: 'Subtitle',
    ),
    AppItem(
      id: 'ChkVibe',
      label: 'Vibe',
      downloadUrl: 'https://github.com/ghostminhtoan/MMT/releases/download/v1.0/vibe.exe',
      installArgs: '/S',
      category: 'Subtitle',
    ),
    AppItem(
      id: 'ChkMKVToolNix',
      label: 'MKVToolNix MKVCleaver',
      downloadUrl: 'https://github.com/ghostminhtoan/MMT/releases/download/v1.0/mkvtoolnix-mkvcleaver.exe',
      installArgs: '/S',
      category: 'Subtitle',
    ),
    AppItem(
      id: 'ChkSubtitleDraftGMTPC',
      label: 'Subtitle Draft GMTPC',
      downloadUrl: 'https://raw.githubusercontent.com/ghostminhtoan/Subtitle-draft-GMTPC/refs/heads/master/Subtitle%20draft%20GMTPC.exe',
      category: 'Subtitle',
    ),
    AppItem(
      id: 'ChkDownloadSampleVideo',
      label: 'Download sample video',
      downloadUrl: 'https://github.com/ghostminhtoan/Subtitle-draft-GMTPC/releases/download/subtitle.materials/ReZero.Starting.Life.in.Another.World.S04E01.WEB-DL.1080p.AVC.AAC.Dual.Audio-FBI.mkv',
      category: 'Subtitle',
    ),

    // ---------------- Multimedia ----------------
    AppItem(
      id: 'ChkAdvancedCodecPack',
      label: 'Advanced Codec Pack',
      downloadUrl: 'https://github.com/ghostminhtoan/MMT/releases/download/v1.0/ADVANCED_Codec_Pack.exe',
      installArgs: '/S /V/qn',
      category: 'Multimedia',
    ),
    AppItem(
      id: 'ChkPotPlayer',
      label: 'PotPlayer',
      downloadUrl: 'https://t1.daumcdn.net/potplayer/PotPlayer/Version/Latest/PotPlayerSetup64.exe',
      installArgs: '/S',
      category: 'Multimedia',
    ),
    AppItem(
      id: 'ChkFastStone',
      label: 'FastStone Capture',
      downloadUrl: 'https://github.com/ghostminhtoan/MMT/releases/download/v1.0/FastStone.Capture.exe',
      installArgs: '/silent',
      category: 'Multimedia',
    ),
    AppItem(
      id: 'ChkFoxit',
      label: 'Foxit PDF Reader',
      downloadUrl: 'https://cdn01.foxitsoftware.com/product/reader/desktop/win/2025.2.0/FoxitPDFReader20252_L10N_Setup_Prom_x64.exe',
      installArgs: '/quiet',
      category: 'Multimedia',
    ),
    AppItem(
      id: 'ChkBandiview',
      label: 'Bandiview (Picture viewer)',
      downloadUrl: 'https://github.com/ghostminhtoan/MMT/releases/download/v1.0/Bandiview.exe',
      installArgs: '/silent',
      category: 'Multimedia',
    ),

    // ---------------- System ----------------
    AppItem(
      id: 'ChkMMTApps',
      label: 'MMT Apps',
      downloadUrl: 'https://github.com/ghostminhtoan/MMT/releases/download/v1.0/MMT.Apps.exe',
      installArgs: '/passive',
      subActions: [
        SubAction(
          id: 'BtnBackupRestoreMklinkMMT',
          label: 'backup restore mklink MMT',
          type: SubActionType.downloadToDesktop,
          url: 'https://github.com/ghostminhtoan/MMT/releases/download/v1.0/backup.restore.mklink.MMT.xlsx',
          fileName: 'backup.restore.mklink.MMT.xlsx',
        ),
      ],
      category: 'System',
    ),
    AppItem(
      id: 'ChkDISMPP',
      label: 'DISM++',
      downloadUrl: 'https://github.com/ghostminhtoan/MMT/releases/download/WinPE/DISM++.exe',
      installArgs: '/s',
      subActions: [
        SubAction(
          id: 'BtnDefenderControl',
          label: 'Defender Control',
          type: SubActionType.defenderControl,
        ),
      ],
      category: 'System',
    ),
    AppItem(
      id: 'ChkComfortClipboardPro',
      label: 'Comfort Clipboard Pro',
      downloadUrl: 'https://github.com/ghostminhtoan/MMT/releases/download/v1.0/Comfort.Clipboard.Pro.7.0.2.exe',
      installArgs: '/passive',
      category: 'System',
    ),
    AppItem(
      id: 'ChkFolderSize',
      label: 'FolderSize',
      downloadUrl: 'https://github.com/ghostminhtoan/MMT/releases/download/v1.0/FolderSize-2.6-x64.msi',
      category: 'System',
    ),
    AppItem(
      id: 'ChkPowerISO',
      label: 'PowerISO',
      downloadUrl: 'https://github.com/ghostminhtoan/MMT/releases/download/v1.0/PowerISO.exe',
      installArgs: '/S',
      category: 'System',
    ),
    AppItem(
      id: 'ChkMemReduct',
      label: 'MemReduct',
      downloadUrl: 'https://github.com/henrypp/memreduct/releases/download/v.3.5.2/memreduct-3.5.2-setup.exe',
      installArgs: '/S',
      category: 'System',
    ),
    AppItem(
      id: 'ChkTeraCopy',
      label: 'TeraCopy',
      downloadUrl: 'https://github.com/ghostminhtoan/MMT/releases/download/v1.0/TeraCopy.Pro.v3.17.0.0.exe',
      installArgs: '/S',
      category: 'System',
    ),
    AppItem(
      id: 'ChkVPN1111',
      label: 'VPN 1111 (Cloudflare)',
      downloadUrl: 'https://1111-releases.cloudflareclient.com/win/latest',
      installArgs: '/passive',
      category: 'System',
    ),
    AppItem(
      id: 'ChkGoogleDrive',
      label: 'Google Drive',
      downloadUrl: 'https://dl.google.com/drive-file-stream/GoogleDriveSetup.exe',
      installArgs: '--silent',
      category: 'System',
    ),
    AppItem(
      id: 'ChkNetLimiter',
      label: 'NetLimiter',
      downloadUrl: 'https://github.com/ghostminhtoan/MMT/releases/download/v1.0/netlimiter-4.1.12.0.exe',
      installArgs: '/passive',
      subActions: [
        SubAction(
          id: 'BtnActivateNetLimiter',
          label: 'Activate NetLimiter',
          type: SubActionType.runKeyDialog,
        ),
      ],
      category: 'System',
    ),

    // ---------------- Partition ----------------
    AppItem(
      id: 'ChkAomeiPartitionAssistant',
      label: 'AOMEI Partition Assistant',
      downloadUrl: 'https://github.com/ghostminhtoan/MMT/releases/download/WinPE/AOMEI.Partition.Assistant.exe',
      installArgs: '/passive',
      category: 'Partition',
    ),
    AppItem(
      id: 'ChkDiskGenius',
      label: 'Disk Genius',
      downloadUrl: 'https://github.com/ghostminhtoan/MMT/releases/download/WinPE/Disk.Genius.exe',
      installArgs: '/s',
      category: 'Partition',
    ),

    // ---------------- Gaming ----------------
    AppItem(
      id: 'ChkProcessLasso',
      label: 'Process Lasso',
      downloadUrl: 'https://github.com/ghostminhtoan/MMT/releases/download/v1.0/Process.Lasso.exe',
      installArgs: '/s',
      category: 'Gaming',
    ),
    AppItem(
      id: 'ChkThrottlestop',
      label: 'Throttlestop',
      downloadUrl: 'https://github.com/ghostminhtoan/MMT/releases/download/v1.0/Throttlestop.exe',
      installArgs: '/s',
      category: 'Gaming',
    ),
    AppItem(
      id: 'ChkMSIAfterburner',
      label: 'MSI Afterburner',
      downloadUrl: 'https://github.com/ghostminhtoan/MMT/releases/download/v1.0/MSI.Afterburner.exe',
      installArgs: '',
      category: 'Gaming',
    ),
    AppItem(
      id: 'ChkLeagueOfLegends',
      label: 'League of Legends VN',
      downloadUrl: 'https://lol.secure.dyn.riotcdn.net/channels/public/x/installer/current/live.vn2.exe',
      installArgs: '',
      category: 'Gaming',
    ),
    AppItem(
      id: 'ChkPorofessor',
      label: 'Porofessor',
      downloadUrl: 'https://github.com/ghostminhtoan/MMT/releases/download/v1.0/Porofessor.exe',
      installArgs: '',
      category: 'Gaming',
    ),
    AppItem(
      id: 'ChkSamuraiMaiden',
      label: 'Samurai Maiden',
      category: 'Gaming',
    ),
    AppItem(
      id: 'ChkGhostOfTsushima',
      label: 'Ghost of Tsushima',
      multipart: true,
      parts: List.generate(29, (i) =>
          'https://github.com/ghostminhtoan/MMT/releases/download/game/Ghost.of.Tsushima_LinkNeverDie.Com.part${(i + 1).toString().padLeft(2, '0')}.rar'),
      finalName: 'Ghost.of.Tsushima_LinkNeverDie.Com.iso',
      category: 'Gaming',
    ),
    AppItem(
      id: 'ChkJumpForce',
      label: 'Jump Force (11 parts)',
      multipart: true,
      parts: List.generate(11, (i) =>
          'https://github.com/ghostminhtoan/MMT/releases/download/game/JUMP.FORCE_LinkNeverDie.Com.part${(i + 1).toString().padLeft(2, '0')}.${i == 0 ? 'exe' : 'rar'}'),
      finalName: 'JUMP.FORCE_LinkNeverDie.Com.iso',
      category: 'Gaming',
    ),

    // ---------------- Driver ----------------
    AppItem(
      id: 'Chk3DPChip',
      label: '3DP Chip (all driver trừ internet)',
      downloadUrl: 'https://www.3dpchip.com/3dp/chip.exe',
      installArgs: '/S',
      category: 'Driver',
      subActions: [
        SubAction(
          id: 'Btn3DPChip',
          label: 'Run 3DP Chip',
          type: SubActionType.runExternalFile,
          fixedPath: r'R:\HDD R\ZC SYMLINK\USERS\Downloads\Programs\3DP_Chip_v2510.exe',
        ),
      ],
    ),
    AppItem(
      id: 'Chk3DPNet',
      label: '3DP Net - driver internet',
      downloadUrl: 'https://www.3dpchip.com/3dp/net.exe',
      installArgs: '/S',
      category: 'Driver',
      subActions: [
        SubAction(
          id: 'Btn3DPNet',
          label: 'Run 3DP Net',
          type: SubActionType.downloadRunWithArgs,
          url: 'https://github.com/ghostminhtoan/MMT/releases/download/v1.0/3DP.Net.exe',
          fileName: '3DP_Net_v2101.exe',
          args: '/y',
        ),
      ],
    ),

    // ---------------- Browser ----------------
    AppItem(
      id: 'ChkChrome',
      label: 'Google Chrome',
      downloadUrl: 'https://dl.google.com/chrome/install/latest/chrome_installer.exe',
      installArgs: '/silent /install',
      category: 'Browser',
    ),
    AppItem(
      id: 'ChkCocCoc',
      label: 'Cốc Cốc',
      downloadUrl: 'https://github.com/ghostminhtoan/MMT/releases/download/v1.0/CocCoc.exe',
      installArgs: '/silent /install',
      category: 'Browser',
    ),
    AppItem(
      id: 'ChkEdge',
      label: 'Microsoft Edge',
      downloadUrl: 'https://go.microsoft.com/fwlink/?linkid=2108834&Channel=Stable&language=vi',
      installArgs: '/silent /install',
      category: 'Browser',
    ),
    AppItem(
      id: 'ChkBrave',
      label: 'Brave',
      downloadUrl: 'https://laptop-updates.brave.com/download/BRV010?bitness=64',
      installArgs: '',
      category: 'Browser',
    ),

    // ---------------- Remote Desktop ----------------
    AppItem(
      id: 'ChkUltraviewer',
      label: 'Ultraviewer',
      downloadUrl: 'https://dl2.ultraviewer.net/UltraViewer_setup_6.6_vi.exe',
      installArgs: '/silent',
      category: 'Remote Desktop',
    ),
    AppItem(
      id: 'ChkTeamViewerQS',
      label: 'TeamViewer QuickSupport',
      downloadUrl: 'https://dl.teamviewer.com/download/TeamViewerQS_x64.exe',
      installArgs: '',
      category: 'Remote Desktop',
    ),
    AppItem(
      id: 'ChkTeamViewerFull',
      label: 'TeamViewer Full',
      downloadUrl: 'https://tinyurl.com/teamviewerlatest',
      installArgs: '/S /V/qn',
      category: 'Remote Desktop',
    ),
    AppItem(
      id: 'ChkAnyDesk',
      label: 'AnyDesk',
      downloadUrl: 'https://tinyurl.com/anydesk621',
      installArgs: '',
      category: 'Remote Desktop',
    ),
    AppItem(
      id: 'ChkVMWare162Lite',
      label: 'VMWare 16.2 lite',
      downloadUrl: 'https://github.com/ghostminhtoan/MMT/releases/download/v1.0/VMware_Workstation_16.2.2_Lite_Eng_._Rus.exe',
      installArgs: '',
      category: 'Remote Desktop',
    ),

    // ---------------- Windows (Setup) ----------------
    AppItem(
      id: 'ChkVentoy',
      label: 'Ventoy',
      downloadUrl: 'https://github.com/ventoy/Ventoy/releases',
      category: 'Windows Setup',
    ),
    AppItem(
      id: 'ChkWintoHDD',
      label: 'WintoHDD',
      downloadUrl: 'https://github.com/ghostminhtoan/MMT/releases/download/WinPE/wintohdd.exe',
      installArgs: '/S',
      category: 'Windows Setup',
      subActions: [
        SubAction(
          id: 'BtnWinPEToHDD',
          label: 'WinPE to HDD',
          type: SubActionType.runPowerShellRunAs,
          command: '-NoProfile -ExecutionPolicy Bypass -Command "irm bit.ly/mmtwinpe | iex"',
        ),
      ],
    ),

    // ---------------- Windows - Microsoft ----------------
    AppItem(
      id: 'ChkWin11_26H1',
      label: 'Win 11 - 26H1 - 2026 Feb - server archive.org',
      category: 'Windows - Microsoft',
    ),

    // ---------------- Windows Mod MMT ----------------
    AppItem(
      id: 'ChkWin10LtscIot21H2',
      label: 'Win 10 LTSC IoT 21H2 - No Defender - Office - MMTPC 3.0',
      category: 'Windows Mod MMT',
    ),
    AppItem(
      id: 'ChkWin10_22H2_2024_December',
      label: 'Win 10 22h2 2024 DECEMBER - Office.365 - win 10 MMTPC 4.0',
      category: 'Windows Mod MMT',
    ),
  ];

  /// Lấy danh sách theo category
  static List<AppItem> byCategory(String category) {
    return all.where((a) => a.category == category).toList();
  }

  /// Tìm theo id
  static AppItem? byId(String id) {
    try {
      return all.firstWhere((a) => a.id == id);
    } catch (_) {
      return null;
    }
  }
}
