# 5G SA 實測紀錄

[回到支援機型與韌體表](README.md#支援機型) · [S23+ 首次註冊 5G SA](#s23-首次註冊-5g-sa) · [S23 Ultra 首次註冊 5G SA](#s23-ultra-首次註冊-5g-sa) · [S23 Ultra 兩輪測試](#s23-ultra-兩輪測試) · [換卡覆寫與 SA 註冊](#換卡覆寫與-sa-註冊) · [S21 Ultra 5G SA](#s21-ultra-首次確認-5g-sa) · [S21+ 5G SA](#s21-首次確認-5g-sa) · [S21 標準版](#s21-標準版接入-5g-sa) · [S21 FE 5G SA](#s21-fe-首次確認-5g-sa) · [S21 FE 重插 SIM](#s21-fe-換卡刷新與重插-sim) · [S21 系列](#s21-系列唯讀檢查) · [S20 FE 5G](#s20-fe-5g-原廠-sa-註冊與數據回落) · [Z Flip3 5G](#z-flip3-5g-插卡複核) · [A52s 5G](#a52s-5g-原廠接入-sa) · [A52 5G](#a52-5g-修改-b-類政策後接入-sa) · [A 系列唯讀檢查](#a-系列唯讀檢查)

**截至 2026-12-25，共 14 款 Galaxy 有 5G SA 接入紀錄。** 專案實測 9 款，預設數據卡都曾在中華電信註冊 `PS/WWAN HOME / NR`。另有 [5 款社群回報](#社群回報)，其中 1 款有系統註冊紀錄，4 款由 App 截圖佐證。

S23 Ultra 和 S23+ 使用同一張中華電信 SUCI 卡，兩款均確認 n78 主通道。[S21 Ultra](#s21-ultra-首次確認-5g-sa) 和 [S21+](#s21-首次確認-5g-sa) 各有 6 次 SA 取樣。[S21 標準版](#s21-標準版接入-5g-sa) 兩次接入後均退回 LTE。[S21 FE](#s21-fe-首次確認-5g-sa) 修改 B 類共用清單後曾接入 SA，退回 LTE 後再度接入。[S20 FE](#s20-fe-5g-原廠-sa-註冊與數據回落) 使用原廠政策，曾在 NR 建立數據連線，隨後回落 LTE。[A52s 5G](#a52s-5g-原廠接入-sa) 使用原廠政策，連續 6 次取樣均註冊 SA，主通道均為 NR。[A52 5G](#a52-5g-修改-b-類政策後接入-sa) 修改 B 類政策後三次接入 SA，隨後均回落 LTE。

> [!NOTE]
> 以上結果限於該次測試。其他地點可能尚未部署 SA，手機仍可能連上 NSA 或 4G。可用[同地對照測試](#後續驗證方式)核對當時的涵蓋情況。

## 各機型實測結果

**專案測試用 SIM 卡**　測試門號使用中華電信（PLMN `46692`），已換發新版加密 SIM 卡（[SUCI 卡](https://www.cht.com.tw/home/consumer/mobservice/basic/950)）。換卡資訊由測試者提供。兩支 A52 5G 中，只有 Android 14 版本使用此測試門號。

專案於 2026 年 12 月 11、18、19、20、22 日進行測試，時間均為台灣時間。下表列出修改前或唯讀取得的規則。「換卡刷新」指 `policies.xml` 中載入 `carrier_policy.xml` 的 `refresh_on_sim_change` 值。無卡時可檢查檔案，插卡後實際載入的政策仍需複核。

| 機型 | 台灣適用條件 | SA 頻段 | 換卡刷新 | 實機觀察 |
|---|---|---|---|---|
| S23 Ultra | 所在地 MCC 466 | SA 清單為空，保留 NSA | `true` | 12 月 18 日重插後為 NSA。12 月 22 日[開機後從 LTE 轉為 SA](#s23-ultra-首次註冊-5g-sa)，11 次取樣均為 `HOME / NR`、n78 |
| S23+ | 所在地 MCC 466 | SA 清單為空，保留 NSA | `true` | 改為 `hardware`、`false`，再切至 `SA mode` 後，[9 次均為 `HOME / NR`](#s23-首次註冊-5g-sa) |
| S23 FE | 所在地 MCC 466 走預設分支 | SA 清單為空，保留 NSA | `true` | 無卡，兩次讀回的六份 XML 一致，未驗證 SA 註冊 |
| S21 Ultra | SIM 與所在地 MCC 均為 466 | `rf_bands base="hardware"` | `true` | 先前為 LTE，顯示 `NR_NSA`。12 月 22 日[確認接入 SA](#s21-ultra-首次確認-5g-sa)，6 次取樣均為 `HOME / NR` |
| S21+ | SIM 與所在地 MCC 均為 466 | `rf_bands base="hardware"` | `true` | 12 月 18 日無卡時，六份政策與 S21 相同。12 月 22 日[確認接入 SA](#s21-首次確認-5g-sa)，6 次取樣均為 `HOME / NR` |
| S21 | SIM 與所在地 MCC 均為 466 | `rf_bands base="hardware"` | `true` | 12 月 22 日[兩次接入 SA](#s21-標準版接入-5g-sa) 後均退回 LTE。連續 39 次取樣中有 4 次 `HOME / NR` |
| S21 FE 5G | 所在地 MCC 466 走預設分支 | SA 清單為空，保留 NSA | `true` | 只改 B 類 SA 清單後[首次接入 SA](#s21-fe-首次確認-5g-sa)。之後關閉刷新，[重插 SIM](#s21-fe-換卡刷新與重插-sim) 仍保留兩項修改，再次接入 SA |
| S20 FE 5G（Android 13） | 依 `group_is 26` 與 SIM 身分分流，實際群組未確認 | 原廠實測可接入 SA | `true` | [多次註冊 `HOME / NR`](#s20-fe-5g-原廠-sa-註冊與數據回落)，一般上網連線曾在 NR 建立，隨後回落 LTE |
| Z Flip3 5G | 所在地 MCC 466 走預設分支 | SA 清單為空，保留 NSA | `true` | 插卡後讀到電信商政策，六次數據註冊均為 `HOME / LTE` |
| A52s 5G | 中華電信 SIM 在台灣走預設分支 | `rf_bands base="hardware"` | `true` | 原廠政策下由 LTE 轉為 SA，[連續 6 次均為 `HOME / NR`](#a52s-5g-原廠接入-sa) |
| A52 5G | 所在地 MCC 466 走第 3 分支 | SA 清單為空，保留 NSA | `true` | Android 14 原廠六次均為 LTE。修改後[三次註冊 SA](#a52-5g-修改-b-類政策後接入-sa)，重開機後兩項修改均保留 |
| A42 5G | 台灣適用 ROW 通用政策，預設數據卡 | 以硬體頻段為基準，保留 SA | `true` | 插卡後兩次讀到與 ROW 相同的政策，六次取樣均為 `HOME / LTE` |
| A32 5G | 尚未取得 MTK 政策 | 未確認 | 未確認 | 插卡後六次取樣均為 `HOME / LTE`，未見 SA 註冊 |

## 社群回報

以下 5 款由使用者提供資料，與專案自行實測的 9 款分開統計。表中的頻段取自 App 畫面，僅代表當次觀察。

| 機型 | 電信商 | SA 接入證據 | 政策與寫入 |
|---|---|---|---|
| [S25 Ultra](#s25-ultra-社群回報) | 台灣大哥大 `46697` | 重開機後 `PS/WWAN HOME / NR`，另有 [n28 影片](https://github.com/lokey0905/TWSamsung_5GSA/issues/1#issuecomment-8045185227) | A 類，`MI_02` 寫入並讀回驗證 |
| [S25+](https://www.threads.com/@happylife416068/post/DhWxML4GBoo) | 台灣大哥大 `46697` | 回報者使用 One UI 9.0，修改後重開機即接入，[App 顯示 5G SA、n78](https://www.threads.com/@happylife416068/post/DhWxUBEGPdf) | 待確認 |
| [S24 Ultra](https://www.threads.com/@wenhot/post/DhR4RqhD-ud) | 中華電信 `46692` | 回報者指明機型，App 顯示 5G SA、n78 | 待確認 |
| [S20+ 5G](#s20-5g-社群回報) | 中華電信 `46692` | App 顯示 NR SA、n78、90 MHz | B 類，`MI_03` 寫入並讀回驗證 |
| [Z Fold7](https://www.threads.com/@wadeyao7/post/DhXC9yhj9J0) | 中華電信 `46692` | 「關於手機」顯示 `SM-F9660`，App 顯示 5G SA、n78 | 待確認 |

S25+、S24 Ultra 和 Z Fold7 未提供政策檔或腳本讀回結果，無法判定原廠是否限制 SA、適用哪一類政策，或本工具能否寫入。這三款與 S20+ 均缺少 App 顯示 SA 當下的 `PS/WWAN` 註冊紀錄。

### S25 Ultra 社群回報

2026-12-23，[Issue #1 的檢查截圖](https://github.com/lokey0905/TWSamsung_5GSA/issues/1#issuecomment-7997148463)顯示台版 `SM-S9380` / BRI，Android 17 / One UI 9.0，AP `S9380ZHSFDZL1`、CP `S9380ZCSFDZL1`。

- **12 月 23 日初查**　SIM 狀態為 `LOADED,UNKNOWN`，SIM 1 註冊 `PS/WWAN HOME / LTE`。`MI_02` 讀到 4 / 6 份政策，缺少 `disable_sa_ndds.xml` 和 `lte_feature_restrictions.xml`。當時工具以中華電信模擬，尚未寫入。
- **12 月 24 日單卡寫入**　回報者[補充第二槽原先已停用](https://github.com/lokey0905/TWSamsung_5GSA/issues/1#issuecomment-8036865866)。[實際寫入時](https://github.com/lokey0905/TWSamsung_5GSA/issues/1#issuecomment-8037379093)為 `LOADED,ABSENT`，SIM 1 使用台灣大哥大（`466-97`）。新版工具判讀結果與中華電信一致，均適用 A 類第 6 分支 `rf_bands_tw_no_SA`。
- **寫入與讀回**　回報者在主選單選擇 `3 → 2`「只處理 5G SA」，透過 `MI_02` 將 `carrier_policy.xml`（6,880 位元組）的 SA 基準由 `none` 改為 `hardware`。`policies.xml`（1,502 位元組）的換卡刷新仍為 `true`。兩份檔案讀回驗證通過，隨後首次檢查仍為 LTE。
- **重開機後**　[選項 1 的檢查截圖](https://github.com/lokey0905/TWSamsung_5GSA/issues/1#issuecomment-8037456274)顯示 SIM 1 已註冊 **`PS/WWAN HOME / NR`**，SA 仍為 `hardware`、換卡刷新仍為 `true`。12 月 25 日的[後續錄影](https://github.com/lokey0905/TWSamsung_5GSA/issues/1#issuecomment-8045185227)另顯示台灣大哥大從 LTE 轉到 NR SA，當時為 n28、20 MHz。

### S20+ 5G 社群回報

2026-12-23 至 12-24，台版 `SM-G9860` / BRI，Android 13 / One UI 5.1，AP `G9860ZHSCHYA1`、CP `G9860ZCSCHYA1`。依回報者透過 Threads 私訊提供的檢查輸出、寫入紀錄與 App 截圖整理。

- **實機檢查**　SIM 狀態為 `LOADED,ABSENT`，SIM 1 註冊 `PS/WWAN HOME / LTE`。`MI_02` 拒絕 EFS 交握（`Hello 0x13`），改用同機 `MI_03` 後讀到 4 / 6 份政策，缺少 `disable_sa_ndds.xml` 和 `pre.xml`。
- **政策判讀**　以中華電信（`466-92`）在台灣模擬，走 B 類第 3 分支 `rf_bands_no_SA_roam`。`carrier_policy.xml`（3,032 位元組）的原始及預覽結果雜湊皆與 S21 FE、A52 5G 的已知樣本相同。`policies.xml`（1,565 位元組）則屬新版本。
- **12 月 23 日離線預覽**　預覽列出 SA 基準（偏移 1300，長度 13 位元組）和換卡刷新（偏移 442，長度 8 位元組）兩項變更。當天未寫入。
- **12 月 24 日寫入與讀回**　回報者在主選單選擇 `3 → 2`「只處理 5G SA」，透過 `MI_03` 將 SA 基準由 `none` 改為 `hardware`，保留 `refresh_on_sim_change=true`。重新連線後兩份檔案逐位元組比對通過。切換開發人員選項的 `SA mode` 後，21:47 首次檢查仍為 `PS/WWAN HOME / LTE`。
- **稍後接入**　22:16 的「5G 訊號測量」顯示中華電信 5G SA，愛蓁電信顯示 NR SA、n78、90 MHz。回報者後續觀察到戶外可維持 SA，訊號較弱時會回落 NSA。尚未確認手機重開機後是否保留修改。

**驗證範圍**　S25 Ultra 和 S20+ 都只啟用 SA，換卡刷新維持 `true`。兩款均未驗證換另一張 SIM 後是否保留修改，也未實機測試還原。

早期檢查時標為 `Unknown` 的檔案，若新版能從 XML 解析出設定，會顯示 `Parsed`。詳見[檢查結果判讀](README.md#檢查手機選項-1)與[診斷介面選擇](README.md#診斷介面與換埠條件)。

## S23 Ultra 首次註冊 5G SA

**測試條件**　台版 `SM-S9180` / BRI，Android 16 / One UI 8.0，AP `S9180ZHS6EZA1`、CP `S9180ZCS6EZA1`。測試者確認使用與 S23+ 相同的中華電信 SIM，開發人員選項 `5G network mode` 已選 `SA mode`。SIM 1 為預設及使用中的數據卡，第二槽無卡。本輪僅唯讀檢查，沿用 12 月 18 日的修改。

| 12 月 22 日台灣時間 | 證據與結果 |
|---|---|
| 約 02:19:10 | 由手機時鐘和開機後經過時間回推本次開機時間 |
| 02:20:07 | 訂閱服務紀錄顯示 SIM 已載入（`LOADED`） |
| 02:21 | ADB 即時取樣為 `PS/WWAN HOME / LTE`。EFS 台灣 SA 為 `hardware`、換卡刷新為 `false`，其餘四份符合原廠雜湊 |
| 02:22:31 → 02:22:32 | 同一數據訂閱的歷史註冊紀錄由 `HOME / LTE` 轉為 `HOME / NR`。無線電紀錄也出現 `NR_SA` |
| 02:23:19 至 02:24:52 | 共 11 次即時取樣均為 `HOME / NR`，主通道均為 `PrimaryServing / NR / n78` |
| 02:24:06 | 註冊 SA 期間重讀六份 EFS，逐位元組符合 S23 Ultra 重插後及 S23+ 兩項修改後的備份 |

**重啟與註冊**　這次在開機約 3 分 22 秒、SIM 回報載入約 2 分 25 秒後才觀察到 SA。LTE 轉 NR 期間沒有再次重啟。測試者補充當時沒有額外操作。無法從這次取樣判定插卡後是否必須重啟，也不能推論是換卡刷新、`SA mode` 或某一個定時機制造成轉換。若首次讀到 LTE，建議稍後再執行 `Check`，先核對註冊與政策，不必因單次結果重寫檔案。

## S23+ 首次註冊 5G SA

**測試條件**　台版 `SM-S9160` / BRI，Android 16 / One UI 8.0，AP `S9160ZHS6EZA1`、CP `S9160ZCS6EZA1`。SIM 1 使用中華電信 SUCI 卡（`46692`），為預設及使用中的數據卡。第二槽停用。使用一般 ADB Shell 與本機專用程式，未使用 Root。此實測早於主腳本整合 S23+。整合版已用這支手機的原廠與修改後檔案做離線比對，尚未用於實機寫入或還原。

12 月 18 日唯讀檢查時，兩次備份的六份政策均與 S23 Ultra 原廠樣本相同。四次數據註冊均為 `HOME / LTE`，雖顯示 `NR_NSA`，實體通道只列出 LTE B3 主連線。

**12 月 22 日操作與取樣**　修改前再次讀取兩次，六份 XML 均與先前的 S23+ 原廠備份相同。下表按操作先後列出預設數據卡的 PS/WWAN 註冊。

| 階段（台灣時間） | 操作或取樣 | 結果 |
|---|---|---|
| 01:35 起 | 只把台灣 SA 頻段從 `none` 改為 `hardware`，保留換卡刷新 | 寫入後 3 次、切換飛航模式後 9 次、帶卡重啟後 9 次均為 `HOME / LTE`。重啟後 SA 修改仍在，LTE 主連線搭配 NR 副連線，為 NSA |
| 01:43–01:44 | 僅把 `refresh_on_sim_change` 改為 `false`，讀回確認 SA 仍為 `hardware` | 3 次均為 `HOME / LTE`，實體通道為 LTE 載波聚合 |
| 01:44 取樣後至 01:48 取樣前 | 測試者回報在「開發人員選項 → 5G network mode」選擇 `SA mode` | 關閉換卡刷新至成功取樣之間未再次重開機 |
| 01:48:08–01:48:19 | 第一輪 6 次 | 全部為 **`HOME / NR`**，實體通道均只列出 NR |
| 01:48:55–01:49:00 | 第二輪 3 次，另核對主通道和頻段 | 全部為 **`HOME / NR`**，主通道均為 `PrimaryServing / NR / n78` |

**判讀**　9 次取樣均在同一筆 PS/WWAN 註冊中讀到 `registrationState=HOME` 和 `accessNetworkTechnology=NR`，確認已註冊 5G SA。這是首次取樣確認的時間，實際切換時刻未知。

**驗證範圍**　兩項政策以切換 `SA mode` 前的最後一次 EFS 讀回為準。成功取樣時 USB 未開啟 DIAG，未同步重讀 EFS。尚未逐項對照各設定的效果，無法判定關閉換卡刷新或 `SA mode` 是否為必要條件。自動模式能否維持 SA、換卡或重啟後能否再次註冊，均待驗證。

### 主腳本整合後的離線驗證

使用 9 款機型的 12 組既有樣本執行離線 `Check` 與 `Backup`。每組備份都與來源逐位元組相同，清單均列出六個路徑，缺檔未建立空白 XML。

| 取得的政策檔 | 測試樣本 |
|---|---|
| 6 份 | S23 Ultra、S23+（原廠、兩項修改後）、S23 FE、S21+、S21、S21 FE |
| 5 份 | Z Flip3、A52（Android 13、Android 14 插卡）、A42 插卡 |
| 4 份 | A52（Android 14 無卡） |

本節僅使用既有備份和模擬連線。實機寫入另見 [S21 FE 單次測試](#s21-fe-首次確認-5g-sa)與 [A52 5G 主腳本測試](#a52-5g-修改-b-類政策後接入-sa)。

### 依兩份 XML 判斷與寫回

- **已知組合**　實機寫入流程只核對 `carrier_policy.xml` 與 `policies.xml`。兩支 A52 的兩個目標檔分別相同，雖然 AP、CP 和 `generic_band_restrictions.xml` 不同，Android 13 和 14 都通過模擬裝置的套用與還原。其中僅 [Android 14 的 A52](#a52-5g-修改-b-類政策後接入-sa) 完成實機寫入。
- **新組合**　用合成 A、B 類 XML 測試 UTF-8 BOM、中文註解、CRLF、單項修改與部分還原。另在既有備份加註解改變雜湊和位置，模擬傳輸仍可依新偏移修補兩項，再從原始備份逐位元組還原。重複節點、未知台灣分支、無效載入項或不符的備份均遭拒絕。
- **預覽與確認**　[模擬手機測試](tests/Preview.Tests.ps1) 驗證缺少預覽碼、範圍或內容改變、使用者取消時均未寫入。確認後才備份、套用並讀回，還原另用新預覽碼。這些測試未連接實機，無法推論其他韌體的 SA 註冊結果。
- **診斷介面**　[配對測試](tests/Device.Tests.ps1) 模擬 `MI_02` 初次唯讀交握收到 `Hello 0x13`，確認工具只改試同機的 `MI_03`。手動指定埠、逾時或讀檔錯誤都不會觸發換埠。[模擬寫入與還原](tests/Offline.Tests.ps1) 期間若 COM 埠或介面改變，工具會停止。另用 S23 已知政策備份模擬，確認經 `MI_03` 寫入也須先取得 16 碼預覽碼。[S20+ 社群回報](#s20-5g-社群回報)已透過 `MI_03` 實機寫入 SA 政策並讀回驗證，尚未實機還原。

### SIM、斷訊與備份還原的模擬測試

- **台灣業者碼**　40 份既有 `carrier_policy.xml` 去除重複後有 9 種內容。每種都模擬所在地為台灣、SIM 業者碼由 `466-00` 到 `466-99`，共 900 組。同一份檔案的 100 組結果均與 `466-92` 相同。這只代表樣本中的分支一致。[S25 Ultra 社群回報](#s25-ultra-社群回報)另有台灣大哥大（`466-97`）在卡槽 1 註冊 SA 的實機紀錄，單獨使用卡槽 2 仍待驗證。
- **註冊與斷訊**　[註冊判讀](tests/Registration.Tests.ps1)與[模擬寫入](tests/Offline.Tests.ps1)確認，目標卡槽僅限緊急通話或註冊遭拒時會停止啟用。兩次寫入間暫時斷訊可等候恢復，全數寫完後斷訊仍可讀回比對並保存 `after`。換卡或讀回內容不符時，驗證不會通過。
- **從備份還原**　[合成 XML 測試](tests/XmlPair.Tests.ps1)涵蓋 A、B 兩類、4 種目前狀態、4 種備份狀態和 3 種操作範圍，共 96 組。另以舊版 S23 備份確認，指定原始檔可逐位元組復原。從已啟用的備份重新開啟 SA 時採用現行格式，已符合的設定不重寫。

### 依政策分支分類的離線測試

上述 12 組樣本均符合預期。S23 Ultra、S23+ 走 A 類第 6 個分支，S21 與 S21+ 走 C 類第 3 個分支，A42 由 `initial` 直接允許。A52 無卡且缺少電信商政策的樣本維持待確認。

**A 類只改台灣清單**　S23 Ultra 和 S23+ 新版套用 SA 後，`rf_bands_tw_no_SA` 的 SA 基準為 `hardware`，`rf_bands_no_SA_roam` 仍為 `none`。新版與舊版縮排不同，解析後 XML 相同。已套用舊版的樣本不重寫 SA。新舊兩版都能逐位元組還原成原廠檔。

**B 類單獨套用 `-Scope SA`**　四款機型的五組樣本共有三種 `carrier_policy.xml`。以下比較各自九組情境中，選用 `rf_bands_no_SA_roam` 後 SA 從 `none` 變為 `hardware` 的次數。換卡刷新維持 `true`。

| 原廠樣本 | 台灣適用分支 | 檔案長度（位元組） | SA 結果改變 |
|---|---|---:|---:|
| S23 FE（無卡） | 第 4 分支 | 3,766 | 5 / 9 |
| S21 FE | 第 3 分支 | 3,032 | 7 / 9 |
| Z Flip3（插卡） | 第 4 分支 | 3,727 | 5 / 9 |
| A52（Android 14 插卡、Android 13 各一組） | 第 3 分支 | 3,032 | 各 7 / 9 |

五組都會改變台灣卡在台、外國卡在台及部分海外漫遊的結果。S23 FE 和 Z Flip3 的港澳本地卡在當地有其他分支，這兩組結果保持原值。表中統計是政策選擇的模擬結果，無法代表基地台涵蓋或實際註冊率。

**寫入與還原測試**　A、B 類既有樣本每份 SA 修改範圍為 13 位元組，實際 12 個位置不同，檔案長度不變。五組 B 類均通過離線套用、重複套用、逐位元組還原及模擬傳輸。寫入期間若偵測到裝置、韌體或目標檔變動就停止。S23 FE 插卡後的政策組合尚待確認。

**B 類預設套用與還原兩項**　五組樣本都驗證了省略 `-Scope` 和指定 `Both` 的結果相同。從原廠、只改 SA、只改刷新、兩項皆改四種狀態，分別測試 `SA`、`Refresh`、`Both` 的套用與還原，每組 24 種，共 120 種轉換。重複執行不會重寫，已啟用 SA 的樣本只補改刷新。

| B 類樣本 | `policies.xml` 長度（位元組） | 刷新欄位偏移（從 0 起算） |
|---|---:|---:|
| S23 FE | 1,887 | 767 |
| S21 FE | 1,776 | 782 |
| Z Flip3 | 1,779 | 784 |
| A52 5G（Android 14、13） | 1,685 | 442 |

五組模擬傳輸均確認 `refresh_on_sim_change` 等長寫入 8 位元組，其中 6 個位置不同。還原兩項後，每份檔案都與原廠備份逐位元組相同。S21 FE 另比對了[實機寫入前後的備份](#s21-fe-換卡刷新與重插-sim)，只還原刷新即可回到僅啟用 SA 的狀態。A52 5G（Android 14）也已實機寫入兩項，尚未實機還原。S23 FE、Z Flip3 和 Android 13 的 A52 仍僅完成離線驗證。

## S23 Ultra 兩輪測試

台版 `SM-S9180`，基頻 `S9180ZCS6EZA1`。實機寫入使用先前的單次測試程式，未使用 Root。先前版本的 `Backup` 已在 S23 Ultra 和 S23+ 實測，`Apply` 和 `Restore` 僅做過離線與模擬測試。S23 Ultra 的 SA 與換卡刷新欄位分別在 `carrier_policy.xml` 第 95 行與 `policies.xml` 第 16 行，詳見 [A、B 類修改欄位對照](README.md#政策說明)。

| 階段 | SA 頻段 `base` | 換卡刷新 | 讀回與網路結果 |
|---|---|---|---|
| 原廠 | `none` | `true` | 所在地為台灣時，選用 `rf_bands_tw_no_SA` |
| 第一輪，無卡時只改 SA | `hardware` → 插卡後 `none` | `true` | 插卡後六份檔案均與原廠一致，連線為 NSA |
| 第二輪，插卡時依序修改兩項 | `hardware` | `false` | 12 月 18 日 14:49 退卡前再次核對，兩項都在 |
| 退卡後 | `hardware` | `false` | 14:51:49 兩槽無卡，六份檔案未變 |
| 重插同一張中華電信 SIM（46692） | `hardware` | `false` | 14:52:16 起重新載入 SIM。14:52:40、14:53:21 兩次讀回均與退卡前相同，兩次均為 NSA |
| 後續重啟一次 | `hardware` | `false` | 開機識別已變更。16:46:59、16:47:45 開始的兩次核對，六份 XML 均與重插後逐位元組相同。兩次均為 `ABSENT,ABSENT` |

**連線判讀**　S23 Ultra 同卡重插後兩次均為 `HOME / LTE`、`NR_NSA`，實體通道同時列出 LTE B3 主連線和 NR 副連線，確認當時使用 NSA。詳見[預設數據卡的 PS/WWAN 判讀方式](README.md#如何確認真的連上-sa)。

## 換卡覆寫與 SA 註冊

**S23 Ultra 第一輪能確認哪個檔案恢復原值？** 只有 `carrier_policy.xml` 曾被修改，插卡後該檔確實恢復原值。其餘五份一直與原廠相同。僅憑比對結果無法知道有幾份檔案被重寫，也無法追溯寫入來源。

**是否由 `mcfg_sw.mbn` 寫回？** 目前沒有 S23 Ultra 在插卡時啟用哪份 MBN 或由哪個程序寫入 EFS 的紀錄。A52 5G（Android 13）的 ROW 設定檔包含與 EFS 相同的電信商政策，A42 5G 無卡時 EFS 查無該檔，插卡後讀到的內容與 ROW 設定檔中的政策完全相同。這些比對無法確認是哪個程序寫入，也無法據此判定 S23 Ultra 的回寫機制。

**S23 Ultra 第二輪為什麼仍是 NSA？** 兩次觀察到 NSA 時，EFS 中兩項修改都還在，沒有證據支持「檔案已恢復原廠」造成這次連不上 SA。讀回只能確認儲存內容，無法證明基頻已重新載入並採用修改後的分支。該次 S23 Ultra 測試當下的 SA 涵蓋未獨立確認。

**換另一張 SIM 會覆寫政策嗎？** S23 Ultra 兩輪的插卡時機與換卡刷新值都不同，無法單獨判斷 `refresh_on_sim_change="false"` 的效果。第二輪重插的是同一張中華電信測試卡，重啟後兩次讀回時均無卡。12 月 22 日開機並載入相同 SIM 後，已讀回兩項修改並確認 SA。改用另一張 SIM 或更新韌體後是否保留修改，仍待驗證。

### 後續驗證方式

1. **查連線時**，用同一張已開通 SA 的 SIM，在相同地點與相近時間，先以已知能註冊 SA 的手機確認 PS/WWAN 為 `HOME` 或 `ROAMING` 且同筆 RAT 為 `NR`。再換到 S23 Ultra，待註冊後同時核對六份政策與網路狀態。
2. **查覆寫時**，換另一張 SIM 或比較帶卡與無卡重啟時，每次只改變一項條件，前後分別唯讀備份。先比對兩項欄位與六份檔案的 SHA-256，再判斷是否恢復原值。若要確認覆寫來源，還需要能對應當次設定檔啟用與 EFS 寫入的紀錄。

## S21 Ultra 首次確認 5G SA

台版 `SM-G9980` / BRI，AP `G9980ZHSGHZB1`、CP `G9980ZCSGHZB1`。先前讀到的原廠政策在 SIM 與所在地 MCC 均為 466 時允許 SA，當時插卡取樣仍為 LTE。本次使用中華電信（`46692`），SIM 1 為預設及使用中的數據卡，第二槽無卡。僅透過 ADB 唯讀確認註冊，未重新讀寫 EFS 或變更手機設定。

| 12 月 22 日台灣時間 | 筆數 | 觀察結果 |
|---|---:|---|
| 02:57:51–02:57:54 | 3 | SIM 1 均為 `PS/WWAN HOME / NR`，系統網路類型為 `NR_SA` |
| 02:58:07–02:58:09 | 3 | 均為 `HOME / NR`，主通道為 `PrimaryServing / NR` |

**接入結果**　兩輪均確認 5G SA。主通道的頻段欄位回報 `mBand=0`，另查同一張數據卡的 NR 小區紀錄則列出 `mBands=[77]`。兩項資料來源不同，主通道頻段仍待確認。

## S21+ 首次確認 5G SA

台版 `SM-G9960` / BRI，Android 15 / One UI 7.0，AP `G9960ZHUBHYD9`、CP `G9960ZCUBHYD9`，與 12 月 18 日唯讀檢查的版本相同。中華電信（`46692`）SIM 1 為預設及使用中的數據卡，第二槽無卡。本次以 ADB 唯讀核對，未重新讀寫 EFS 或變更手機設定。

| 12 月 22 日台灣時間 | 筆數 | 觀察結果 |
|---|---:|---|
| 03:03:10–03:03:13 | 3 | SIM 1 均為 `PS/WWAN HOME / NR`，系統網路類型為 `NR_SA` |
| 03:03:13–03:03:16 | 3 | 均為 `HOME / NR`，主通道為 `PrimaryServing / NR` |

**接入結果**　兩輪均確認 5G SA。第二輪的 NR 小區紀錄均列出 `mBands=[77]`，實體主通道欄位均為 `mBand=0`，主通道頻段仍待確認。

## S21 標準版接入 5G SA

台版 `SM-G9910` / BRI，Android 15 / One UI 7.0，AP `G9910ZHSGHZB1`、CP `G9910ZCSGHZB1`。中華電信 SIM 1 為預設及使用中的數據卡，第二槽無卡。僅透過 ADB 讀取註冊與通道紀錄，未更改手機設定或重新讀寫 EFS。

| 12 月 22 日台灣時間 | 同一數據卡的 PS/WWAN 註冊變化 |
|---|---|
| 03:11:49–03:11:57 | 從 `HOME / LTE` 轉為 `HOME / NR`，約 8 秒後退回 LTE |
| 03:12:55–03:13:00 | 再次轉為 `HOME / NR`，約 4 秒後退回 LTE |
| 03:13:21 | 最後一次取樣為 `HOME / LTE`，主通道為 LTE |

**接入結果**　03:12:30 至 03:13:09 連續取樣 39 次，其中 4 次為 `HOME / NR`、35 次為 `HOME / LTE`。第二次接入時確認主通道為 `PrimaryServing / NR`。這段取樣只涵蓋第二次接入。可確認 S21 曾接入 SA，退回 LTE 的原因仍待確認。

## S21 FE 5G 插卡複核

台版 `SM-G9900` / BRI，Android 12 / One UI 4.1，AP 與 CP 均為 `G9900ZHS3CVJ1`。12 月 22 日插入中華電信 SIM 1，確認為預設及使用中的數據卡，第二槽無卡。以下為修改前的唯讀檢查結果。

- **網路註冊**　03:17:57 至 03:18:15 的 6 次取樣均為 `PS/WWAN HOME / LTE`。03:19:48 至 03:19:50 再核對 3 次，主通道均為 LTE，未見 SA 註冊。
- **政策比對**　03:18:05 和 03:18:13 兩次讀回的六份 XML 均與 12 月 18 日無卡備份逐位元組相同。`carrier_policy.xml` 與 A52 5G 相同。和 S21 標準版相比，六份檔案中只有 `pre.xml` 相同。
- **台灣適用分支**　中華電信 SIM 在台灣時，依 XML 順序選用 B 類第 3 個分支 `rf_bands_no_SA_roam`，SA 清單為空。換卡刷新仍為 `true`。本次讀回無法證明基頻當時實際載入哪份政策。

### S21 FE 首次確認 5G SA

**12 月 22 日，中華電信 SIM 1 確認接入 SA，期間曾退回 LTE，隨後再次接入。** 首次接入時只改了 B 類共用清單，換卡刷新仍為 `true`。

| 時間 | 操作與讀回結果 |
|---|---|
| 03:54:35–03:55:37 | 雙槽無卡時，以本機單次測試流程將 `rf_bands_no_SA_roam` 的 `nr5g_sa_bands` 從 `base="none"` 改為 `base="hardware"`。立即讀回、重新連線及稍後複核均符合預期，另五份 XML 不變。 |
| 10:24:48–10:25:17 | 插卡後 7 次均為 `HOME / LTE`，兩次讀回的六份政策與寫入後備份完全相同。 |
| 10:30:11–10:31:32 | 測試者已切至開發人員選項的 `SA mode`。16 次取樣均為 `HOME / LTE`，最後 3 次主、副通道均為 LTE 載波聚合。 |
| 約 10:32 | 依 10:39:01 讀到的開機時長 410 秒推算，手機在這段期間重新開機。 |
| 10:38:07–10:38:35 | 7 次取樣中，**10:38:20** 為 `PS/WWAN HOME / NR`，主通道也為 NR。其餘 6 次為 LTE。10:38:20 和 10:38:35 再讀六份政策，均與寫入後備份相同。 |
| 10:39:01–10:39:06 | 10:39:01 為 LTE，**10:39:03、10:39:06** 再次確認 `PS/WWAN HOME / NR`。 |

10:38:20 的顯示類型仍為 `NR_NSA`，本次依同一張數據卡的註冊與主通道確認 SA。手機未回報可辨識的 NR 頻段。這次未單獨驗證重啟或 `SA mode` 是否必要，也無法推論更換其他 SIM 後能否保留修改。

首次 SA 寫入使用專案的政策與傳輸模組做無卡單次測試。主腳本的 `Apply` 仍要求插卡。

### S21 FE 換卡刷新與重插 SIM

**12 月 22 日，重插中華電信 SIM 後，六份政策都與重插前的修改版相同。** SA 維持 `hardware`，換卡刷新維持 `false`，並再次確認接入 5G SA。

| 時間 | 實機觀察 |
|---|---|
| 10:44–10:48 | 插卡狀態下先備份六份政策，再用本機專用工具將 `policies.xml` 第 13 行載入 `carrier_policy.xml` 的 `refresh_on_sim_change` 從 `true` 改為 `false`。10:47:25 重新連線驗證，10:48:05 複核，只有 `policies.xml` 改變。10:48:06 為 `HOME / NR`。 |
| 10:50:16、10:50:30 | 測試者回報已重插 SIM。兩次讀回均與兩項修改後的六份備份逐位元組相同。SIM 1 完成辨識後先註冊在 LTE。 |
| 10:50:57、10:51:16 | 確認 SIM 1 為中華電信 `46692`，第二槽無卡。又兩次讀回相同的六份政策。10:50:57 至 10:51:07 連續 5 次為 `PS/WWAN HOME / NR`，主通道均為 NR。接著 3 次無法判讀。 |
| 10:53 | 整合後的主腳本在實機執行 `Restore -Scope Refresh -WhatIf`，預覽只列出 `policies.xml` 的 `false` → `true`。接著執行 `Check`，辨識為 `S21FE`，兩個檔案均為 `Trial`，SIM 1 再次為 `HOME / NR`。未實際還原。 |

首次接入 SA 時換卡刷新仍為 `true`。這次確認關閉刷新後重插 SIM 仍保留修改，無法據此判定關閉刷新是必要條件，也未驗證換成另一張卡或更新韌體的結果。[主腳本操作說明](README.md#啟用與還原)

### S21 FE 離線可行性

S21 FE 單獨套用 `-Scope SA` 時只改第 43 行 SA 的 `base`，並調整下一行縮排，維持 3,032 位元組。原廠備份模擬有 7 組結果改變，詳見[分支比較](#依政策分支分類的離線測試)。

**先前的台灣限定試驗**　曾以原始備份在記憶體中加入台灣 SIM 與所在地 MCC 同為 466 的例外，保留原本的跨區清單。重新解析後比對 10 組模擬 SIM 與 9 個所在地，90 組中只有 3 組台灣卡在台灣的 SA 結果改變，其他 87 組沿用原分支。

這份測試副本可維持 3,032 位元組，但重新排版後有 2,849 個位元組不同。用原備份回復差異後，記憶體內的結果與原檔逐位元組相符。主腳本和此次實機測試均未採用這種重新排版的做法。

## S21 系列唯讀檢查

12 月 18 日另以一般 ADB Shell 與獨立唯讀工具檢查 S21+、S21 和 S21 FE。每支各讀六份 XML 兩次，兩次內容均一致。三支的兩次網路取樣均為雙槽無卡、`OUT_OF_SERVICE`。未使用 Root 或寫入 EFS。

- **S21+、S21** 的六份 XML 逐位元組相同。`carrier_policy.xml` 第 15 行定義台灣 MCC 466。第 110–113 行要求 SIM 與所在地 MCC 均為 466，第 120–123 行採用硬體頻段並包含 5G。外國 SIM 在台漫遊不符合這個分支。
- **S21 FE 5G** 的 `carrier_policy.xml` 與 A52 5G 的同名檔案逐位元組相同（3,032 位元組）。第 14 行雖列出 466，選擇頻段時沒有使用這份清單。在台灣會套用第 104 行的 `rf_bands_no_SA_roam`，第 43–44 行將 SA 設為 `none`、NSA 設為 `hardware`。
- **三支新增機型**的 `policies.xml` 第 13 行均要求換卡刷新。兩張 SIM 同時啟用且處於 `5G_PLUS_4G` 模式時，`disable_sa_ndds.xml` 會清空非預設數據卡的 SA 清單。

| 測試機 | `warranty_bit` | `flash.locked` | Verified Boot |
|---|---|---|---|
| S21+ | `0` | `1` | `green` |
| S21 | `0` | `1` | `green` |
| S21 FE 5G | `0` | `1` | `green` |

S21+ 採用 12 月 18 日 17:40 讀取的台版 `SM-G9960`（AP `G9960ZHUBHYD9`、CP `G9960ZCUBHYD9`）。兩次檢查均回報 Bootloader 已鎖定。表中數值來自 Android 系統屬性，未獨立驗證實體 Knox 熔絲或 Root 狀態。

## S20 FE 5G 原廠 SA 註冊與數據回落

### Android 13 / One UI 5.1

**12 月 22 日，S20 FE 5G 未修改基頻政策即多次註冊 `PS/WWAN HOME / NR`。** 一般上網連線曾在 NR 建立，但手機反覆回到 LTE。測試者回報開發人員選項的 `5G network mode` 已選 `SA mode`。

台版 `SM-G781B` / BRI，Android 13 / One UI 5.1，AP、CP 均為 `G781BXXSIHYJ1`。中華電信 `46692` 位於 SIM 1，為預設及使用中的數據卡，SIM 2 無卡。下表比對同一張卡的系統註冊紀錄、數據開關與連線事件。

| 台灣時間 | 實機觀察 |
|---|---|
| 11:33:08–11:36:08 | 11:33:08 至 11:34:49 的即時取樣均為 `HOME / LTE`。11:36:08 的歷史紀錄已出現 `HOME / NR`。 |
| 11:44:36 → 11:44:56 | 關閉行動數據，約 20 秒後註冊 `HOME / NR`。 |
| 11:45:10 → 11:45:12 | 開啟行動數據，11:45:11 一般上網連線在 NR 回報 `CONNECTED`，約 1.3 秒後註冊回到 LTE。 |
| 11:47:20 → 11:47:35 | 再次關閉行動數據，11:47:29 註冊 NR，11:47:31 就回到 LTE，直到 11:47:35 才重新開啟行動數據。 |
| 11:51:01–11:51:07 | 行動數據開啟，5 次取樣均為 `HOME / LTE`。畫面類型為 `NR_NSA`，實體通道只見 LTE 主通道，未確認 NR 副通道。 |
| 20:37:30–20:41:26 | radio 日誌記錄 7 次 `PS/WWAN HOME / NR`，每次主通道都切到 NR，約 1.2 至 7.9 秒後回到 LTE。最後一次從 20:41:18.251 持續至 20:41:26.120。 |
| 20:43:09–20:44:06 | 行動數據開啟。17 次比對中，15 次讀到前景監測 App 顯示 `4G LTE`，另 2 次無法讀到網路文字。每次讀取前後均為 `HOME / LTE`、LTE 主通道，Android 顯示標記為 `NR_NSA`。 |

**顯示與註冊**　前一段確認手機確實短暫接入 SA 並回落。後一段未見 App 持續顯示 SA。兩段觀察時間不同，無法判斷前一段切換時 App 是否延遲更新。

**一般上網與 IMS**　11:37:03、11:44:26、11:47:54 三次取樣都顯示 IMS 已在 NR 建立連線，一般上網連線（`default`）則回報 `DISCONNECTED / NAS_SIGNALLING`，約一秒後轉回 LTE。行動數據關閉期間也曾回落，現有紀錄無法判定根因。這些紀錄只確認連線狀態，未驗證實際上網流量或通話。

**原廠政策**　`MI_02` 拒絕 EFS 交握，改用同機的 `MI_03` 唯讀核對。無卡及插卡後各讀兩次，四份可讀 XML 的 SHA-256 均未變，僅憑檔案內容無法確認是否重新載入。`pre.xml` 與 `disable_sa_ndds.xml` 均查無檔案。`policies.xml` 載入 `carrier_policy.xml` 的 `refresh_on_sim_change` 維持 `true`。

`carrier_policy.xml` 第 56–80 行依群組與 SIM 身分分流。以中華電信卡在台灣為例，群組 26 會選用 `rf_bands_non_jio`（SA 為 `none`），其他群組採用 `hardware`。實際基頻群組未確認。[支援機型表](README.md#支援機型) 依原廠實測列為 C 類（無需修改）。這版 XML 的判讀仍需實際群組，工具因此會顯示待確認。新版選單的 `MI_03` 自動配對已在 Android 12 驗證，尚未以 Android 13 實機複測。

### Android 12 / One UI 4.0

2026-12-22，台版 `SM-G781B` / BRI，AP `G781BXXU4DUL9`、CP `G781BXXU4DUL7`。中華電信（`46692`）位於 SIM 1，SIM 2 無卡。全程唯讀。

| 時間 | SIM 1 實測結果 |
|---|---|
| 20:15:39 | `PS/WWAN HOME / LTE`。同一支手機有兩個 Samsung DiagSerd 介面。 |
| 20:16:15 | `PS/WWAN HOME / NR`。透過 `MI_03` 成功讀取四份政策。 |
| 20:16:40–20:16:59 | 行動數據關閉，連續 6 次均為 `HOME / NR`，主通道為 NR。 |
| 20:17:03–20:17:14 | 行動數據仍關閉，接續 4 次均為 `HOME / LTE`，主通道為 LTE。 |

**SIM 卡狀態與實際註冊**　同一張卡有兩種不同的變化。數據註冊與主通道都曾從 NR 回到 LTE。另有一段時間，手機維持 LTE 主通道，只有頁面上的「行動數據網路類型」在 `NR NSA` 與 `LTE` 之間切換。

| 台灣時間 | SIM 1 的註冊與顯示紀錄 |
|---|---|
| 20:15:50–20:17:00 | radio 日誌記錄約 70 秒的 `HOME / NR`。20:15:50 起 Android 同時回報 `network=NR`、`override=NR_NSA`，約 8.5 秒後顯示標記才改成 `NONE`。20:17:00 數據註冊回到 LTE。 |
| 20:19:51–20:19:53、20:20:16–20:20:18 | 兩次約 2 秒的 `HOME / NR`，均回報 `mIsNrSA=true` 後回落 LTE。兩次短暫註冊期間都曾出現 `override=NR_NSA`。 |
| 20:29:12–20:29:56 | 直接讀取「SIM 卡狀態」共 13 次，11 次顯示 `NR NSA`，2 次顯示 `LTE`。每次讀取前後均為 `PS/WWAN HOME / LTE`，僅見 LTE 實體通道。 |

[Android 的 NR_NSA 顯示規則](https://developer.android.com/reference/android/telephony/TelephonyDisplayInfo#OVERRIDE_NETWORK_TYPE_NR_NSA)允許手機在 LTE 網路具備雙連線能力時顯示 NSA，即使當下沒有 NR 副通道。先前三段 SA 註冊期間沒有同步讀到 One UI 頁面，無法確認當時頁面顯示的文字。回落原因尚未確認，也未驗證 SA 上網。

**診斷介面**　原選單配對到 `MI_02` 時收到 `Device rejected Hello (0x13)`。修正後以 `Start.cmd` 執行 `Check` 已自動配對同機的 `MI_03`。台版 `SM-G781B` 的檢查與備份仍直接使用 `MI_03`。本次僅驗證唯讀操作，其他機型的處理方式見[診斷介面與換埠條件](README.md#診斷介面與換埠條件)。

**原廠政策**　`carrier_policy.xml`（748 位元組）直接以 `initial` 的 `rf_bands base="hardware"` 允許 SA，歸為 C 類。`policies.xml`（1,565 位元組）的換卡刷新為 `true`，檔案未匹配已知版本，因此表格顯示 `Unknown`。另讀到 `generic_band_restrictions.xml` 與 `lte_feature_restrictions.xml`，未讀到 `pre.xml` 和 `disable_sa_ndds.xml`。

## Z Flip3 5G 插卡複核

2026-12-19，台版 `SM-F7110`，基頻 `F7110ZCS5FWK2`。插入中華電信 SIM（`46692`）後，以一般 ADB Shell 配對 USB 診斷介面，分兩次唯讀檢查。未使用 Root、修改網路設定或寫入 EFS。

| EFS 檔案 | 無卡時 | 插卡後兩次讀取 |
|---|---|---|
| `carrier_policy.xml` | 查無檔案 | 均讀到 3,727 位元組，內容相同 |
| `disable_sa_ndds.xml` | 查無檔案 | 仍查無檔案（`errno=2`） |
| `policies.xml`、`pre.xml`、`generic_band_restrictions.xml`、`lte_feature_restrictions.xml` | 可讀取 | 四份均與無卡時逐位元組相同 |

**台灣 SA 政策**　`carrier_policy.xml` 第 101 行註解明列 `TW disable 5G SA`。第 15 行定義台灣 MCC 466，但第 80–135 行的選擇規則沒有引用 `tw_mccs`。所在地為台灣時，第 126 行套用 `rf_bands_no_SA_roam`，第 46–47 行清空 SA 頻段並保留 NSA 硬體頻段。S23 FE 無卡時讀到的政策也有相同的台灣適用規則。

**網路取樣**　22:00:55 至 22:01:12 的六次取樣均為 PS/WWAN `HOME / LTE`，顯示 `NR_NSA`。實體通道只列出 LTE 主連線，未觀察到 NR 副連線或 SA 註冊。

`policies.xml` 第 13 行要求換卡刷新。這次確認插卡後可以讀到電信商政策，尚無法確定檔案來源、寫入時間或基頻實際採用的分支。

## A52s 5G 原廠接入 SA

**台版 A52s 5G 使用原廠政策即確認註冊 SA，無需修改。** 本次僅唯讀檢查，未變更手機設定或寫入 EFS。

測試機為 `SM-A528B` / BRI，Android 14 / One UI 6.1，AP、CP 均為 `A528BZTSBGYI3`。行動數據已開啟，中華電信（`46692`）單卡插在 SIM 1，為預設及使用中的數據卡。

| 2026-12-22 台灣時間 | 實機觀察 |
|---|---|
| 初次檢查 | SIM 1 顯示 `PS/WWAN HOME / LTE`，後續轉為 `HOME / NR`。 |
| 18:31:14–18:31:26 | 連續 6 次取樣均為 `PS/WWAN HOME / NR`，主通道均為 `PrimaryServing / NR`。 |
| 18:31:49 | SIM 1 仍為 `HOME / NR`。PS 註冊資料回報 `mBands=[1]`（n1）、NR-ARFCN `432030`。主通道仍為 NR，通道本身的頻段欄位為 `mBand=0`。 |

**數據連線**　最後複核時，兩筆 WWAN 數據連線均顯示 `CONNECTED`，網路類型仍列為 LTE。此次確認了 SA 註冊及 NR 主通道，未驗證實際上網流量經過的網路。

**政策判讀**　兩次讀取的六份 XML 逐位元組一致。`policies.xml` 載入 `carrier_policy.xml` 的 `refresh_on_sim_change` 維持 `true`。`carrier_policy.xml`（1,882 位元組）在 `initial` 將 `rf_bands` 與 `rat_capability` 設為 `hardware`。第一個分支要求群組 26、所在地為印度（MCC 404 或 405）且使用 Jio SIM。中華電信 SIM 在台灣不符合後兩項，無論實際群組為何，都走第二個分支，沿用硬體頻段，歸為 C 類。

測試當時的腳本無法解析 `all_of` 裡的 `group_is`，也要求分支重複指定 `rat_capability`，因此政策顯示 `Unknown`。實際註冊結果由同一張數據卡的 PS/WWAN 紀錄獨立確認。

**新版離線驗證**　[分支測試](tests/PolicyRoutes.Tests.ps1) 以相同結構的合成 XML 重現舊版問題。新版可判為 `[C / case 2]`，檔案狀態顯示 `Allowed`，僅提供檢查與備份。若必須知道實際群組才能選出分支，仍顯示 `Unknown`。

## A52 5G 修改 B 類政策後接入 SA

**2026-12-22，台版 A52 5G（`SM-A5260` / BRI）三次註冊中華電信 5G SA，隨後均回落 LTE。** 測試機為 Android 14 / One UI 6.1，AP、CP 均為 `A5260ZHSCGYC1`。中華電信 SUCI 卡（`46692`）位於 SIM 1，為預設及使用中的數據卡，SIM 2 無卡。

| 時間 | 實機觀察 |
|---|---|
| 18:58:55 | 備份五份原廠政策。台灣適用第 3 分支 `rf_bands_no_SA_roam`，SA 為 `none`，NSA 為 `hardware`。 |
| 19:00:19 | 主腳本完成 `Apply` 並回報 `ALL VERIFIED`。SA 由 `none` 改成 `hardware`，換卡刷新由 `true` 改成 `false`，NSA 維持 `hardware`。 |
| 19:09:37–19:09:48 | 重開機後，SIM 1 從 LTE 轉為 `PS/WWAN HOME / NR`，並回報 `mIsNrSA=true`，約 11 秒後回到 LTE。 |
| 19:12:26–19:12:35 | 第二次註冊 SA，約 9 秒後回到 LTE。 |
| 19:12:47 | 唯讀複核 EFS，兩份目標檔與寫入後的備份逐位元組相同，三份輔助檔也與原廠備份一致。此時為 `HOME / LTE`。 |
| 19:13:09–19:13:39 | 第三次註冊 SA，約 30 秒後回到 LTE。19:13:36 的即時取樣確認 `PS/WWAN HOME / NR`，主通道為 NR。 |

三段時間取自手機的 radio 日誌，另以一般 ADB 核對即時註冊。這支手機已有 `su`，本次用於唯讀查詢日誌，主腳本透過 USB DIAG 寫入。三次轉換的註冊紀錄均為 `rejectCause=0`，回落原因尚未確認。此結果只適用於 Android 14 這支測試機，尚未實機還原。Android 13 的結果見下方[原廠唯讀檢查](#a-系列唯讀檢查)。

## A 系列唯讀檢查

下列 A52 5G、A42 5G 和 A32 5G 的初次檢查均使用主腳本以外的工具，未寫入基頻政策，也未觀察到 SA 註冊。僅在核對 A52 5G（Android 13）與 A42 5G 的原廠韌體時使用既有的 Root 權限。

**A52 5G（`SM-A5260` / BRI）**　兩支手機的原廠 `carrier_policy.xml` 逐位元組相同（3,032 位元組）。[支援機型表](README.md#支援機型) 列出 Android 14 的測試版本。下表保留修改前的觀察，另見[啟用後的結果](#a52-5g-修改-b-類政策後接入-sa)。

| 測試日期 | Android / One UI | AP | 中華電信 SUCI 卡 | PS/WWAN 數據註冊 |
|---|---|---|---|---|
| 2026-12-20 | 14 / 6.1 | `A5260ZHSCGYC1` | 已插卡 | 六次均為 `HOME / LTE` |
| 2026-12-18 | 13 / 5.1 | `A5260ZHS4EWG1` | 未使用測試卡 | 三次均為 `DENIED / LTE` |

**Android 14**（CP `A5260ZHSCGYC1`）　透過一般 ADB Shell 和 USB DIAG 複核，未使用 Root。無卡時兩次均查無 `carrier_policy.xml`。插入中華電信 SIM（`46692`）後，兩次都讀到相同的五份 XML，其中原先可讀的四份內容均未改變。22:40:19 至 22:40:35 的六次取樣只觀察到 LTE 主連線，未見 NR 副連線或 SA 註冊。

**Android 13**（CP `A5260ZHU4EWE1`）　兩次讀到的五份 XML 一致。EFS 的 `carrier_policy.xml` 與 ROW 韌體檔 `mcfg_sw.mbn` 內的政策逐位元組相同，尚未確認當下實際載入的 MBN。系統回報 `gsm.sim.state=LOADED,ABSENT`，實體插卡情況未確認。這支手機的 LTE 註冊遭拒無法證明曾嘗試註冊 SA。

**台灣 SA 政策**　兩版 `carrier_policy.xml` 第 14 行都將 466 列入 `hktw_mccs`，但選擇頻段時只比對測試 MCC 和 460。所在地為台灣時，第 104 行選用 `rf_bands_no_SA_roam`，第 43–44 行清空 SA 頻段並保留 NSA。這份清單也涵蓋其他地區，不能直接套用 S23 Ultra 的台灣專用修改。

兩版的 `policies.xml` 第 10 行均啟用換卡刷新，未列出 `pre.xml`，實機也查無該檔。五份 XML 中，只有 `generic_band_restrictions.xml` 的內容不同。Android 14 新增的台灣規則停用 2G GSM，SA 和 NSA 頻段均沿用 `current`，因此沒有重新開放 SA。

**A42 5G**（`SM-A426B`，基頻 `A426BXXU3DVG3`）在 12 月 18 日無卡時，兩次都讀到四份 XML，均與 A52 5G（Android 13）的對應檔案相同。12 月 19 日插入中華電信 SIM（`46692`）後，以一般 ADB Shell 和 USB DIAG 做了兩次唯讀複核，未使用 Root。

| A42 5G 的 EFS 檔案 | 無卡時 | 插卡後 |
|---|---|---|
| `carrier_policy.xml` | 兩次均查無檔案 | 兩次都讀到 748 位元組，與先前從 ROW 的 `mcfg_sw.mbn` 取出的政策逐位元組相同 |
| `policies.xml`、`generic_band_restrictions.xml`、`disable_sa_ndds.xml`、`lte_feature_restrictions.xml` | 可讀取 | 四份內容均與無卡時相同 |
| `pre.xml` | 查無檔案 | 仍查無檔案 |

`carrier_policy.xml` 第 11–12 行將 `rf_bands` 和 `rat_capability` 都設為 `hardware`，未針對台灣 MCC 466 清空 SA 清單。台灣適用的通用頻段規則保留目前的 SA 頻段。硬體篩選檔排除 SA 毫米波，雙卡規則只清空非預設數據卡的 SA 清單。本次確認使用中的數據卡與預設數據卡一致。

22:24:10 至 22:24:25 的六次取樣均為 PS/WWAN `HOME / LTE`，顯示 `NR_NSA`。實體通道只列出 LTE 主連線，未觀察到 NR 副連線或 SA 註冊。支援機型表的「原廠政策允許在台連接 SA」為「✅ 是」，「成功接入 5G SA」仍為「🟡 未觀察到」。

**A32 5G** 使用聯發科 `MT6853V/NZA`。在 USBSettings 選用 `DM + ACM + ADB` 後，Android 回報 `acm,dm,adb`。Windows 辨識出 ACM、`DiagSerd / MI_02` 和 ADB。無卡與插卡時的 ACM 查詢均未取得有效的 5G 註冊狀態或可用制式清單。基本 `AT` 回覆 `OK`，插卡後複核 `C5GREG` 和 `WS46` 仍收到 `+CME ERROR`。未對 DM 埠發送指令。

12 月 19 日插入中華電信 SIM（`46692`）後，22:14:33 至 22:15:45 的六次取樣均為 PS/WWAN `HOME / LTE`，顯示 `NR_NSA`。實體通道只列出 LTE 主連線，未觀察到 NR 副連線或 SA 註冊。無卡與插卡時的 `carrier_nr_availabilities_int_array` 均為 `[1, 2]`，這也可能是 [Android 預設值](https://developer.android.com/reference/android/telephony/CarrierConfigManager#KEY_CARRIER_NR_AVAILABILITIES_INT_ARRAY)。目前仍無法判定台灣 SA 政策。
