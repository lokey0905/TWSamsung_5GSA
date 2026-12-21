# TWSamsung_5GSA

本專案以台版 Samsung Galaxy 手機為對象，目標是**免 Root、免解鎖 Bootloader，啟用受限制的 5G SA（獨立組網）**。

主腳本可透過 ADB 檢查 Samsung 高通機型的行動數據註冊，並透過 Samsung USB DIAG 讀取及備份基頻政策（Modem EFS）。**套用與還原限於[表列的 S23 Ultra 和 S23+ 台版韌體](#支援機型)。**

- **預設唯讀**。未開啟 DIAG 時，`Check` 只顯示 ADB 裝置與註冊資訊。開啟 DIAG 後，再檢查六個政策檔案路徑。
- **備份可讀的檔案**。部分機型只有四或五份 XML。`Backup` 會逐一記錄雜湊與缺檔狀態。
- **兩項可分開套用或還原**，分別控制台灣 SA 頻段和電信商政策的換卡刷新要求。
- **寫入前先核對**六份檔案的雜湊、機型、韌體、開機與 SIM 狀態。各項條件見[事前準備](#事前準備)。

> [!IMPORTANT]
> **目前進度（2026-12-22）**
>
> ✅ **[Galaxy S23 Ultra](TEST_RESULTS.md#s23-ultra-首次註冊-5g-sa) 和 [Galaxy S23+](TEST_RESULTS.md#s23-首次註冊-5g-sa) 均已在中華電信註冊 5G SA**。兩款都確認 `PS/WWAN HOME / NR`，主通道為 **n78**。測試者回報兩款的開發人員選項 `5G network mode` 均為 `SA mode`。
>
> S23 Ultra 本次開機後先連 LTE，約 3 分 22 秒後才轉為 SA。連上前後讀到的六份政策相同。這次觀察無法證明重開機是必要條件，也不能當成固定等待時間。
>
> **測試 SIM**　中華電信（`46692`），已換發支援用戶身分加密保護的[新版 SIM 卡（SUCI 卡）](https://www.cht.com.tw/home/consumer/mobservice/basic/950)。
>
> 兩款的實機修改都由先前的本機專用程式完成。本版主腳本已整合兩款機型的寫入條件，`Apply` 與 `Restore` 通過實機樣本的離線比對及模擬測試，尚未用整合版實機寫入或還原。
>
> **各地 SA 涵蓋可能不同。** 若當地尚未部署 SA，手機仍可能連上 NSA 或 4G。僅憑未連上 SA，無法判定政策寫入失敗或手機硬體不支援 SA。

## 目錄

- [修改內容](#修改內容)
  - [兩個欄位的修改前後](#兩個欄位的修改前後)
- [政策分類](#政策分類)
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

檢查範圍為 `/policyman/` 下的 `carrier_policy.xml`、`policies.xml`、`pre.xml`、`disable_sa_ndds.xml`、`generic_band_restrictions.xml` 和 `lte_feature_restrictions.xml`。只有前兩份可修改。下列行號和位元組長度適用於表列 S23 Ultra 和 S23+ 的韌體。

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

## 政策分類

`Check` 與 `Backup` 以中華電信 SIM（`466-92`）在台灣（MCC `466`）為固定情境，依 XML 順序找出第一個符合的分支。假設手機已上線且有所在地資訊。畫面會列出類別及分支編號，例如 `[A / case 6]`。註冊狀態另由 ADB 讀取。

| 類別 | 台灣適用的規則 | 機型與處理方式 |
|---|---|---|
| A　台灣專用 | 所在地為 466 時選用 `rf_bands_tw_no_SA` | S23 Ultra、S23+。顯示原廠 `none` 或修改後的 `hardware`。只有已驗證的韌體與六份檔案可套用或還原 |
| B　跨區共用 | 台灣落入預設分支 `rf_bands_no_SA_roam`，SA 清單為空 | S23 FE、Z Flip3、S21 FE、A52 5G。只讀取、備份及[離線模擬](#離線模式與測試)，不改共用清單 |
| C　政策允許 | 選用硬體頻段，或由 `initial` 直接允許 | S21 Ultra、S21+、S21、A42 5G。無需修改這項政策 |
| Unknown　待確認 | 缺檔、條件未支援或無法唯一判斷 | 僅檢查與備份。非高通機型不進入這套判讀流程 |

**不能只搜尋清單名稱。** S23 Ultra、S23+ 與 S21 系列的樣本裡都有跨區共用清單，但台灣情境會先符合其他條件。S21 系列的允許條件同時檢查 SIM 與所在地。表中 S21 Ultra 依先前唯讀紀錄歸類，未納入本次離線回歸測試。

## 支援機型

以下比較限於表列的台版韌體。點選「硬體支援 SA」欄的連結可查看晶片原廠規格。各機型的插卡狀態與網路取樣見[實測紀錄](TEST_RESULTS.md#各機型實測結果)。

| 機型 | 型號 / CSC | Android / One UI | AP | CP（基頻） | 硬體支援 SA | 原廠政策允許在台連接 SA | 本專案主腳本可修改 SA 政策 |
|---|---|---|---|---|:---:|:---:|:---:|
| [Galaxy S23 Ultra](TEST_RESULTS.md#s23-ultra-首次註冊-5g-sa) | `SM-S9180` / BRI | 16 / 8.0 | `S9180ZHS6EZA1` | `S9180ZCS6EZA1` | [✅ 是](https://www.qualcomm.com/smartphones/products/8-series/snapdragon-8-gen-2-mobile-platform) | ❌ 否 | ✅ 是 |
| [Galaxy S23+](TEST_RESULTS.md#s23-首次註冊-5g-sa) | `SM-S9160` / BRI | 16 / 8.0 | `S9160ZHS6EZA1` | `S9160ZCS6EZA1` | [✅ 是](https://www.qualcomm.com/smartphones/products/8-series/snapdragon-8-gen-2-mobile-platform) | ❌ 否 | ✅ 是 |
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

**唯讀檢查與備份**　`Check` 和 `Backup` 不限表列機型。主腳本透過製造商、型號及 SoC／硬體屬性辨識 Samsung 高通手機。未收錄的高通機型也可嘗試，實際能否取得 XML 取決於診斷介面與基頻讀取權限。無法確認平台或辨識到聯發科、Exynos 等其他平台時會停止。A32 5G 即使出現 `MI_02` 也不適用。

**套用與還原**　S23 Ultra 和 S23+ 的六份原廠政策逐位元組相同。只有上述兩組型號與 AP、CP 配對可以寫入，其他高通機型即使檔案完全相符也只能讀取。表格最後一欄的 `-` 表示原廠政策已允許 SA，無需修改。

原廠政策依修改前或唯讀取得的檔案判斷。政策允許時，實際註冊仍取決於電信商是否開放該機型、門號是否開通及當地 SA 涵蓋。

## 事前準備

**電腦**

- Windows，PowerShell 7.4 以上（`pwsh`）。
- Android Platform Tools 的 `adb.exe`、Samsung USB 驅動。
- 主腳本與同層的 `src/` 資料夾需放在一起。

**手機**

- 已授權 USB 偵錯，ADB 為一般 shell（不需 Root）。只查看行動數據註冊時，無須切換 USB 模式。
- 如需讀取、備份或修改政策，實測在 `*#0808#` 的 USB 選單選用 `DM + MODEM + ADB`。腳本不會替你切換 USB 模式。
- 電腦端需看得到 Samsung DiagSerd `MI_02` 的 COM 埠。

**只有寫入時才需要**

- 型號、CSC、AP、CP、Android、One UI 必須與上表 S23 Ultra 或 S23+ 的**同一列**完全相符。六份檔案必須齊全且全數符合寫入清單。
- Knox 為 0、Bootloader 已鎖定、Verified Boot 為 green。
- 沒有在通話中。
- **套用**要求 SIM 1 已載入，SIM 和目前網路代碼均為中華電信 `46692`，SIM 2 無卡（`LOADED,ABSENT`）。
- **S23+ 的停用第二槽例外**　若回報 `LOADED,UNKNOWN`，還須核對飛航模式已關閉、兩槽開關及訂閱資料，確認 SIM 2 已停用、SIM 1 為預設且使用中的數據卡並已在本地註冊。證據不全、兩張卡都啟用或切換訂閱時會停止套用。腳本不更改卡槽設定。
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

實機會先顯示預設數據卡的 PS/WWAN 註冊。若未開啟 DIAG，`Check` 會明示「未讀取 EFS」，`Backup` 則需要可用的 DIAG 介面。詳見[如何確認真的連上 SA](#如何確認真的連上-sa)。

**政策分類和檔案狀態分開顯示。** 例如 B 類的 `carrier_policy.xml` 可以辨識出台灣適用分支，但因不在 A 類寫入清單內，檔案狀態仍是 `Unknown`。未驗證雜湊的結構判讀僅供參考。`policies.xml` 的換卡刷新值另行解析。靜態判讀無法證明基頻正在使用哪個分支。

| 檔案狀態 | 意義 |
|---|---|
| `Stock` | 與支援寫入的 S23 Ultra / S23+ 原廠檔雜湊相同 |
| `Trial` | 與已驗證的修改版雜湊相同。是否連上 SA 需另看註冊結果 |
| `Unknown` | 檔案可讀，雜湊不在寫入清單。即使辨識出該機型的 SA 規則，仍只能檢查與備份 |
| `Missing` | 查無該檔案。其餘檔案仍可備份，不可套用或還原 |

例如 A52 5G 和 A42 5G 的樣本缺少 `pre.xml`，Z Flip3 5G 缺少 `disable_sa_ndds.xml`。無卡時若缺少 `carrier_policy.xml`，請在插入測試 SIM 並完成辨識後再次檢查。讀取遭拒、逾時、回應不完整或檔案在讀取途中消失，均會中止操作。

### 2. 預覽與套用

```powershell
# 只列出會改哪些位元組，不寫入
.\TWSamsung_5GSA.ps1 -Action Apply -WhatIf
```

```powershell
# 實際寫入，執行前會要求確認
.\TWSamsung_5GSA.ps1 -Action Apply
```

以上指令預設處理兩項。只改其中一項時，使用 `-Scope SA` 或 `-Scope Refresh`。腳本不會替你切換開發人員選項的 `SA mode`。S23+ 實測的操作順序與限制見[實測紀錄](TEST_RESULTS.md#s23-首次註冊-5g-sa)。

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
| `-Action` | `Check` | `Check`、`Backup`、`Apply`、`Restore`、`SimulateB`（僅離線） |
| `-Scope` | `Both` | `Both`、`SA`、`Refresh`，只影響 `Apply` / `Restore` |
| `-WhatIf` / `-Confirm` | | PowerShell 標準參數，預覽或控制確認提示 |
| `-Serial` | | 有多台 ADB 裝置時指定序號 |
| `-Adb` | `adb.exe` | `adb.exe` 不在 PATH 時傳入完整路徑 |
| `-Port` | 自動 | 指定 COM 埠，例如 `COM5`。仍會核對 USB 父裝置與介面 |
| `-InputDirectory` | | 使用本機政策資料夾，不連線手機（見[離線模式](#離線模式與測試)） |
| `-BackupRoot` | `.\backups` | 備份輸出位置 |

### 備份內容

`Backup` 及有實際變更的 `Apply` / `Restore` 會在 `backups/` 下建立獨立資料夾。`Check`、`-WhatIf`、無需變更或取消確認時，均不會建立備份。

```text
backups/
├─ 20261218-150433567-Backup-xxxxxxxx/
│  ├─ *.xml          本次取得的政策檔
│  └─ SHA256.csv     六個路徑的狀態、大小與雜湊，缺檔列為 Missing
└─ 20261218-150554018-Apply-xxxxxxxx/
   ├─ before/        寫入前的六份檔案
   ├─ plan.json      本次預定變更
   ├─ events.log     每項寫入的開始與驗證時間（僅實機）
   └─ after/         另開連線讀回的六份檔案（離線模式為計算結果）
```

`Backup` 僅保存六個路徑中取得的 XML，寫到電腦後逐位元組核對。缺檔不建立空白 XML，六份全缺時不建立備份。這份備份無法用來還原完整 EFS、NV 或個人資料。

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
4. 若出現 `Unknown` 或 `Missing`，先另做備份比對，**不要**拿其他韌體的檔案覆蓋。

## 離線模式與測試

`-InputDirectory` 指向政策資料夾（例如 `Backup` 的輸出或實機備份裡的 `before/`、`after/`），全程只在電腦上處理。離線 `Check` 和 `Backup` 接受部分檔案，`Apply` 和 `Restore` 仍需六份已驗證的 XML。有差異的 `Apply` / `Restore` 會產生新副本，來源檔案不變。加上 `-WhatIf` 僅預覽。

```powershell
.\TWSamsung_5GSA.ps1 -InputDirectory .\sample -Action Apply -WhatIf
```

```powershell
.\TWSamsung_5GSA.ps1 -InputDirectory .\sample -Action Apply
```

### B 類離線模擬

```powershell
.\TWSamsung_5GSA.ps1 -InputDirectory .\sample -Action SimulateB
```

限已核對的 B 類 `carrier_policy.xml`。模擬條件是 **SIM 與所在地的 MCC 都為 466**，而且原本會選用共用限制。只在記憶體中比較九組情境的 SA 頻段結果，不開啟 ADB 或診斷埠，也不產生可寫入的 XML。這項模擬不能證明實機接受新規則或能註冊 SA。

`CurrentSA` 和 `SimulatedSA` 分別表示原政策與假設加入台灣例外後的結果。空清單為 `none`，硬體頻段為 `hardware`，有列出指定頻段為 `subset`。外國卡在台、台灣卡在外地及其他對照情境應維持原值。

### 測試

以下四組測試使用合成資料，無須手機、實機備份或額外模組。分別驗證政策分支、高通與卡槽辨識、部分備份和註冊判讀。

```powershell
pwsh -NoProfile -File .\tests\PolicyRoutes.Tests.ps1
pwsh -NoProfile -File .\tests\Device.Tests.ps1
pwsh -NoProfile -File .\tests\ReadOnly.Tests.ps1
pwsh -NoProfile -File .\tests\Registration.Tests.ps1
```

有已知 B 類備份時，可執行 `pwsh -NoProfile -File .\tests\PolicyRoutes.Tests.ps1 -BDirectory .\sample`。測試會比對九組情境、原檔內容及寫入防護。

以下兩組測試需準備受支援韌體的六份原廠檔案，以及同版本套用兩項修改後的六份檔案。測試涵蓋 S23 Ultra 與 S23+ 的政策比對、分項及雙項還原、中斷處理與模擬 DIAG 封包。

```powershell
pwsh -NoProfile -File .\tests\Offline.Tests.ps1 -OriginalDirectory .\sample -TrialDirectory .\modified
pwsh -NoProfile -File .\tests\Transport.Tests.ps1 -OriginalDirectory .\sample -TrialDirectory .\modified
```

[12 組實機樣本的離線驗證結果](TEST_RESULTS.md#主腳本整合後的離線驗證)涵蓋四、五、六份檔案。發布的壓縮檔不含裝置 XML 或診斷紀錄。

## 如何確認真的連上 SA

執行預設 `Check` 時，腳本核對預設及使用中的數據訂閱，並從該卡的行動網路註冊判讀。若兩者不一致、無法對應卡槽或資料不足，會顯示「待確認」。

請針對**實際使用行動數據的那張 SIM** 核對以下兩項。5G 圖示、檔案顯示 `Trial` 或開發人員選項都不足以確認 SA。

- PS/WWAN 已註冊，狀態為 `HOME` 或 `ROAMING`。
- 同一筆註冊的接取技術（RAT）為 `NR`。

依 [Android 網路類型定義](https://developer.android.com/reference/android/telephony/TelephonyManager#NETWORK_TYPE_NR)，NSA 的數據制式仍會回報 LTE。[`NR_NSA` 顯示規則](https://developer.android.com/reference/android/telephony/TelephonyDisplayInfo#OVERRIDE_NETWORK_TYPE_NR_NSA) 也涵蓋具備雙連線能力的 LTE 網路，單憑這個值無法確認當下有 NR 副連線。

[S23+ 的 SA 註冊與 n78 主通道](TEST_RESULTS.md#s23-首次註冊-5g-sa) · [查看 S23 Ultra 同卡重插與重啟的讀回結果](TEST_RESULTS.md#s23-ultra-兩輪測試) · [了解換卡覆寫與 SA 註冊的關係](TEST_RESULTS.md#換卡覆寫與-sa-註冊)

## 專案結構

```text
TWSamsung_5GSA.ps1        主程式入口
src/Policy.ps1            雜湊清單、等長修改與 XML 驗證
src/PolicyRoutes.ps1      台灣政策分支判讀與 B 類離線模擬
src/Device.ps1            高通平台辨識、ADB 狀態、COM 埠配對與寫入前檢查
src/Registration.ps1      預設數據卡與 PS/WWAN 註冊判讀
src/SamsungPolicyPort.cs  DIAG 序列埠的 EFS 讀寫
tests/                    離線與模擬傳輸測試
TEST_RESULTS.md           各機型實測紀錄、換卡與重啟比對
```

## 參考來源

- [gsmboy.tsai 的 Facebook 貼文](https://www.facebook.com/gsmboy.tsai/posts/pfbid035LdkJm1sx7xUcpQ4uoExUbtk2P39ZdYDDt4snyakY363gA1t9sjBhNhXCmyqaWsTl)
- [Android 行動網路類型](https://developer.android.com/reference/android/telephony/TelephonyManager#NETWORK_TYPE_NR)與 [5G NSA 顯示規則](https://developer.android.com/reference/android/telephony/TelephonyDisplayInfo#OVERRIDE_NETWORK_TYPE_NR_NSA)
- [3GPP TS 27.007](https://www.etsi.org/deliver/etsi_ts/127000_127099/127007/18.06.00_60/ts_127007v180600p.pdf) 第 5.9 與 10.1.47 節，說明 `WS46` 與 `C5GREG` 查詢
