# TWSamsung_5GSA

在台版 Samsung Galaxy 上，**免 Root、免解鎖 Bootloader，啟用受限制的 5G SA（獨立組網）**。預設唯讀，可先檢查網路註冊與基頻政策。

[支援機型](#支援機型) · [政策分類](#政策分類) · [檢查與備份](#檢查與備份) · [套用與還原](#套用與還原) · [實測紀錄](TEST_RESULTS.md)

截至 2026-12-22，已有 **7 款機型**使用中華電信（`46692`）[新版 SUCI 卡](https://www.cht.com.tw/home/consumer/mobservice/basic/950) 接入 SA。S21 Ultra、S21+、S21、[S20 FE](TEST_RESULTS.md#s20-fe-5g-原廠-sa-註冊與數據回落) 使用原廠政策。S23 Ultra、S23+ 以舊版工具修改 A 類台灣清單，兩款均選用 `SA mode`。[S21 FE](TEST_RESULTS.md#s21-fe-首次確認-5g-sa) 首次接入時只改 B 類 SA 清單，後來關閉換卡刷新，[重插 SIM 後兩項修改均保留並再次接入 SA](TEST_RESULTS.md#s21-fe-換卡刷新與重插-sim)。

> [!WARNING]
> **B 類的 `Apply` 現在也會預設關閉換卡刷新。** 若要保留原本的刷新設定，請指定 `-Scope SA`。B 類共用 SA 清單也會影響部分海外漫遊。

## 支援機型

下表記錄台版 Galaxy（CSC `BRI`）的測試版本。腳本依手機上的兩份 XML 判斷，機型和 AP 供查閱。硬體欄連到晶片規格，A、B 類的差異見[政策分類](#政策分類)。註冊結果見[各機型實測](TEST_RESULTS.md#各機型實測結果)。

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

- **原廠政策**　✅ 允許（C 類，`-` 表示無需修改）　❌ 限制（A 或 B 類）　❓ 待確認（A32 為聯發科機型，本工具不適用）。
- **接入紀錄**　✅ 曾確認 SA　🟡 插卡取樣只見 LTE 或 NSA　⏳ 尚無插卡取樣。S23 FE 的政策樣本來自無卡狀態，插卡後須重新核對。
- **S20 FE 5G**　原廠政策下曾多次註冊 SA，開啟和關閉行動數據時都曾回落 LTE。此機以 `MI_03` 唯讀檢查，現有主腳本只配對 `MI_02`，詳見[實測紀錄](TEST_RESULTS.md#s20-fe-5g-原廠-sa-註冊與數據回落)。

## 政策分類

腳本從 `carrier_policy.xml` 依條件順序判斷中華電信 SIM 在台灣（MCC `466`）適用的分支，再核對 `policies.xml` 中載入該檔的項目。A、B 類各改一份 SA 清單。C 類在台已允許 SA，維持原廠。

### A、B 類修改欄位對照

| 項目 | A 類 · 台灣專用 | B 類 · 跨區共用 |
|---|---|---|
| 適用機型 | S23 Ultra、S23+ | S23 FE、S21 FE、Z Flip3、A52 5G |
| `carrier_policy.xml` 目標清單 | `rf_bands_tw_no_SA` | `rf_bands_no_SA_roam` |
| `nr5g_sa_bands` 的 `base` | `none` → `hardware` | `none` → `hardware` |
| `policies.xml` 的 `refresh_on_sim_change` | `true` → `false` | `true` → `false` |
| SA 清單的影響範圍 | 所在地為台灣，可能包含在台漫遊的外國卡 | 所有使用共用清單的地區，包含部分海外漫遊 |

A、B 類預設都會處理上表兩項。換卡刷新只修改載入 `carrier_policy.xml` 的項目，關閉後可能影響其他 SIM 或漫遊。[換卡或更新仍可能覆寫政策](TEST_RESULTS.md#換卡覆寫與-sa-註冊)。

B 類四款都通過[離線及模擬傳輸測試](TEST_RESULTS.md#主腳本整合後的離線驗證)。A52 5G 的 Android 13 和 14 共用同一組目標檔，均可進入實機寫入流程。其中僅 S21 FE 已用專用工具在實機寫入兩項設定，並以主腳本檢查及預覽還原。

## 檢查與備份

1. 在 Windows 安裝 PowerShell 7.4 以上、Android Platform Tools 和 Samsung USB 驅動。手機開啟並授權 USB 偵錯。
2. 在專案資料夾開啟 PowerShell 7，保留同層的 `src/`。只查註冊時，直接執行第一行即可。
3. 要讀取或備份基頻政策，請在手機撥號輸入 `*#0808#`，選擇 `DM + MODEM + ADB`，確認 Windows 出現 Samsung DiagSerd `MI_02` 診斷埠。

```powershell
.\TWSamsung_5GSA.ps1                 # 唯讀檢查
.\TWSamsung_5GSA.ps1 -Action Backup  # 將可讀的政策存到 backups/
```

其他 Samsung 高通機型也可嘗試檢查與備份。多台手機請用 `-Serial` 指定。若無卡時找不到 `carrier_policy.xml`，請插卡後重查。

### 如何確認真的連上 SA

預設且正在使用的數據卡顯示 **`PS/WWAN HOME / NR` 或 `PS/WWAN ROAMING / NR`**，才代表已註冊 SA。5G 圖示、`NR_NSA` 或政策檔顯示 `Trial` 都不足以確認。若只連上 LTE 或 NSA，仍需確認門號已開通 SA、電信商支援及[當地涵蓋](TEST_RESULTS.md#後續驗證方式)。

## 套用與還原

- **裝置條件**　台版 Samsung Qualcomm 手機、一般 ADB Shell、Knox 回報 0、Bootloader 已鎖定、Verified Boot 為 `green`，且未通話。[機型、AP 與 CP](src/Device.ps1) 須在同次操作中保持一致。
- **套用**　SIM 1 與目前網路均為中華電信 `46692`，SIM 2 無卡。S23+ 可接受經核對已停用的第二槽。還原不要求網路註冊。
- **檔案核對**　實機只備份、核對及修補 [兩份目標檔](src/Policy.ps1)。每次寫入前後都比對兩檔，最後重新連線讀回。`Check` 與 `Backup` 仍查六個路徑。

> [!CAUTION]
> 修改基頻 EFS 可能中斷行動通訊。寫入期間請勿拔線、換卡或關機。`backups/` 只備份政策檔，無法還原完整 EFS 或個人資料。

請先加上 `-WhatIf` 預覽。[新 XML 組合](#新-xml-組合) 另需預覽碼和互動確認。**省略 `-Scope` 等同 `-Scope Both`**。套用時先啟用 SA，再關閉換卡刷新。還原時先恢復刷新，再還原 SA。

| 操作 | PowerShell 指令 |
|---|---|
| 預覽套用兩項 | `.\TWSamsung_5GSA.ps1 -Action Apply -WhatIf` |
| 套用兩項 | `.\TWSamsung_5GSA.ps1 -Action Apply` |
| 預覽還原兩項 | `.\TWSamsung_5GSA.ps1 -Action Restore -WhatIf` |
| 還原兩項 | `.\TWSamsung_5GSA.ps1 -Action Restore` |
| 只啟用 SA | `.\TWSamsung_5GSA.ps1 -Action Apply -Scope SA` |
| 只還原 SA | `.\TWSamsung_5GSA.ps1 -Action Restore -Scope SA` |
| 關閉換卡刷新，保留 SA | `.\TWSamsung_5GSA.ps1 -Action Apply -Scope Refresh` |
| 恢復換卡刷新，保留 SA | `.\TWSamsung_5GSA.ps1 -Action Restore -Scope Refresh` |

已符合目標的項目會略過。若先前只啟用 SA，執行 `Apply` 只會關閉換卡刷新。舊版已啟用 SA 的 S23 Ultra 和 S23+ 也無需重寫 SA，仍可還原。

腳本不切換開發人員選項的 `SA mode`。完成後重新執行唯讀檢查，確認[實際註冊](#如何確認真的連上-sa)。

**若操作中斷**，請保留 `backups/` 內的當次備份，重新執行唯讀檢查。遇到不符預期的內容或缺少目標檔時，請勿直接重試或用其他韌體檔案覆蓋。

### 新 XML 組合

已驗證的兩檔組合會沿用原本的修補位置。若檔案內容不同，腳本會依台灣分支找到唯一的 SA 節點和換卡刷新欄位，利用相鄰空白等長修補。無法判讀分支、節點重複、非 UTF-8 或空白不足時停止。

新組合寫入手機前，先執行上表的 `-WhatIf` 預覽，核對分支、欄位、偏移和檔案雜湊。保留相同參數，把 `-WhatIf` 換成 `-PreviewId` 和畫面上的 16 碼，再依提示確認。若裝置、開機階段、操作範圍或檔案已變動，請重新預覽。

```powershell
# 套用預覽完成後，輸入該次預覽碼
$code = Read-Host '套用預覽碼'
.\TWSamsung_5GSA.ps1 -Action Apply -PreviewId $code

# 日後還原時，填入該次套用前的 before 資料夾路徑，另取還原預覽碼
$before = Read-Host '原始備份資料夾'
.\TWSamsung_5GSA.ps1 -Action Restore -OriginalDirectory $before -WhatIf
$code = Read-Host '還原預覽碼'
.\TWSamsung_5GSA.ps1 -Action Restore -OriginalDirectory $before -PreviewId $code
```

**請保留套用前的 `before/`。** 還原新組合時，兩份檔案都須與原始備份相同，或可由該備份修補後逐位元組重現。原本已開放的設定會保留。

### 離線預覽

將 `.\sample` 換成備份資料夾。以下指令不連接手機，也不更動來源檔。

```powershell
.\TWSamsung_5GSA.ps1 -InputDirectory .\sample -Action Apply -WhatIf
.\TWSamsung_5GSA.ps1 -InputDirectory .\sample -Action SimulateB  # 僅 B 類，模擬九種情境
```

## 參考來源

- [gsmboy.tsai 的 Facebook 貼文](https://www.facebook.com/gsmboy.tsai/posts/pfbid035LdkJm1sx7xUcpQ4uoExUbtk2P39ZdYDDt4snyakY363gA1t9sjBhNhXCmyqaWsTl)
- [Android 行動網路類型](https://developer.android.com/reference/android/telephony/TelephonyManager#NETWORK_TYPE_NR)與 [5G NSA 顯示規則](https://developer.android.com/reference/android/telephony/TelephonyDisplayInfo#OVERRIDE_NETWORK_TYPE_NR_NSA)
- [3GPP TS 27.007](https://www.etsi.org/deliver/etsi_ts/127000_127099/127007/18.06.00_60/ts_127007v180600p.pdf) 第 5.9 與 10.1.47 節，說明 `WS46` 與 `C5GREG` 查詢
