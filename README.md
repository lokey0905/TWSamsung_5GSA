# TWSamsung_5GSA

讓台版 Samsung Galaxy 連上 **5G SA（獨立組網）** 的 Windows 工具。免 Root，也不必解鎖 Bootloader。

[摘要](#摘要) · [支援機型](#支援機型) · [政策說明](#政策說明) · [使用 Start.cmd](#使用-startcmd) · [啟用與還原](#啟用與還原) · [進階用法](#進階用法) · [常見問題](#常見問題) · [實測紀錄](TEST_RESULTS.md)

## 摘要

部分台版 Galaxy 的硬體支援 5G SA，但原廠基頻政策不允許在台灣使用。本工具會檢查手機上的政策檔，判斷是否受限，並可啟用或還原。

- **操作方式**　雙擊 `Start.cmd`，輸入數字選擇功能。缺少必要軟體時，經同意後自動安裝。
- **預設安全**　檢查與備份只讀取手機。使用選單啟用或還原時會先預覽，最後確認預設為「否」。
- **電信商**　啟用前會確認目前的 SIM 業者與中華電信適用相同的政策分支。專案使用中華電信（`46692`）[新版 SUCI 卡](https://www.cht.com.tw/home/consumer/mobservice/basic/950)實測，社群另有台灣大哥大（`46697`）的成功紀錄。
- **接入結果**　截至 2026-12-25，共 **14 款**有 SA 接入紀錄，包含專案實測 **9 款**和[社群回報 **5 款**](TEST_RESULTS.md#社群回報)。社群提供了 1 款的系統註冊紀錄與另 4 款的 App 截圖。

| 接入 SA 時的政策 | 專案實測的 9 款機型 |
|---|---|
| 原廠政策，未修改 | S21 Ultra、S21+、S21、S20 FE、A52s 5G |
| 修改 A 類政策 | S23 Ultra、S23+ |
| 修改 B 類政策 | S21 FE、A52 5G |

> [!WARNING]
> 修改基頻政策可能中斷行動網路。**還原僅通過離線與模擬測試。**
> 主腳本的實機寫入紀錄包括專案實測的 [A52 5G（Android 14）](TEST_RESULTS.md#a52-5g-修改-b-類政策後接入-sa) 和社群回報的 S25 Ultra、S20+。專案測試 S23 Ultra、S23+ 和 S21 FE 時使用舊版或專用工具。

## 支援機型

專案實測使用台版（CSC `BRI`）手機。標示 **社群回報** 的機型只列出回報者提供的資料，未提供的型號或版本以「—」表示。不同韌體或電信商請用選項 `1` 重新檢查。

| 機型 | 型號 | Android / One UI | AP | 硬體支援 SA | 原廠政策允許在台連接 SA | 腳本可修改 SA | 成功接入 5G SA |
|---|---|---|---|:---:|:---:|:---:|:---:|
| [S25 Ultra](TEST_RESULTS.md#s25-ultra-社群回報) **社群回報** | `SM-S9380` | 17 / 9.0 | `S9380ZHSFDZL1` | [✅ 是](https://docs.qualcomm.com/doc/87-83196-1/87-83196-1_REV_C_S_Snapdragon_8_Elite_Mobile_Platform_Product_Brief.pdf#page=3) | ❌ 否 | ✅ A 類 | ✅ 台灣大哥大（系統註冊） |
| [S25+](TEST_RESULTS.md#社群回報) **社群回報** | — | — / 9.0 | — | ✅ 是 | ❓ 待確認 | ❓ 待確認 | ✅ 台灣大哥大（App） |
| [S24 Ultra](TEST_RESULTS.md#社群回報) **社群回報** | — | — | — | ✅ 是 | ❓ 待確認 | ❓ 待確認 | ✅ 中華電信（App） |
| [S23 Ultra](TEST_RESULTS.md#s23-ultra-首次註冊-5g-sa) | `SM-S9180` | 16 / 8.0 | `S9180ZHS6EZA1` | [✅ 是](https://www.qualcomm.com/smartphones/products/8-series/snapdragon-8-gen-2-mobile-platform) | ❌ 否 | ✅ A 類 | ✅ 是 |
| [S23+](TEST_RESULTS.md#s23-首次註冊-5g-sa) | `SM-S9160` | 16 / 8.0 | `S9160ZHS6EZA1` | [✅ 是](https://www.qualcomm.com/smartphones/products/8-series/snapdragon-8-gen-2-mobile-platform) | ❌ 否 | ✅ A 類 | ✅ 是 |
| S23 FE | `SM-S7110` | 16 / 8.5 | `S7110ZHS8GZG1` | [✅ 是](https://www.qualcomm.com/content/dam/qcomm-martech/dm-assets/documents/snapdragon-8-gen-1-mobile-platform-product-brief.pdf#page=2) | ❌ 否 | ✅ B 類（離線驗證） | ⏳ 待測 |
| [S21 Ultra](TEST_RESULTS.md#s21-ultra-首次確認-5g-sa) | `SM-G9980` | 15 / 7.0 | `G9980ZHSGHZB1` | [✅ 是](https://www.qualcomm.com/content/dam/qcomm-martech/dm-assets/documents/prod_brief_qcom_sd888_5g_1.pdf#page=2) | ✅ 是 | - | ✅ 是 |
| [S21+](TEST_RESULTS.md#s21-首次確認-5g-sa) | `SM-G9960` | 15 / 7.0 | `G9960ZHUBHYD9` | [✅ 是](https://www.qualcomm.com/content/dam/qcomm-martech/dm-assets/documents/prod_brief_qcom_sd888_5g_1.pdf#page=2) | ✅ 是 | - | ✅ 是 |
| [S21](TEST_RESULTS.md#s21-標準版接入-5g-sa) | `SM-G9910` | 15 / 7.0 | `G9910ZHSGHZB1` | [✅ 是](https://www.qualcomm.com/content/dam/qcomm-martech/dm-assets/documents/prod_brief_qcom_sd888_5g_1.pdf#page=2) | ✅ 是 | - | ✅ 是 |
| [S21 FE 5G](TEST_RESULTS.md#s21-fe-首次確認-5g-sa) | `SM-G9900` | 12 / 4.1 | `G9900ZHS3CVJ1` | [✅ 是](https://www.qualcomm.com/content/dam/qcomm-martech/dm-assets/documents/prod_brief_qcom_sd888_5g_1.pdf#page=2) | ❌ 否 | ✅ B 類 | ✅ 是 |
| [S20+ 5G](TEST_RESULTS.md#s20-5g-社群回報) **社群回報** | `SM-G9860` | 13 / 5.1 | `G9860ZHSCHYA1` | [✅ 是](https://www.qualcomm.com/content/dam/qcomm-martech/dm-assets/documents/prod_brief_qcom_sd865_5g.pdf#page=2) | ❌ 否 | ✅ B 類 | ✅ 中華電信（App） |
| [S20 FE 5G](TEST_RESULTS.md#s20-fe-5g-原廠-sa-註冊與數據回落) | `SM-G781B` | 13 / 5.1 | `G781BXXSIHYJ1` | [✅ 是](https://www.qualcomm.com/content/dam/qcomm-martech/dm-assets/documents/prod_brief_qcom_sd865_5g.pdf#page=2) | ✅ 是 | - | ✅ 是 |
| [Z Fold7](TEST_RESULTS.md#社群回報) **社群回報** | `SM-F9660` | — | — | ✅ 是 | ❓ 待確認 | ❓ 待確認 | ✅ 中華電信（App） |
| [Z Flip3 5G](TEST_RESULTS.md#z-flip3-5g-插卡複核) | `SM-F7110` | 13 / 5.1.1 | `F7110ZSS5FWK2` | [✅ 是](https://www.qualcomm.com/content/dam/qcomm-martech/dm-assets/documents/prod_brief_qcom_sd888_5g_1.pdf#page=2) | ❌ 否 | ✅ B 類（離線驗證） | 🟡 未觀察到 |
| [A52s 5G](TEST_RESULTS.md#a52s-5g-原廠接入-sa) | `SM-A528B` | 14 / 6.1 | `A528BZTSBGYI3` | [✅ 是](https://www.qualcomm.com/content/dam/qcomm-martech/dm-assets/documents/Snapdragon-778G-5G-Product-Brief.pdf#page=2) | ✅ 是 | - | ✅ 是 |
| [A52 5G](TEST_RESULTS.md#a52-5g-修改-b-類政策後接入-sa) | `SM-A5260` | 14 / 6.1 | `A5260ZHSCGYC1` | [✅ 是](https://www.qualcomm.com/news/releases/2020/09/qualcomm-adds-new-5g-mobile-platform-snapdragon-7-series) | ❌ 否 | ✅ B 類 | ✅ 是 |
| [A42 5G](TEST_RESULTS.md#a-系列唯讀檢查) | `SM-A426B` | 12 / 4.1 | `A426BXXU3DVG3` | [✅ 是](https://www.qualcomm.com/news/releases/2020/09/qualcomm-adds-new-5g-mobile-platform-snapdragon-7-series) | ✅ 是 | - | 🟡 未觀察到 |
| [A32 5G](TEST_RESULTS.md#a-系列唯讀檢查) | `SM-A326BR` | 13 / 5.1 | `A326BRZHSECYB1` | [✅ 是](https://www.mediatek.com/zh-tw/press-room/mediatek-announces-dimensity-720-its-newest-5g-chip-for-premium-5g-experiences-on-mid-tier-smartphones) | ❓ 待確認 | ❌ 否 | 🟡 未觀察到 |

- **硬體支援**　有連結者依晶片廠規格判斷。S25+、S24 Ultra 和 Z Fold7 依[社群提供的 SA 截圖](TEST_RESULTS.md#社群回報)列出，僅代表回報的裝置。
- **原廠政策**　✅ 允許，不必修改　❌ 受限　❓ 待確認。僅憑 App 截圖無法判定原廠政策或腳本能否修改。
- **成功接入**　✅ 曾觀察到 SA　🟡 插卡後只見 LTE 或 NSA　⏳ 尚未插卡測試。標示「App」的回報未提供接入當下的 `PS/WWAN` 註冊紀錄。
- **離線驗證**　只用備份檔測試過，還沒有在實機修改。S23 FE 的樣本取自無卡狀態，插卡後須重新檢查。
- **S20 FE 5G**　支援表列出 Android 13 的實測版本。檢查與備份會自動選用同機的 `MI_03`。原廠實測已註冊 SA，單靠這版 XML 仍需知道基頻群組才能判斷。
- **A32 5G**　聯發科機型，不適用本工具。

其他 Samsung 高通機型也可以嘗試檢查與備份。各機型的測試條件見[實測紀錄](TEST_RESULTS.md#各機型實測結果)。

## 政策說明

工具讀取 `carrier_policy.xml`，找出台灣電信商的 SIM 在台灣（MCC `466`）適用的規則，再依結果分類。

| 分類 | 台灣適用的規則 | 機型 | 處理方式 |
|---|---|---|---|
| **A 類** | 台灣專用清單，SA 關閉 | S25 Ultra（社群回報）、S23 Ultra、S23+ | 修改影響範圍限於台灣 |
| **B 類** | 多地區共用清單，SA 關閉 | S23 FE、S21 FE、S20+（社群回報）、Z Flip3、A52 5G | 修改會影響部分海外漫遊 |
| **C 類** | 已允許 SA | S21 Ultra、S21+、S21、S20 FE、A52s 5G、A42 5G | 維持原廠，不必修改 |

檢查時，`carrier_policy.xml` 顯示 `Allowed` 代表台灣適用的分支允許 SA（C 類），實際連線仍須看[註冊結果](#如何確認真的連上-sa)。例如 [A52s 5G](TEST_RESULTS.md#a52s-5g-原廠接入-sa) 適用第 2 個分支，無需套用 A52 5G 的 B 類修改。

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

## 使用 Start.cmd

依「準備 → 檢查 → 備份 → 啟用 → 確認」的順序操作。檢查結果若是 C 類或已註冊 5G SA，做到檢查就好，不必啟用。

### 準備電腦與手機

1. 下載整個專案並解壓縮，保留所有檔案。
2. 在電腦安裝 [Samsung USB 驅動](https://developer.samsung.com/android-usb-driver)。
3. 在手機的「設定 → 開發人員選項」開啟「USB 偵錯」，接上電腦後按「允許」。
   - 若開關呈灰色，先到「設定 → 安全性與隱私權」暫時關閉[自動封鎖程式](https://www.samsung.com/tw/support/mobile-devices/protect-your-galaxy-device-with-the-new-auto-blocker-feature/)（圖 1），再回來開啟。
4. 在手機撥號畫面輸入 `*#0808#`，記下原本的 USB 模式，改選 **`DM + MODEM + ADB`**，再按左下角的 `OK`（圖 2）。
   - 清單中有多個相似選項，請認明 `DM` 開頭、`+ ADB` 結尾。
   - 只想查 SA 註冊時可略過這一步，但無法讀取政策檔。

| 圖 1　關閉自動封鎖程式 | 圖 2　選擇 `DM + MODEM + ADB` |
|:---:|:---:|
| <img src="https://raw.githubusercontent.com/lokey0905/TWSamsung_5GSA/main/docs/images/auto-blocker-marked.png" width="260" alt="安全性與隱私權頁面下方的自動封鎖程式開關已關閉"> | <img src="https://raw.githubusercontent.com/lokey0905/TWSamsung_5GSA/main/docs/images/usb-settings-marked.png" width="260" alt="USBSettings 清單下方已選取 DM + MODEM + ADB，左下角有 OK 按鈕"> |

### 開啟選單

雙擊 `Start.cmd`。程式會先檢查電腦上的軟體，再顯示選單。

- **`[OK]`**　已安裝。
- **`[缺少]`**　缺少 PowerShell 7.4 以上或 adb。輸入 `Y` 即可透過 winget 從官方來源安裝。
- **`[提醒]`**　未偵測到 Samsung USB 驅動，請依準備步驟安裝。

| 選項 | 功能 | 寫入手機 |
|:---:|---|:---:|
| `1` | [檢查手機](#檢查手機選項-1) | 否 |
| `2` | [備份政策檔到電腦](#備份政策檔選項-2) | 否 |
| `3` | [啟用 5G SA](#啟用-5g-sa選項-3) | 確認後寫入 |
| `4` | [還原原廠政策](#還原原廠政策選項-4) | 確認後寫入 |
| `5` | [從備份還原設定](#從備份還原設定選項-5) | 確認後寫入 |
| `6` | [離線預覽備份](#離線預覽備份選項-6) | 否 |
| `0` | 離開。在子選單中則是返回 | 否 |

執行選項 `1`～`5` 時，若只有一支已授權的手機在線，選單會自動選取。有多支時，請從清單選擇。選單會固定使用該手機的 ADB 序號，直到本次操作結束。

若 `adb devices` 執行失敗、找不到已授權的手機或所選手機離線，工具會停止本次操作，不會自動改用另一支。排解方式見[常見問題](#常見問題)。

### 檢查手機（選項 1）

先看「即時註冊」，再看「頻段政策」。

| 畫面顯示 | 意思 | 下一步 |
|---|---|---|
| 即時註冊：已註冊 5G SA | 已經連上 SA | 不必啟用 |
| 頻段政策：受限（A 類或 B 類） | 模擬的政策分支關閉了 SA | 確認符合[使用條件](#使用條件)，再[備份](#備份政策檔選項-2)與[啟用](#啟用-5g-sa選項-3) |
| 頻段政策：已允許 SA（A 類或 B 類） | 模擬的政策分支已開放 SA 頻段 | 不必重複啟用，直接[確認連線](#如何確認真的連上-sa) |
| 頻段政策：已允許 SA（C 類，無需修改） | 原廠政策沒有限制 | 不必啟用，直接[確認連線](#如何確認真的連上-sa) |
| 未讀取 EFS | USB 模式不含診斷介面 | 依[圖 2](#準備電腦與手機) 重選 USB 模式 |

「頻段政策」模擬 SIM 在台灣適用的規則。摘要、檔案表格與備份清單 `SHA256.csv` 都依畫面列出的 SIM 業者碼判讀。離線檢查或無法辨識唯一一張台灣 SIM 時，改用中華電信（`466-92`）模擬。各類別的差異見[政策說明](#政策說明)。

檔案表格中的 `Stock` 和 `Trial` 分別代表符合已知原廠檔和修改檔。`Parsed` 代表從其他版本的 XML 讀出設定，仍須核對能否啟用。`carrier_policy.xml` 的 `Value` 為 `none` 時限制 SA，`hardware` 時允許硬體支援的 SA 頻段。實際連線請看「即時註冊」。

「已讀檔案」為 4 / 6 或 5 / 6 份時，只要缺少的都是輔助檔，就不影響兩份目標檔的比對。「符合已知樣本」只代表檔案內容相符，實機操作仍須符合[使用條件](#使用條件)。

### 備份政策檔（選項 2）

備份提示只顯示相對路徑。手動備份預設存放在專案資料夾下的 `backups\日期時間-Backup-代碼`。請保留整個資料夾，包含政策 XML、核對檔案用的 `SHA256.csv` 和備份資訊 `backup.json`。這份備份只能用來還原兩項政策設定，無法復原完整 EFS 或個人資料。

備份清單列出日期、機型、韌體（AP／CP）、政策類別、SA 和換卡刷新狀態。舊備份缺少的欄位會顯示「未知」，缺少備份時間時採用資料夾時間。每頁列出 8 份，可按 `N`、`P` 翻頁，或選 `9` 自行輸入路徑。

### 離線預覽備份（選項 6）

選擇備份後，可以檢查政策內容、預覽啟用或還原，也可以模擬 B 類修改對各地區的影響。全程不連接手機、不修改備份，也無法查詢即時註冊。

## 啟用與還原

### 使用條件

| 項目 | 條件 |
|---|---|
| 手機 | 台版 Samsung 高通機型，屬於 A 或 B 類 |
| 系統狀態 | 未 Root、Bootloader 已鎖定、Knox 為 0、Verified Boot 為 `green` |
| SIM（啟用時） | 只啟用一張台灣 SIM，並連上台灣行動網路。已註冊 LTE 即可，無須先連上 5G 或開啟行動數據 |
| 操作期間 | 未通話，不拔線、不換卡、不關機 |

建議使用卡槽 1。專案以中華電信實測，[S25 Ultra 社群回報](TEST_RESULTS.md#s25-ultra-社群回報)也確認台灣大哥大在卡槽 1 註冊 SA。工具允許單獨使用卡槽 2，此時卡槽 1 須留空，接入效果仍待實機驗證。

| 啟用前的檢查結果 | 一般單卡 | 第二槽停用 |
|---|:---:|:---:|
| 同槽 `PS/WWAN HOME`，包含 SIM 業者與連線的台灣網路不同 | ✅ 允許 | ✅ 允許 |
| 台灣境內 `ROAMING` | ✅ 允許 | ❌ 停止 |
| 已讀到台灣網路代碼，但訂閱欄位不全或無法解析註冊狀態 | ⚠️ 警告 | ❌ 停止 |
| 僅限緊急通話、註冊遭拒或明確未註冊 | ❌ 停止 | ❌ 停止 |
| SIM 業者碼與同槽訂閱資料矛盾，或數據卡對應不一致 | ❌ 停止 | ❌ 停止 |
| 無卡、雙卡同時啟用、外國 SIM 或未確認連上台灣網路 | ❌ 停止 | ❌ 停止 |
| 無法確認目前的 SIM 業者與中華電信適用相同的政策分支 | ❌ 停止 | ❌ 停止 |

「警告」表示其他檢查通過後可繼續，請先確認手機已連上網路。若顯示 `LOADED,UNKNOWN`，工具還要確認第二槽已停用，且第一槽是預設及使用中的數據卡。若系統未列出第二槽資料，請檢查實體 SIM 和 eSIM 狀態，待手機完成辨識再試。`UNKNOWN` 無法判定第二槽是否有卡。

選項 `3` 和會**開啟 SA 或關閉換卡刷新**的選項 `5` 適用上表。檢查、備份、還原原廠政策，以及只撤銷變更的備份還原，都不要求單卡或網路註冊。

### 預覽與確認

選項 `3`、`4`、`5` 都會先預覽。**預覽不會修改手機，也不會建立備份。** 請在預覽最後核對裝置型號、修改項目，以及 SA 政策和換卡刷新的目前值與目標值。

從備份還原設定（選項 `5`）、處理[新 XML 組合](#新-xml-組合)或透過 [`MI_03` 診斷介面](#診斷介面與換埠條件)寫入時，才需要預覽碼。

| 預覽結果 | 下一步 |
|---|---|
| 顯示黃底黑字的 **16 碼預覽碼** | 直接輸入預覽碼，按 Enter 送出。輸錯可當場重輸，留空按 Enter 取消 |
| 無需預覽碼 | 輸入 `Y` 繼續，輸入 `N` 或直接按 Enter 取消 |
| 指定項目已符合目標狀態 | 自動返回選單，無須輸入 |
| 預覽未通過 | 工具會停止，請依提示排除問題後重新預覽 |

即使無需輸入預覽碼，選單也會在最後確認前自動核對裝置、韌體、開機狀態、SIM 資訊、COM 埠、診斷介面、修改項目和兩份政策檔。若與預覽不符，工具會停止操作，請重新預覽。

**最後確認預設為「否」。** 直接按 Enter 會取消。只有輸入 `Y` 確認寫入後，工具才會先自動備份再修改手機。寫入期間請勿拔線、換卡或關機。

若預覽碼失效、手機重開機、重接 USB、更換 SIM 或改用其他備份，請重新預覽。同一家電信商的不同 SIM 可能回報相同資訊，工具未必能辨識每次換卡。

### 啟用 5G SA（選項 3）

1. 選擇要處理的項目，一般選「兩項都處理」。各項目的作用見[修改內容](#修改內容)。
2. 依[預覽與確認](#預覽與確認)核對變更並確認寫入。
3. 看到「檔案已驗證」才代表寫入完成。接著[確認是否連上 SA](#如何確認真的連上-sa)。

**請保留啟用前的備份** `backups\日期時間-Apply-代碼\before`，還原時可能會用到。

### 如何確認真的連上 SA

等待幾分鐘，再執行選項 `1` 查看「即時註冊」。剛開機或插卡後可能先顯示 LTE，稍候再查即可，不必重新寫入。

| 顯示內容 | 判讀 |
|---|---|
| `PS/WWAN HOME / NR` 或 `ROAMING / NR` | **已註冊 5G SA** |
| `PS/WWAN HOME / LTE` | 目前使用 LTE 或 NSA |
| `PS/WWAN DENIED` | 行動數據註冊遭拒，請先確認門號與網路服務 |
| `PS/WWAN EMERGENCY` | 目前僅限緊急通話，請待行動網路正常註冊後再啟用 |
| 行動數據註冊待確認 | 暫時無法判讀預設數據卡或註冊狀態，請稍候再查 |

手機的 5G 圖示、`NR_NSA`，以及政策狀態 `Trial` 或 `hardware`，都不能證明已連上 SA。

#### 切換 SA mode

啟用完成後，畫面會建議選擇 `SA mode`。是否必要尚未驗證，可以先等幾分鐘，仍未連上 SA 再切換。

1. 開啟「設定 → 開發人員選項 → 5G network mode」，先記下原本的設定。部分手機可能沒有這個選項。
2. 選擇 `SA mode`（圖 3），將 5G 限制為 SA。手機仍可能回落到 4G／4G+。
3. 稍候再執行選項 `1`。測試後可切回原本的設定。

| 圖 3　選擇 `SA mode` |
|:---:|
| <img src="https://raw.githubusercontent.com/lokey0905/TWSamsung_5GSA/main/docs/images/sa-mode-marked.png" width="260" alt="開發人員選項的 5G network mode 選單，已選取中間的 SA mode"> |

#### 用愛蓁電信查看頻段

確認註冊不必安裝第三方 App。想查看頻段和頻寬時，可開啟[愛蓁電信 App](https://aizhen-93.github.io/Telecom/SpectrumInfo466_v1/Topics/azt_app.html) 的「基地台」頁面，並參考[作者的 YouTube 介紹影片](https://youtu.be/QWAfxK8u1e4)。

1. 選擇行動數據使用的 SIM。
2. 確認電信商名稱下方顯示 `NR SA`。
3. 在「NR頻段連接組合」查看「頻段」與「頻寬」。

| 圖 4　n78（畫面顯示 `N78`） | 圖 5　n1（畫面顯示 `N01`） |
|:---:|:---:|
| <img src="https://raw.githubusercontent.com/lokey0905/TWSamsung_5GSA/main/docs/images/aizhen-n78-marked.png" width="260" alt="愛蓁電信顯示中華電信 NR SA，頻段 N78，推估頻寬 90 MHz"> | <img src="https://raw.githubusercontent.com/lokey0905/TWSamsung_5GSA/main/docs/images/aizhen-n1-marked.png" width="260" alt="愛蓁電信顯示中華電信 NR SA，頻段 N01，推估頻寬 20 MHz"> |
| 3500 MHz（TDD），推估頻寬 90 MHz | 2100 MHz，推估頻寬 20 MHz |

圖 4、圖 5 是中華電信在兩個不同時間的畫面。依[愛蓁電信常見問題](https://aizhen-93.github.io/Telecom/SpectrumInfo466_v1/Topics/azt_app.html)的說明，頻寬欄的 `90*` 和 `20*` 帶有星號，表示 App 根據其他資料推估頻寬。

部分 Samsung 手機可能無法在 App 顯示完整的 5G NSA 頻段。若 App 顯示 4G、手機「SIM 卡狀態」顯示 NSA，請在同一時間用選項 `1` 核對同一張 SIM 的即時註冊。`HOME / LTE` 只能確認當下未註冊 SA，仍可能使用 NSA。

### 還原原廠政策（選項 4）

若要撤銷修改，選擇 `4`，再選兩項或單一項目。此功能依中華電信（`466-92`）基準分支核對政策，不要求網路註冊，仍須開啟 `DM + MODEM + ADB`。

1. 已知組合可選 `1`，由工具依內建規則恢復原廠值。新 XML 組合請選 `2`，指定首次啟用前仍為原廠設定的 `before` 資料夾。
2. 依[預覽與確認](#預覽與確認)核對變更並確認寫入。指定的備份若已啟用某一項，工具不會從原廠狀態重新啟用那一項。

### 從備份還原設定（選項 5）

若要回到某次備份的狀態，選 `5`。例如想恢復先前的 SA 設定、保留目前的換卡刷新，可選「只處理 5G SA」，再指定當時的 `after`。

1. 選擇要還原的項目，再選同一支手機、同一版韌體的備份。`Backup` 是手動備份，`before` 和 `after` 分別是寫入前、驗證後的狀態。
2. 核對目前值和目標值。若任一項會開啟 SA 或關閉換卡刷新，須符合[啟用條件](#使用條件)。
3. 要寫入時，依[預覽與確認](#預覽與確認)輸入 **16 碼預覽碼**，再做最後確認。程式會先另存目前狀態到新的 `before`。原本選取的備份不會被覆蓋。

工具會核對備份清單、可用的機型和韌體資訊，以及兩份政策的相容性。即使只還原一項，另一份政策也必須相容。舊備份若缺少 `SHA256.csv`，選項 `5` 只接受兩份檔案都符合內建雜湊的已知組合。舊版 S23 備份可還原相同設定，啟用時採用現行縮排。輔助檔不會寫入手機。

### 完成後恢復手機設定

全部操作完成後，再次輸入 `*#0808#` 切回原本的 USB 模式。若先前關閉了自動封鎖程式，也請重新開啟。

### 操作中斷

- **兩份檔案寫入之間斷訊**　啟用時若暫時找不到網路，程式每隔 2 秒重查一次，最多兩次。仍無法確認時停止下一份寫入。若已確認僅限緊急通話或註冊遭拒，會立即停止。
- **全部寫完後斷訊**　網路異常會顯示警告。裝置和 SIM 核對通過後，程式會重新連線讀回檔案，比對成功才保存 `after`。看到「檔案已驗證」後只要稍候再查註冊，無須重新寫入。
- **未完成驗證**　可能只有部分設定生效。保留整個 `backups`，重新接上手機並執行選項 `1`。確認目前狀態前，請勿直接重試或用其他韌體的檔案覆蓋。

## 進階用法

`Start.cmd` 也能直接接受參數，不經過選單。在專案資料夾開啟 PowerShell，即可執行下列指令。

| 操作 | 指令 |
|---|---|
| 檢查 | `.\Start.cmd -Action Check` |
| 備份 | `.\Start.cmd -Action Backup` |
| 預覽啟用 | `.\Start.cmd -Action Apply -WhatIf` |
| 啟用 | `.\Start.cmd -Action Apply` |
| 預覽還原原廠政策 | `.\Start.cmd -Action Restore -WhatIf` |
| 還原原廠政策 | `.\Start.cmd -Action Restore` |
| 預覽從備份還原 | `.\Start.cmd -Action RestoreBackup -BackupDirectory "備份路徑" -WhatIf` |
| 從備份還原設定 | `.\Start.cmd -Action RestoreBackup -BackupDirectory "備份路徑" -PreviewId 預覽碼` |

| 參數 | 用途 |
|---|---|
| `-Scope SA` | 只處理 5G SA |
| `-Scope Refresh` | 只處理換卡刷新 |
| `-PreviewId 預覽碼` | 指定本次手機預覽取得的 16 碼 |
| `-Serial 序號` | 指定手機 |
| `-Port COM編號` | 只使用指定的診斷埠，仍須確認屬於同一支手機的 `MI_02` 或 `MI_03`，不會自動換埠 |
| `-Adb 路徑` | 指定 adb 程式 |

省略 `-Scope` 時處理兩項。已在 PowerShell 7 中時，也可以直接執行 `.\TWSamsung_5GSA.ps1`，參數相同。

直接使用命令列時，無需預覽碼的操作不會自動比對上次的預覽結果。建議在預覽與寫入時都用 `-Serial` 指定同一支手機。

使用 `-WhatIf` 預覽時，若畫面顯示預覽碼，請將 `-WhatIf` 換成 `-PreviewId 預覽碼`，其餘參數保持相同，再執行一次。`RestoreBackup` 寫入手機一律需要預覽碼。其他需要預覽碼或重新預覽的情況見[預覽與確認](#預覽與確認)。

### 診斷介面與換埠條件

自動配對時先以唯讀方式連線 `MI_02`。只有在初次 EFS 交握收到 `Hello 0x13` 時，才會嘗試同一支手機上唯一的 `MI_03`。台版 S20 FE 5G 執行檢查或備份時直接使用 `MI_03`。若手動指定 `-Port`，只核對指定埠。

啟用或還原時，寫入與最後讀回驗證都使用最初讀取成功的 COM 埠和介面。配對改變就停止，不會換埠重試寫入。**透過 `MI_03` 寫入一律須先取得 16 碼預覽碼**，預覽碼會核對 COM 埠及介面。

[S20+ 社群回報](TEST_RESULTS.md#s20-5g-社群回報)已透過 `MI_03` 寫入 SA 政策並讀回驗證。S20 FE 目前僅驗證讀取，兩款均未實機驗證還原。

### 新 XML 組合

政策檔與已驗證版本不同時，工具會依 XML 結構尋找修改位置。遇到無法判讀的分支、重複節點、非 UTF-8 編碼或空間不足時會停止。

啟用時也會核對卡槽與可讀取的訂閱識別碼。下列指令中的「預覽碼」請換成前一步取得的 16 碼。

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
.\Start.cmd -InputDirectory "目前的副本" -Action RestoreBackup -BackupDirectory "要還原的備份" -WhatIf
.\Start.cmd -InputDirectory 備份路徑 -Action SimulateB   # 僅限 B 類，模擬九種地區與 SIM 組合
```

### 安全檢查

每份檔案寫入前都會核對裝置、韌體、開機狀態、SIM 與通話狀態，並比對兩份目標檔。啟用時還會重查同槽的數據註冊。每次寫入後立即讀回，最後重新連線逐位元組比對。實機寫入只涉及 `carrier_policy.xml` 與 `policies.xml`。

`backup.json` 記錄時間、機型、AP、CP、政策類別、兩項設定及檔案雜湊，不記錄門號、IMEI、IMSI、裝置序號或訂閱識別碼。請自行保管原始政策檔，避免公開整個備份資料夾。

分享截圖或終端機紀錄前，請遮住**預覽碼**、門號、裝置序號，以及路徑中可能出現的 Windows 帳號等個人資訊。

## 常見問題

| 狀況 | 處理方式 |
|---|---|
| 已啟用，仍未連上 SA | 確認門號已開通 SA，且[所在地有 SA 涵蓋](TEST_RESULTS.md#後續驗證方式)。剛開機或插卡後請稍候再查，也可試用 [`SA mode`](#切換-sa-mode) |
| USB 偵錯無法開啟 | 檢查[自動封鎖程式](#準備電腦與手機)是否已開啟（圖 1） |
| `adb devices` 執行失敗 | 確認 adb 可正常執行，重接 USB 後再執行選項 `1` 檢查連線 |
| 找不到已授權的手機或手機離線 | 使用支援資料傳輸的 USB 線重新連接，解鎖手機並允許 USB 偵錯。若要啟用或還原，請重新預覽 |
| 未讀取 EFS，或無法配對診斷埠 | 確認已安裝 Samsung USB 驅動，依[圖 2](#準備電腦與手機) 選擇 `DM + MODEM + ADB` 並按 `OK`，等電腦重新辨識手機後再執行選項 `1` |
| `Hello 0x13` | 診斷埠拒絕 EFS 交握。若手動指定 `-Port`，可省略此參數後重新執行選項 `1`，查看[自動配對結果](#診斷介面與換埠條件) |
| 找不到 `carrier_policy.xml` | 插入 SIM 後重新檢查 |
| 電腦沒有 winget | 依畫面上的網址安裝。也可將 `platform-tools` 資料夾放進專案 |

## 參考來源

- [gsmboy.tsai 的 Facebook 貼文](https://www.facebook.com/gsmboy.tsai/posts/pfbid035LdkJm1sx7xUcpQ4uoExUbtk2P39ZdYDDt4snyakY363gA1t9sjBhNhXCmyqaWsTl)
- [Android 行動網路類型](https://developer.android.com/reference/android/telephony/TelephonyManager#NETWORK_TYPE_NR)與 [5G NSA 顯示規則](https://developer.android.com/reference/android/telephony/TelephonyDisplayInfo#OVERRIDE_NETWORK_TYPE_NR_NSA)
- [3GPP TS 27.007](https://www.etsi.org/deliver/etsi_ts/127000_127099/127007/18.06.00_60/ts_127007v180600p.pdf) 第 5.9 與 10.1.47 節，說明 `WS46` 與 `C5GREG` 查詢
