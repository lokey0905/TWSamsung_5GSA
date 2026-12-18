# TWSamsung_5GSA

本專案以台版 Samsung Galaxy 手機為對象，目標是**免 Root、免解鎖 Bootloader，啟用受限制的 5G SA（獨立組網）**。

工具透過 PowerShell、ADB 與 Samsung USB DIAG 讀取及備份基頻政策（Modem EFS）。目前僅支援在[指定的 S23 Ultra 韌體](#支援機型)上套用與還原兩項設定。

- **預設唯讀**，不加參數執行時只列出裝置資訊與六份政策檔的狀態。
- **兩項可分開套用或還原**，分別控制台灣 SA 頻段和電信商政策的換卡刷新要求。
- **寫入前先核對**六份檔案的雜湊、機型、韌體、開機與 SIM 狀態。各項條件見[事前準備](#事前準備)。

> [!IMPORTANT]
> **目前進度（2026-12-18）**
>
> - S23 Ultra 免 Root 寫入兩項修改後，重插同一張中華電信 SIM，修改都保留。
> - S23 Ultra 重插後仍為 **5G NSA**。S23+ 四次均註冊 LTE，顯示 `NR_NSA`。兩支都**未觀察到 5G SA 註冊**。
> - **S23+ 已完成兩次實機唯讀備份**，六份 XML 均與本版 S23 Ultra 原廠檔逐位元組相同。S23+ 仍限檢查與備份。
> - S23 Ultra 的實機寫入使用先前的單次測試程式。本版腳本已實測 S23+ 的 `Backup`，套用與還原僅做過離線及模擬測試。
> - 本工具不會新增 One UI 選單，也不會替你開通電信商的 SA 服務。

## 目錄

- [修改內容](#修改內容)
  - [兩個欄位的修改前後](#兩個欄位的修改前後)
- [支援機型](#支援機型)
- [事前準備](#事前準備)
- [使用方式](#使用方式)
- [安全檢查與中斷處理](#安全檢查與中斷處理)
- [離線模式與測試](#離線模式與測試)
- [如何確認真的連上 SA](#如何確認真的連上-sa)
- [實測紀錄](#實測紀錄)
- [專案結構](#專案結構)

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

| 機型 | 型號 / CSC | Android / One UI | AP | CP（基頻） | 腳本可做的事 |
|---|---|---|---|---|---|
| Galaxy S23 Ultra | `SM-S9180` / BRI | 16 / 8.0 | `S9180ZHS6EZA1` | `S9180ZCS6EZA1` | 檢查、備份、套用、還原。**唯一可寫入的組合。** |
| Galaxy S23+ | `SM-S9160` / BRI | 16 / 8.0 | `S9160ZHS6EZA1` | `S9160ZCS6EZA1` | 僅檢查、備份。實機兩次讀回的六份檔案均為 `Stock`。 |
| Galaxy S21 Ultra | `SM-G9980` / BRI | 15 / 7.0 | `G9980ZHSGHZB1` | `G9980ZCSGHZB1` | 僅檢查、備份。原廠政策結構不同，會顯示 `Unknown`。 |

上表版本皆為實機讀值。`Stock` 只代表檔案內容符合參考雜湊。即使 S23+ 六份檔案都相同，腳本仍會依型號與韌體限制寫入。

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

- **S23 Ultra** 重插後回報 `HOME / LTE`、`NR_NSA`，實體通道同時列出 LTE 主連線和 NR 副連線，確認當時為 NSA。
- **S23+** 使用中華電信 `46692`。四次取樣均為 `HOME / LTE`、`NR_NSA`，實體通道只列出 LTE B3 主連線。取樣期間未觀察到 NR 副連線或 SA 註冊。

## 實測紀錄

實機資料來自 2026-12-11 與 2026-12-18 的檢查及修改紀錄。

| 機型與階段 | 台灣分支條件 | SA 頻段 | 換卡刷新 | 結果 |
|---|---|---|---|---|
| S23 Ultra 原廠 | 所在地 MCC 466 | `base="none"`（清單為空），NSA 頻段保留 | `true` | 台灣分支沒有可用的 SA 頻段 |
| S23 Ultra 第一輪 | 無卡時只改 SA | `none → hardware` | `true` | 插卡後 `carrier_policy.xml` 回到原值，六份檔案均與原廠相同，連線 NSA |
| S23 Ultra 第二輪 | 插卡時先改 SA，再改刷新 | `none → hardware` | `true → false` | 同卡重插後兩次重讀都保留修改，連線 NSA |
| S23+ 原廠 | 所在地 MCC 466 | `base="none"`（SA 清單為空），NSA 頻段保留 | `true` | 兩次唯讀備份均與 S23 Ultra 原廠相同。LTE 註冊，顯示 `NR_NSA`，未見 SA |
| S21 Ultra 原廠 | SIM 與所在地 MCC 皆為 466 | `rf_bands base="hardware"`（整組硬體頻段） | `true` | LTE 註冊並顯示 NR_NSA，未見 SA |

**尚未釐清的事**

- 兩輪的插卡時機和刷新值都不同，無法單獨證明是 `refresh_on_sim_change=false` 讓修改沒被覆寫。
- S23 Ultra 尚未測試換另一張 SIM、重新開機或更新韌體後修改是否保留。S23+ 未測試政策寫入或還原。
- 尚未獨立確認測試地點的中華電信 SA 涵蓋，無法單憑上述取樣判定未註冊 SA 的原因。

## 專案結構

```text
TWSamsung_5GSA.ps1        主程式入口
src/Policy.ps1            雜湊清單、等長修改與 XML 驗證
src/Device.ps1            ADB 狀態讀取、COM 埠配對、寫入前檢查
src/SamsungPolicyPort.cs  DIAG 序列埠的 EFS 讀寫
tests/                    離線與模擬傳輸測試
```
