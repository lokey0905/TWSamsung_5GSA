# TWSamsung_5GSA

本專案以台版 Samsung Galaxy 手機為對象，目標是**免 Root、免解鎖 Bootloader，啟用受限制的 5G SA（獨立組網）**。

工具透過 PowerShell、ADB 與 Samsung USB DIAG 讀取及備份基頻政策（Modem EFS）。目前僅支援在[指定的 S23 Ultra 韌體](#支援機型)上套用與還原兩項設定。

- **預設唯讀**，不加參數執行時只列出裝置資訊與六份政策檔的狀態。
- **兩項可分開套用或還原**，分別控制台灣 SA 頻段和電信商政策的換卡刷新要求。
- **寫入前先核對**六份檔案的雜湊、機型、韌體、開機與 SIM 狀態。各項條件見[事前準備](#事前準備)。

> [!IMPORTANT]
> **目前進度（2026-12-20）**
>
> **測試 SIM**　測試門號使用中華電信（`46692`），已換發支援用戶身分加密保護的[新版 SIM 卡（SUCI 卡）](https://www.cht.com.tw/home/consumer/mobservice/basic/950)。
>
> S23 Ultra 重插同一張 SIM 後仍保留兩項修改，當時連線為 **5G NSA**。重啟後兩次讀回時均無卡。各機型尚未實測到 SA 註冊，詳見[實測紀錄](TEST_RESULTS.md)。
>
> **測試地點的 5G SA 涵蓋尚未確認。** 電信商可能尚未在當地部署 SA 網路。僅憑未連上 SA，無法判定政策寫入失敗或手機硬體不支援 SA。
>
> 實機寫入使用先前的單次測試程式。本版腳本已在 S23 Ultra 和 S23+ 實測 `Backup`，`Apply` 與 `Restore` 僅通過離線及模擬測試。工具不會新增 One UI 選單或開通電信商的 SA 服務。

## 目錄

- [修改內容](#修改內容)
  - [兩個欄位的修改前後](#兩個欄位的修改前後)
- [支援機型](#支援機型)
- [事前準備](#事前準備)
- [使用方式](#使用方式)
- [安全檢查與中斷處理](#安全檢查與中斷處理)
- [離線模式與測試](#離線模式與測試)
- [如何確認真的連上 SA](#如何確認真的連上-sa)
- [實測紀錄](TEST_RESULTS.md)
- [專案結構](#專案結構)
- [參考來源](#參考來源)

## 修改內容

腳本會讀取 `/policyman/` 下的六份 XML，只修改其中兩份，其餘四份僅用於比對。

| `-Scope` | 檔案 | 變更 | 影響範圍 |
|---|---|---|---|
| `SA` | `carrier_policy.xml` 第 95 行 | `nr5g_sa_bands` 的 `base` 從 `none` 改為 `hardware` | 只改 `rf_bands_tw_no_SA`。由**所在地** MCC 466 選用，可能涵蓋在台漫遊的外國 SIM。保留 LTE、NSA 與其他地區的清單。 |
| `Refresh` | `policies.xml` 第 16 行 | `refresh_on_sim_change` 從 `true` 改為 `false` | 僅改載入 `carrier_policy.xml` 的項目。這項設定涵蓋整份電信商政策，可能影響其他 SIM 或漫遊時的政策刷新。 |
| `Both`（預設） | 上述兩份 | 套用時先 SA 後 Refresh，還原時順序相反 | 兩項分別寫入、分別驗證，不保證同時成功。 |

### 兩個欄位的修改前後

**1. 台灣 SA 頻段**（`-Scope SA`）

`carrier_policy.xml` 第 15 行定義台灣 MCC 466，第 212–214 行依所在地選用 `rf_bands_tw_no_SA`。第 95 行原本沒有加入任何 SA 頻段，修改後要求使用硬體支援的 SA 頻段。清單名稱及第 96–98 行的 NSA 頻段保持原樣。

```diff
-      <nr5g_sa_bands base="none" />
+  <nr5g_sa_bands base="hardware" />
```

**2. 換卡時的政策刷新**（`-Scope Refresh`）

`policies.xml` 保留原本的載入項目，只關閉該項目的換卡刷新要求。`execute_for`、`load_for` 與其他政策的刷新設定都不變。此欄位無法保證其他機制不會重新載入或覆蓋檔案。

```diff
-  <policy file="/policyman/carrier_policy.xml" execute_for="subs" load_for="subs" refresh_on_sim_change="true" />
+  <policy file="/policyman/carrier_policy.xml" execute_for="subs" load_for="subs" refresh_on_sim_change="false"/>
```

腳本採等長覆寫，保留其餘位元組。SA 那行減少四個縮排空格，Refresh 移除 `/>` 前的一個空格，分別寫入 35 和 8 位元組。兩份檔案仍為 6,741 和 1,886 位元組。還原時一併恢復原本的空格。

## 支援機型

以下比較限於表列的台版韌體。點選「硬體支援 SA」欄的連結可查看晶片原廠規格。各機型的插卡狀態與網路取樣見[實測紀錄](TEST_RESULTS.md#各機型實測結果)。

| 機型 | 型號 / CSC | Android / One UI | AP | CP（基頻） | 硬體支援 SA | 原廠政策允許在台連接 SA | 本專案可修改 SA 政策 |
|---|---|---|---|---|:---:|:---:|:---:|
| Galaxy S23 Ultra | `SM-S9180` / BRI | 16 / 8.0 | `S9180ZHS6EZA1` | `S9180ZCS6EZA1` | [✅ 是](https://www.qualcomm.com/smartphones/products/8-series/snapdragon-8-gen-2-mobile-platform) | ❌ 否 | ✅ 是 |
| Galaxy S23+ | `SM-S9160` / BRI | 16 / 8.0 | `S9160ZHS6EZA1` | `S9160ZCS6EZA1` | [✅ 是](https://www.qualcomm.com/smartphones/products/8-series/snapdragon-8-gen-2-mobile-platform) | ❌ 否 | ❌ 否 |
| Galaxy S23 FE | `SM-S7110` / BRI | 16 / 8.5 | `S7110ZHS8GZG1` | `S7110ZCS8GZG1` | [✅ 是](https://www.qualcomm.com/content/dam/qcomm-martech/dm-assets/documents/snapdragon-8-gen-1-mobile-platform-product-brief.pdf#page=2) | ❌ 否 | ❌ 否 |
| Galaxy S21 Ultra | `SM-G9980` / BRI | 15 / 7.0 | `G9980ZHSGHZB1` | `G9980ZCSGHZB1` | [✅ 是](https://www.qualcomm.com/content/dam/qcomm-martech/dm-assets/documents/prod_brief_qcom_sd888_5g_1.pdf#page=2) | ✅ 是 | - |
| Galaxy S21+ | `SM-G9960` / BRI | 15 / 7.0 | `G9960ZHUBHYD9` | `G9960ZCUBHYD9` | [✅ 是](https://www.qualcomm.com/content/dam/qcomm-martech/dm-assets/documents/prod_brief_qcom_sd888_5g_1.pdf#page=2) | ✅ 是 | - |
| Galaxy S21 | `SM-G9910` / BRI | 15 / 7.0 | `G9910ZHSGHZB1` | `G9910ZCSGHZB1` | [✅ 是](https://www.qualcomm.com/content/dam/qcomm-martech/dm-assets/documents/prod_brief_qcom_sd888_5g_1.pdf#page=2) | ✅ 是 | - |
| Galaxy S21 FE 5G | `SM-G9900` / BRI | 12 / 4.1 | `G9900ZHS3CVJ1` | `G9900ZHS3CVJ1` | [✅ 是](https://www.qualcomm.com/content/dam/qcomm-martech/dm-assets/documents/prod_brief_qcom_sd888_5g_1.pdf#page=2) | ❌ 否 | ❌ 否 |
| Galaxy Z Flip3 5G | `SM-F7110` / BRI | 13 / 5.1.1 | `F7110ZSS5FWK2` | `F7110ZCS5FWK2` | [✅ 是](https://www.qualcomm.com/content/dam/qcomm-martech/dm-assets/documents/prod_brief_qcom_sd888_5g_1.pdf#page=2) | ❌ 否 | ❌ 否 |
| Galaxy A52 5G | `SM-A5260` / BRI | 14 / 6.1 | `A5260ZHSCGYC1` | `A5260ZHSCGYC1` | [✅ 是](https://www.qualcomm.com/news/releases/2020/09/qualcomm-adds-new-5g-mobile-platform-snapdragon-7-series) | ❌ 否 | ❌ 否 |
| Galaxy A42 5G | `SM-A426B` / BRI | 12 / 4.1 | `A426BXXU3DVG3` | `A426BXXU3DVG3` | [✅ 是](https://www.qualcomm.com/news/releases/2020/09/qualcomm-adds-new-5g-mobile-platform-snapdragon-7-series) | ✅ 是 | - |
| Galaxy A32 5G | `SM-A326BR` / BRI | 13 / 5.1 | `A326BRZHSECYB1` | `A326BRZHSECYB1` | [✅ 是](https://www.mediatek.com/zh-tw/press-room/mediatek-announces-dimensity-720-its-newest-5g-chip-for-premium-5g-experiences-on-mid-tier-smartphones) | ❓ 待確認 | ❌ 否 |

**原廠政策的三種狀態**

- ✅ **是**　S21 Ultra、S21+ 和 S21 在台灣使用台灣 SIM 時，政策允許使用硬體支援的 SA 頻段。[A42 5G](TEST_RESULTS.md#a-系列唯讀檢查) 插入中華電信 SIM 後讀到的政策也保留預設數據卡的 SA 頻段。最後一欄以 `-` 表示無需修改這項政策。
- ❌ **否**　適用於台灣的 SA 頻段清單為空。S23 Ultra、S23+ 使用台灣專用規則，S23 FE、S21 FE 5G、[Z Flip3 5G](TEST_RESULTS.md#z-flip3-5g-插卡複核) 和 [A52 5G](TEST_RESULTS.md#a-系列唯讀檢查) 則套用共用的預設規則。
- ❓ **待確認**　[A32 5G](TEST_RESULTS.md#a-系列唯讀檢查) 已插卡測試，尚未取得能判定台灣 SA 限制的聯發科基頻政策。

**專案修改**僅支援表列版本的 S23 Ultra，可套用與還原。S23+ 和 S21 Ultra 僅能檢查與備份，其餘機型使用獨立工具檢查。S23+ 的六份檔案均符合 `Stock`，S21 Ultra 因政策結構不同會顯示 `Unknown`。

原廠政策依修改前或唯讀取得的檔案判斷。政策允許時，實際註冊仍取決於電信商是否開放該機型、門號是否開通及當地 SA 涵蓋。

## 事前準備

**電腦**

- Windows，PowerShell 7.4 以上（`pwsh`）。
- Android Platform Tools 的 `adb.exe`、Samsung USB 驅動。
- 主腳本與同層的 `src/` 資料夾需放在一起。

**手機**

- 已授權 USB 偵錯，ADB 為一般 shell（不需 Root）。
- 實測在 `*#0808#` 的 USB 選單選用 `DM + MODEM + ADB`。腳本不會替你切換 USB 模式。
- 電腦端需看得到 Samsung DiagSerd `MI_02` 的 COM 埠。

**只有寫入時才需要**

- 機型、CSC、AP、CP、Android、One UI 與上表 S23 Ultra 完全相符。
- Knox 為 0、Bootloader 已鎖定、Verified Boot 為 green。
- 沒有在通話中。
- **套用**要求 SIM 1 已載入、SIM 2 無卡，且 SIM 和目前網路代碼均為中華電信 `46692`。
- **還原**不要求網路註冊，可在無卡時執行。

離線模式（`-InputDirectory`）不需要手機、ADB 或 USB。

## 使用方式

在專案資料夾開啟 PowerShell 7。

### 1. 檢查與備份

```powershell
.\TWSamsung_5GSA.ps1
```

```powershell
.\TWSamsung_5GSA.ps1 -Action Backup
```

檢查結果會列出每份檔案的狀態與可辨識的欄位值。

| 狀態 | 意義 |
|---|---|
| `Stock` | 與這版 S23 Ultra 原廠檔案的雜湊相同 |
| `Trial` | 與已驗證的修改版相同（只代表檔案內容，不代表已連上 SA） |
| `Unknown` | 不在收錄清單中。只要有一份是 `Unknown`，就只能檢查和備份 |

### 2. 預覽與套用

```powershell
# 只列出會改哪些位元組，不寫入
.\TWSamsung_5GSA.ps1 -Action Apply -WhatIf
```

```powershell
# 實際寫入，執行前會要求確認
.\TWSamsung_5GSA.ps1 -Action Apply
```

只改其中一項時，使用 `-Scope SA` 或 `-Scope Refresh`。

```powershell
.\TWSamsung_5GSA.ps1 -Action Apply -Scope SA
```

```powershell
.\TWSamsung_5GSA.ps1 -Action Apply -Scope Refresh
```

### 3. 還原

```powershell
# 預覽還原兩項
.\TWSamsung_5GSA.ps1 -Action Restore -WhatIf
```

```powershell
# 兩項都恢復原廠
.\TWSamsung_5GSA.ps1 -Action Restore
```

```powershell
# 只把換卡刷新恢復為 true，保留 SA 設定
.\TWSamsung_5GSA.ps1 -Action Restore -Scope Refresh
```

還原只會反轉這兩個已知欄位，並核對結果是否等於完整的原廠雜湊。已在目標狀態的項目會自動略過。

### 參數

| 參數 | 預設 | 說明 |
|---|---|---|
| `-Action` | `Check` | `Check`、`Backup`、`Apply`、`Restore` |
| `-Scope` | `Both` | `Both`、`SA`、`Refresh`，只影響 `Apply` / `Restore` |
| `-WhatIf` / `-Confirm` | | PowerShell 標準參數，預覽或控制確認提示 |
| `-Serial` | | 有多台 ADB 裝置時指定序號 |
| `-Adb` | `adb.exe` | `adb.exe` 不在 PATH 時傳入完整路徑 |
| `-Port` | 自動 | 指定 COM 埠，例如 `COM5`。仍會核對 USB 父裝置與介面 |
| `-InputDirectory` | | 改用本機的六份 XML，不連線手機（見[離線模式](#離線模式與測試)） |
| `-BackupRoot` | `.\backups` | 備份輸出位置 |

### 備份內容

`Backup` 及有實際變更的 `Apply` / `Restore` 會在 `backups/` 下建立獨立資料夾。`Check`、`-WhatIf`、無需變更或取消確認時，均不會建立備份。

```text
backups/
├─ 20261218-150433567-Backup-xxxxxxxx/
│  ├─ *.xml          六份政策檔
│  └─ SHA256.csv     各檔雜湊與狀態
└─ 20261218-150554018-Apply-xxxxxxxx/
   ├─ before/        寫入前的六份檔案
   ├─ plan.json      本次預定變更
   ├─ events.log     每項寫入的開始與驗證時間（僅實機）
   └─ after/         另開連線讀回的六份檔案（離線模式為計算結果）
```

備份只涵蓋六份 XML，無法用來還原完整 EFS、NV 或個人資料。

## 安全檢查與中斷處理

實機寫入流程如下。

1. 確認 ADB 裝置與 DiagSerd COM 埠屬於同一支手機，無法唯一配對就停止。
2. 核對機型、韌體、Knox、開機鎖定、Verified Boot 和 SIM 狀態。
3. 列出變更，預設等你確認。寫入前先將六份原檔存到 `before/` 並逐位元組核對。
4. 每寫一項前重新檢查裝置狀態、開機識別、SIM 與通話閒置，並重開診斷連線。
5. 寫入前後各重讀六份檔案，逐位元組比對。
6. 全部完成後另開連線讀回，存到 `after/` 再比對一次。

腳本不使用 Root，也不會解鎖、重新開機、清快取或鎖頻。但修改基頻政策仍可能讓行動網路異常，**寫入過程中請勿拔線、換卡或關機**。

**若中途失敗或回應不明**，腳本會停止。請先檢查目前狀態，工具不會自動重試或還原。

1. 保留該次備份資料夾。
2. 重新連接手機，執行預設的檢查。
3. 若只有第一項變更成功，對照 `before/` 後用 `-Scope` 還原需要的那一項。
4. 若出現 `Unknown`，先另做備份比對，**不要**拿其他韌體的檔案覆蓋。

## 離線模式與測試

`-InputDirectory` 指向含六份 XML 的資料夾（例如 `Backup` 的輸出或實機備份裡的 `before/`、`after/`），全程只在電腦上處理。有差異的 `Apply` / `Restore` 會產生新副本，來源檔案不變。加上 `-WhatIf` 僅預覽。

```powershell
.\TWSamsung_5GSA.ps1 -InputDirectory .\sample -Action Apply -WhatIf
```

```powershell
.\TWSamsung_5GSA.ps1 -InputDirectory .\sample -Action Apply
```

`tests/` 內有兩組不需手機的測試，涵蓋原廠與重插後讀回檔的逐位元組比對、反向還原、版本不符、部分失敗，以及模擬 DIAG 封包。執行時請分別指定原廠檔案與對應修改版的資料夾。

```powershell
pwsh -NoProfile -File .\tests\Offline.Tests.ps1 -OriginalDirectory .\sample -TrialDirectory .\modified
```

```powershell
pwsh -NoProfile -File .\tests\Transport.Tests.ps1 -OriginalDirectory .\sample -TrialDirectory .\modified
```

發布的壓縮檔不含任何裝置 XML 或診斷紀錄，需自行從手機備份取得。

## 如何確認真的連上 SA

請針對**實際使用行動數據的那張 SIM** 核對以下兩項。5G 圖示、檔案顯示 `Trial` 或開發人員選項都不足以確認 SA。

- PS/WWAN 已註冊，狀態為 `HOME` 或 `ROAMING`。
- 同一筆註冊的接取技術（RAT）為 `NR`。

依 [Android 網路類型定義](https://developer.android.com/reference/android/telephony/TelephonyManager#NETWORK_TYPE_NR)，NSA 的數據制式仍會回報 LTE。[`NR_NSA` 顯示規則](https://developer.android.com/reference/android/telephony/TelephonyDisplayInfo#OVERRIDE_NETWORK_TYPE_NR_NSA) 也涵蓋具備雙連線能力的 LTE 網路，單憑這個值無法確認當下有 NR 副連線。

[查看 S23 Ultra 同卡重插與重啟的讀回結果](TEST_RESULTS.md#s23-ultra-兩輪測試) · [了解換卡覆寫與 SA 註冊的關係](TEST_RESULTS.md#換卡覆寫與-sa-註冊)

## 專案結構

```text
TWSamsung_5GSA.ps1        主程式入口
src/Policy.ps1            雜湊清單、等長修改與 XML 驗證
src/Device.ps1            ADB 狀態讀取、COM 埠配對、寫入前檢查
src/SamsungPolicyPort.cs  DIAG 序列埠的 EFS 讀寫
tests/                    離線與模擬傳輸測試
TEST_RESULTS.md           各機型實測紀錄、換卡與重啟比對
```

## 參考來源

- [gsmboy.tsai 的 Facebook 貼文](https://www.facebook.com/gsmboy.tsai/posts/pfbid035LdkJm1sx7xUcpQ4uoExUbtk2P39ZdYDDt4snyakY363gA1t9sjBhNhXCmyqaWsTl)
- [Android 行動網路類型](https://developer.android.com/reference/android/telephony/TelephonyManager#NETWORK_TYPE_NR)與 [5G NSA 顯示規則](https://developer.android.com/reference/android/telephony/TelephonyDisplayInfo#OVERRIDE_NETWORK_TYPE_NR_NSA)
- [3GPP TS 27.007](https://www.etsi.org/deliver/etsi_ts/127000_127099/127007/18.06.00_60/ts_127007v180600p.pdf) 第 5.9 與 10.1.47 節，說明 `WS46` 與 `C5GREG` 查詢
