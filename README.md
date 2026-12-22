# TWSamsung_5GSA

讓台版 Samsung Galaxy 連上中華電信 **5G SA（獨立組網）** 的 Windows 工具。免 Root，也不必解鎖 Bootloader。

[摘要](#摘要) · [支援機型](#支援機型) · [政策說明](#政策說明) · [檢查與備份](#檢查與備份) · [啟用與還原](#啟用與還原) · [進階用法](#進階用法) · [常見問題](#常見問題) · [實測紀錄](TEST_RESULTS.md)

## 摘要

部分台版 Galaxy 的硬體支援 5G SA，但原廠基頻政策不允許在台灣使用。本工具會檢查手機上的政策檔，判斷是否受限，並可啟用或還原。

- **操作方式**　雙擊 `Start.cmd`，輸入數字選擇功能。缺少必要軟體時，經同意後自動安裝。
- **預設安全**　檢查與備份只讀取手機。啟用和還原都會先預覽，確認後才寫入。
- **實測成果**　截至 2026-12-22，7 款機型曾以中華電信（`46692`）[新版 SUCI 卡](https://www.cht.com.tw/home/consumer/mobservice/basic/950)接入 SA。

| 接入 SA 時的政策 | 機型 |
|---|---|
| 原廠政策，未修改 | S21 Ultra、S21+、S21、S20 FE |
| 修改 A 類政策 | S23 Ultra、S23+ |
| 修改 B 類政策 | S21 FE |

> [!WARNING]
> 上述修改使用舊版或專用工具完成。**目前版本的啟用與還原只通過離線及模擬測試，尚未在實機完整驗證。** 修改基頻政策可能中斷行動網路，請自行評估風險。

## 支援機型

下表為台版（CSC `BRI`）的測試版本。工具依手機上的政策檔判斷，不限於表中的韌體。

| 機型 | 型號 | Android / One UI | AP | 硬體支援 SA | 原廠政策允許在台連接 SA | 腳本可修改 SA | 成功接入 5G SA |
|---|---|---|---|:---:|:---:|:---:|:---:|
| [S23 Ultra](TEST_RESULTS.md#s23-ultra-首次註冊-5g-sa) | `SM-S9180` | 16 / 8.0 | `S9180ZHS6EZA1` | [✅ 是](https://www.qualcomm.com/smartphones/products/8-series/snapdragon-8-gen-2-mobile-platform) | ❌ 否 | ✅ A 類 | ✅ 是 |
| [S23+](TEST_RESULTS.md#s23-首次註冊-5g-sa) | `SM-S9160` | 16 / 8.0 | `S9160ZHS6EZA1` | [✅ 是](https://www.qualcomm.com/smartphones/products/8-series/snapdragon-8-gen-2-mobile-platform) | ❌ 否 | ✅ A 類 | ✅ 是 |
| S23 FE | `SM-S7110` | 16 / 8.5 | `S7110ZHS8GZG1` | [✅ 是](https://www.qualcomm.com/content/dam/qcomm-martech/dm-assets/documents/snapdragon-8-gen-1-mobile-platform-product-brief.pdf#page=2) | ❌ 否 | ✅ B 類（離線驗證） | ⏳ 待測 |
| [S21 Ultra](TEST_RESULTS.md#s21-ultra-首次確認-5g-sa) | `SM-G9980` | 15 / 7.0 | `G9980ZHSGHZB1` | [✅ 是](https://www.qualcomm.com/content/dam/qcomm-martech/dm-assets/documents/prod_brief_qcom_sd888_5g_1.pdf#page=2) | ✅ 是 | - | ✅ 是 |
| [S21+](TEST_RESULTS.md#s21-首次確認-5g-sa) | `SM-G9960` | 15 / 7.0 | `G9960ZHUBHYD9` | [✅ 是](https://www.qualcomm.com/content/dam/qcomm-martech/dm-assets/documents/prod_brief_qcom_sd888_5g_1.pdf#page=2) | ✅ 是 | - | ✅ 是 |
| [S21](TEST_RESULTS.md#s21-標準版接入-5g-sa) | `SM-G9910` | 15 / 7.0 | `G9910ZHSGHZB1` | [✅ 是](https://www.qualcomm.com/content/dam/qcomm-martech/dm-assets/documents/prod_brief_qcom_sd888_5g_1.pdf#page=2) | ✅ 是 | - | ✅ 是 |
| [S21 FE 5G](TEST_RESULTS.md#s21-fe-首次確認-5g-sa) | `SM-G9900` | 12 / 4.1 | `G9900ZHS3CVJ1` | [✅ 是](https://www.qualcomm.com/content/dam/qcomm-martech/dm-assets/documents/prod_brief_qcom_sd888_5g_1.pdf#page=2) | ❌ 否 | ✅ B 類 | ✅ 是 |
| [S20 FE 5G](TEST_RESULTS.md#s20-fe-5g-原廠-sa-註冊與數據回落) | `SM-G781B` | 13 / 5.1 | `G781BXXSIHYJ1` | [✅ 是](https://www.qualcomm.com/content/dam/qcomm-martech/dm-assets/documents/prod_brief_qcom_sd865_5g.pdf#page=2) | ✅ 是 | - | ✅ 是 |
| [Z Flip3 5G](TEST_RESULTS.md#z-flip3-5g-插卡複核) | `SM-F7110` | 13 / 5.1.1 | `F7110ZSS5FWK2` | [✅ 是](https://www.qualcomm.com/content/dam/qcomm-martech/dm-assets/documents/prod_brief_qcom_sd888_5g_1.pdf#page=2) | ❌ 否 | ✅ B 類（離線驗證） | 🟡 未觀察到 |
| [A52 5G](TEST_RESULTS.md#a-系列唯讀檢查) | `SM-A5260` | 14 / 6.1 | `A5260ZHSCGYC1` | [✅ 是](https://www.qualcomm.com/news/releases/2020/09/qualcomm-adds-new-5g-mobile-platform-snapdragon-7-series) | ❌ 否 | ✅ B 類（離線驗證） | 🟡 未觀察到 |
| [A42 5G](TEST_RESULTS.md#a-系列唯讀檢查) | `SM-A426B` | 12 / 4.1 | `A426BXXU3DVG3` | [✅ 是](https://www.qualcomm.com/news/releases/2020/09/qualcomm-adds-new-5g-mobile-platform-snapdragon-7-series) | ✅ 是 | - | 🟡 未觀察到 |
| [A32 5G](TEST_RESULTS.md#a-系列唯讀檢查) | `SM-A326BR` | 13 / 5.1 | `A326BRZHSECYB1` | [✅ 是](https://www.mediatek.com/zh-tw/press-room/mediatek-announces-dimensity-720-its-newest-5g-chip-for-premium-5g-experiences-on-mid-tier-smartphones) | ❓ 待確認 | ❌ 否 | 🟡 未觀察到 |

- **原廠政策**　✅ 允許，不必修改　❌ 受限，可用本工具修改　❓ 待確認
- **成功接入**　✅ 曾確認 SA　🟡 插卡後只見 LTE 或 NSA　⏳ 尚未插卡測試
- **離線驗證**　只用備份檔測試過，還沒有在實機修改。S23 FE 的樣本取自無卡狀態，插卡後須重新檢查。
- **S20 FE**　診斷介面為 `MI_03`，本工具只支援 `MI_02`，因此無法讀取政策檔。這款手機不必修改。
- **A32 5G**　聯發科機型，不適用本工具。

其他 Samsung 高通機型也可以嘗試檢查與備份。各機型的測試條件見[實測紀錄](TEST_RESULTS.md#各機型實測結果)。

## 政策說明

工具讀取 `carrier_policy.xml`，找出中華電信 SIM 在台灣（MCC `466`）適用的規則，再依結果分類。

| 分類 | 台灣適用的規則 | 機型 | 處理方式 |
|---|---|---|---|
| **A 類** | 台灣專用清單，SA 關閉 | S23 Ultra、S23+ | 可修改，影響範圍限於台灣 |
| **B 類** | 多地區共用清單，SA 關閉 | S23 FE、S21 FE、Z Flip3、A52 5G | 可修改，但會影響部分海外漫遊 |
| **C 類** | 已允許 SA | S21 Ultra、S21+、S21、S20 FE、A42 5G | 維持原廠，不必修改 |

### 修改內容

A、B 類都會修改兩個項目，也可以只處理其中一項。

| 項目 | 檔案與欄位 | 原廠 | 啟用後 | 作用 |
|---|---|---|---|---|
| **5G SA** | `carrier_policy.xml` 中 `nr5g_sa_bands` 的 `base` 屬性 | `none` | `hardware` | 允許使用硬體支援的 SA 頻段 |
| **換卡刷新** | `policies.xml` 中載入 `carrier_policy.xml` 的 `refresh_on_sim_change` 屬性 | `true` | `false` | 設定換卡時不重新載入電信商政策 |

A 類修改 `rf_bands_tw_no_SA`，B 類修改 `rf_bands_no_SA_roam`。修改前後的檔案長度相同，其他內容不變。

### 影響範圍

- **A 類**　所在地為台灣時生效，可能包含在台漫遊的外國 SIM。
- **B 類**　所有使用共用清單的地區都會受影響，包含部分海外漫遊。
- **換卡刷新**　套用於整份電信商政策，可能影響其他 SIM 與漫遊。只想啟用 SA 時，可選擇「只處理 5G SA」。
- **政策覆寫**　更換 SIM 或更新韌體後，修改仍可能被覆寫，詳見[換卡測試](TEST_RESULTS.md#換卡覆寫與-sa-註冊)。

## 檢查與備份

### 事前準備

1. 下載整個專案並解壓縮，保留所有檔案。
2. 在電腦安裝 [Samsung USB 驅動](https://developer.samsung.com/android-usb-driver)。
3. 在手機開啟 USB 偵錯，接上電腦後按「允許」。
4. 在手機撥號畫面輸入 `*#0808#`，選擇 `DM + MODEM + ADB`。只查網路註冊時可略過，但無法讀取政策檔。

### 操作選單

雙擊 `Start.cmd`。第一次使用時，若缺少 PowerShell 7.4 以上或 adb，輸入 `Y` 即可透過 winget 從官方來源安裝。

| 選項 | 功能 | 寫入手機 |
|:---:|---|:---:|
| `1` | 檢查網路註冊與政策 | 否 |
| `2` | 備份政策檔到 `backups` 資料夾 | 否 |
| `3` | 啟用 5G SA | 確認後寫入 |
| `4` | 還原原廠設定 | 確認後寫入 |
| `5` | 用備份檔離線預覽，不連接手機 | 否 |

同時連接多台手機時，選單會先詢問要操作哪一台。

### 如何確認真的連上 SA

執行選項 `1`，查看 `SIM` 開頭的註冊結果。

| 顯示內容 | 判讀 |
|---|---|
| `PS/WWAN HOME / NR` 或 `ROAMING / NR` | **已註冊 5G SA** |
| `PS/WWAN HOME / LTE` | 目前使用 LTE 或 NSA |

手機的 5G 圖示、`NR_NSA`，以及政策狀態 `Trial` 或 `hardware`，都不能證明已連上 SA。

## 啟用與還原

### 使用條件

| 項目 | 條件 |
|---|---|
| 手機 | 台版 Samsung 高通機型，屬於 A 或 B 類 |
| 系統狀態 | 未 Root、Bootloader 已鎖定、Knox 為 0、Verified Boot 為 `green` |
| SIM（僅啟用時） | SIM 1 為中華電信並已連上中華電信網路，SIM 2 無卡。S23+ 可接受已停用的第二槽 |
| 操作期間 | 未通話，不拔線、不換卡、不關機 |

不符合條件時，工具會停止並說明原因。

### 啟用步驟

1. 選擇 `3`，再選擇要處理的項目。一般選「兩項都處理」。
2. 核對預覽內容。若顯示「指定項目已符合目標狀態」，輸入 `N` 結束即可。
3. 輸入 `Y` 繼續。若預覽顯示 16 碼預覽碼，請照畫面輸入，再完成最後確認。
4. 出現「檔案已驗證」才代表寫入完成。
5. 在手機的「開發人員選項 → 5G network mode」選擇 `SA mode`。
6. 等待幾分鐘，執行選項 `1` 確認註冊結果。

工具會在寫入前自動備份到 `backups`，**請保留其中的 `before` 資料夾**。這份備份只包含政策檔，無法還原完整 EFS 或個人資料。

### 還原步驟

選擇 `4`，後續流程與啟用相同。啟用時若用過預覽碼，請選擇「有，選擇啟用前的備份」，並指定當時的 `before` 資料夾。還原不要求網路註冊。

### 操作中斷

保留 `backups`，重新接上手機並執行選項 `1`。確認目前狀態前，請勿重試，也不要用其他韌體的檔案覆蓋。

## 進階用法

`Start.cmd` 也能直接接受參數，不經過選單。在專案資料夾開啟 PowerShell，即可執行下列指令。

| 操作 | 指令 |
|---|---|
| 檢查 | `.\Start.cmd -Action Check` |
| 備份 | `.\Start.cmd -Action Backup` |
| 預覽啟用 | `.\Start.cmd -Action Apply -WhatIf` |
| 啟用 | `.\Start.cmd -Action Apply` |
| 預覽還原 | `.\Start.cmd -Action Restore -WhatIf` |
| 還原 | `.\Start.cmd -Action Restore` |

| 參數 | 用途 |
|---|---|
| `-Scope SA` | 只處理 5G SA |
| `-Scope Refresh` | 只處理換卡刷新 |
| `-Serial 序號` | 指定手機 |
| `-Adb 路徑` | 指定 adb 程式 |

省略 `-Scope` 時處理兩項。已在 PowerShell 7 中時，也可以直接執行 `.\TWSamsung_5GSA.ps1`，參數相同。

### 新 XML 組合

政策檔與已驗證版本不同時，工具會依 XML 結構尋找修改位置。遇到無法判讀的分支、重複節點、非 UTF-8 編碼或空間不足時會停止。

這類手機必須先預覽取得 16 碼預覽碼，再用相同參數執行。手機重新開機、政策檔變動或參數不同時，預覽碼會失效。

```powershell
# 啟用
.\Start.cmd -Action Apply -WhatIf
.\Start.cmd -Action Apply -PreviewId 預覽碼

# 還原，須指定啟用前的 before 資料夾
.\Start.cmd -Action Restore -OriginalDirectory 備份路徑 -WhatIf
.\Start.cmd -Action Restore -OriginalDirectory 備份路徑 -PreviewId 預覽碼
```

### 離線預覽

以下指令只讀取備份資料夾，不連接手機，也不修改來源檔。

```powershell
.\Start.cmd -InputDirectory 備份路徑 -Action Apply -WhatIf
.\Start.cmd -InputDirectory 備份路徑 -Action SimulateB   # 僅限 B 類，模擬九種地區與 SIM 組合
```

### 安全檢查

寫入前會核對裝置、韌體、開機狀態、SIM 與通話狀態，並比對兩份目標檔。每次寫入後立即讀回，最後重新連線逐位元組比對。實機寫入只涉及 `carrier_policy.xml` 與 `policies.xml`。

## 常見問題

| 狀況 | 處理方式 |
|---|---|
| 已啟用，仍未連上 SA | 確認已選 `SA mode`、門號已開通 SA，且[所在地有訊號](TEST_RESULTS.md#後續驗證方式)。剛開機或插卡後請稍候再查 |
| 要求確認 USB 偵錯授權 | 解鎖手機並按「允許」，確認 USB 線支援資料傳輸 |
| 未讀取 EFS，或無法配對診斷埠 | 重新選擇 `DM + MODEM + ADB`，確認已安裝 Samsung USB 驅動 |
| 找不到 `carrier_policy.xml` | 插入 SIM 後重新檢查 |
| 電腦沒有 winget | 依畫面上的網址安裝。也可將 `platform-tools` 資料夾放進專案 |

## 參考來源

- [gsmboy.tsai 的 Facebook 貼文](https://www.facebook.com/gsmboy.tsai/posts/pfbid035LdkJm1sx7xUcpQ4uoExUbtk2P39ZdYDDt4snyakY363gA1t9sjBhNhXCmyqaWsTl)
- [Android 行動網路類型](https://developer.android.com/reference/android/telephony/TelephonyManager#NETWORK_TYPE_NR)與 [5G NSA 顯示規則](https://developer.android.com/reference/android/telephony/TelephonyDisplayInfo#OVERRIDE_NETWORK_TYPE_NR_NSA)
- [3GPP TS 27.007](https://www.etsi.org/deliver/etsi_ts/127000_127099/127007/18.06.00_60/ts_127007v180600p.pdf) 第 5.9 與 10.1.47 節，說明 `WS46` 與 `C5GREG` 查詢
