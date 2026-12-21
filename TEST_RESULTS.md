# 5G SA 實測紀錄

[回到支援機型與韌體表](README.md#支援機型) · [S23+ 首次註冊 5G SA](#s23-首次註冊-5g-sa) · [S23 Ultra 首次註冊 5G SA](#s23-ultra-首次註冊-5g-sa) · [S23 Ultra 兩輪測試](#s23-ultra-兩輪測試) · [換卡覆寫與 SA 註冊](#換卡覆寫與-sa-註冊) · [S21 系列](#s21-系列唯讀檢查) · [Z Flip3 5G](#z-flip3-5g-插卡複核) · [A 系列](#a-系列唯讀檢查)

**2026-12-22，台版 Galaxy S23+ 和 S23 Ultra 均確認中華電信 5G SA。** 同一張中華電信 SUCI 卡在兩支手機上都觀察到預設數據卡 `PS/WWAN HOME / NR`，以及 n78 主通道。這兩次測試沒有控制所有變因，無法確定各項設定或重啟是否必要。

> [!NOTE]
> 以上結果限於該次測試。其他地點可能尚未部署 SA，手機仍可能連上 NSA 或 4G。可用[同地對照測試](#後續驗證方式)核對當時的涵蓋情況。

## 各機型實測結果

**測試用 SIM 卡**　測試門號使用中華電信（PLMN `46692`），已換發新版加密 SIM 卡（[SUCI 卡](https://www.cht.com.tw/home/consumer/mobservice/basic/950)）。換卡資訊由測試者提供。兩支 A52 5G 中，只有搭載 Android 14 的手機使用這張測試卡。

紀錄來自 2026-12-11、2026-12-18、2026-12-19、2026-12-20 與 2026-12-22，時間均為台灣時間。下表列出本專案修改前或唯讀取得的規則。「換卡刷新」指 `policies.xml` 中載入 `carrier_policy.xml` 的 `refresh_on_sim_change` 值。無卡時可檢查檔案，插卡後實際載入的政策仍需複核。

| 機型 | 台灣適用條件 | SA 頻段 | 換卡刷新 | 實機觀察 |
|---|---|---|---|---|
| S23 Ultra | 所在地 MCC 466 | SA 清單為空，保留 NSA | `true` | 12 月 18 日重插後為 NSA。12 月 22 日[開機後從 LTE 轉為 SA](#s23-ultra-首次註冊-5g-sa)，11 次取樣均為 `HOME / NR`、n78 |
| S23+ | 所在地 MCC 466 | SA 清單為空，保留 NSA | `true` | 改為 `hardware`、`false`，再切至 `SA mode` 後，[9 次均為 `HOME / NR`](#s23-首次註冊-5g-sa) |
| S23 FE | 所在地 MCC 466 走預設分支 | SA 清單為空，保留 NSA | `true` | 無卡，兩次讀回的六份 XML 一致，未驗證 SA 註冊 |
| S21 Ultra | SIM 與所在地 MCC 均為 466 | `rf_bands base="hardware"` | `true` | 插卡後註冊 LTE，顯示 `NR_NSA`，未見 SA |
| S21+ | SIM 與所在地 MCC 均為 466 | `rf_bands base="hardware"` | `true` | 無卡，未驗證 SA 註冊。六份檔案與 S21 相同 |
| S21 | SIM 與所在地 MCC 均為 466 | `rf_bands base="hardware"` | `true` | 無卡，未驗證 SA 註冊 |
| S21 FE 5G | 所在地 MCC 466 走預設分支 | SA 清單為空，保留 NSA | `true` | 無卡，未驗證 SA 註冊。電信商政策與 A52 5G 相同 |
| Z Flip3 5G | 所在地 MCC 466 走預設分支 | SA 清單為空，保留 NSA | `true` | 插卡後讀到電信商政策，六次數據註冊均為 `HOME / LTE` |
| A52 5G | 所在地 MCC 466 走預設分支 | SA 清單為空，保留 NSA | `true` | Android 14 插卡後讀到與 Android 13 相同的電信商政策，六次取樣均為 `HOME / LTE` |
| A42 5G | 台灣適用 ROW 通用政策，預設數據卡 | 以硬體頻段為基準，保留 SA | `true` | 插卡後兩次讀到與 ROW 相同的政策，六次取樣均為 `HOME / LTE` |
| A32 5G | 尚未取得 MTK 政策 | 未確認 | 未確認 | 插卡後六次取樣均為 `HOME / LTE`，未見 SA 註冊 |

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

S23+ 和 S23 Ultra 的套用與還原結果均符合對應的完整樣本。其餘樣本的修改預覽均被拒絕。這項測試只核對檔案處理，未重新連接各款手機或實機寫入。

### 依政策分支分類的離線測試

上述 12 組樣本均符合預期。S23 Ultra、S23+ 走 A 類第 6 個分支，S21 與 S21+ 走 C 類第 3 個分支，A42 由 `initial` 直接允許。A52 無卡且缺少電信商政策的樣本維持待確認。

B 類有 4 款機型、5 組樣本和 3 種不同的電信商政策。S23 FE 和 Z Flip3 選第 4 個分支，S21 FE 及 A52 兩版選第 3 個分支。每組各模擬 9 種情境，共 45 項比對。僅台灣 SIM 在台灣的 2 組情境改變 SA 結果，其他 7 組維持原值。原始 XML 內容不變，B 類的套用與還原均被拒絕。

## S23 Ultra 兩輪測試

台版 `SM-S9180`，基頻 `S9180ZCS6EZA1`。實機寫入使用先前的單次測試程式，未使用 Root。本版腳本的 `Backup` 已在 S23 Ultra 和 S23+ 實測，`Apply` 和 `Restore` 僅做過離線與模擬測試。欄位位置見[兩個欄位的修改前後](README.md#兩個欄位的修改前後)。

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

## S21 系列唯讀檢查

S21 Ultra 的台灣分支允許使用硬體頻段，先前插卡時的數據註冊仍為 LTE。12 月 18 日另以一般 ADB Shell 與獨立唯讀工具檢查 S21+、S21 和 S21 FE。每支各讀六份 XML 兩次，兩次內容均一致。三支的兩次網路取樣均為雙槽無卡、`OUT_OF_SERVICE`。未使用 Root 或寫入 EFS。

- **S21+、S21** 的六份 XML 逐位元組相同。`carrier_policy.xml` 第 15 行定義台灣 MCC 466。第 110–113 行要求 SIM 與所在地 MCC 均為 466，第 120–123 行採用硬體頻段並包含 5G。外國 SIM 在台漫遊不符合這個分支。
- **S21 FE 5G** 的 `carrier_policy.xml` 與 A52 5G 的同名檔案逐位元組相同（3,032 位元組）。第 14 行雖列出 466，選擇頻段時沒有使用這份清單。在台灣會套用第 104 行的 `rf_bands_no_SA_roam`，第 43–44 行將 SA 設為 `none`、NSA 設為 `hardware`。
- **三支新增機型**的 `policies.xml` 第 13 行均要求換卡刷新。兩張 SIM 同時啟用且處於 `5G_PLUS_4G` 模式時，`disable_sa_ndds.xml` 會清空非預設數據卡的 SA 清單。

| 測試機 | `warranty_bit` | `flash.locked` | Verified Boot |
|---|---|---|---|
| S21+ | `0` | `1` | `green` |
| S21 | `0` | `1` | `green` |
| S21 FE 5G | `0` | `1` | `green` |

S21+ 採用 12 月 18 日 17:40 讀取的台版 `SM-G9960`（AP `G9960ZHUBHYD9`、CP `G9960ZCUBHYD9`）。兩次檢查均回報 Bootloader 已鎖定。表中數值來自 Android 系統屬性，未獨立驗證實體 Knox 熔絲或 Root 狀態。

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

## A 系列唯讀檢查

A 系列三款機型均以主腳本以外的工具唯讀檢查，未寫入基頻政策，也未觀察到 SA 註冊。僅在核對 A52 5G（Android 13）與 A42 5G 的原廠韌體時使用既有的 Root 權限。

**A52 5G（`SM-A5260` / BRI）**　兩支手機的 `carrier_policy.xml` 逐位元組相同（3,032 位元組）。[支援機型表](README.md#支援機型) 列出 Android 14 的測試版本。

| 測試日期 | Android / One UI | AP | CP（基頻） | 中華電信 SUCI 卡 | PS/WWAN 數據註冊 |
|---|---|---|---|---|---|
| 2026-12-20 | 14 / 6.1 | `A5260ZHSCGYC1` | `A5260ZHSCGYC1` | 已插卡 | 六次均為 `HOME / LTE` |
| 2026-12-18 | 13 / 5.1 | `A5260ZHS4EWG1` | `A5260ZHU4EWE1` | 未使用測試卡 | 三次均為 `DENIED / LTE` |

**Android 14**　透過一般 ADB Shell 和 USB DIAG 複核，未使用 Root。無卡時兩次均查無 `carrier_policy.xml`。插入中華電信 SIM（`46692`）後，兩次都讀到相同的五份 XML，其中原先可讀的四份內容均未改變。22:40:19 至 22:40:35 的六次取樣只觀察到 LTE 主連線，未見 NR 副連線或 SA 註冊。

**Android 13**　兩次讀到的五份 XML 一致。EFS 的 `carrier_policy.xml` 與 ROW 韌體檔 `mcfg_sw.mbn` 內的政策逐位元組相同，尚未確認當下實際載入的 MBN。系統回報 `gsm.sim.state=LOADED,ABSENT`，實體插卡情況未確認。這支手機的 LTE 註冊遭拒無法證明曾嘗試註冊 SA。

**台灣 SA 政策**　兩版 `carrier_policy.xml` 第 14 行都將 466 列入 `hktw_mccs`，但選擇頻段時只比對測試 MCC 和 460。所在地為台灣時，第 104 行選用 `rf_bands_no_SA_roam`，第 43–44 行清空 SA 頻段並保留 NSA。這份清單也涵蓋其他地區，不能直接套用 S23 Ultra 的台灣專用修改。

兩版的 `policies.xml` 第 10 行均啟用換卡刷新，未列出主腳本需要的 `pre.xml`，實機也查無該檔。五份 XML 中，只有 `generic_band_restrictions.xml` 的內容不同。Android 14 新增的台灣規則停用 2G GSM，SA 和 NSA 頻段均沿用 `current`，因此沒有重新開放 SA。

**A42 5G**（`SM-A426B`，基頻 `A426BXXU3DVG3`）在 12 月 18 日無卡時，兩次都讀到四份 XML，均與 A52 5G（Android 13）的對應檔案相同。12 月 19 日插入中華電信 SIM（`46692`）後，以一般 ADB Shell 和 USB DIAG 做了兩次唯讀複核，未使用 Root。

| A42 5G 的 EFS 檔案 | 無卡時 | 插卡後 |
|---|---|---|
| `carrier_policy.xml` | 兩次均查無檔案 | 兩次都讀到 748 位元組，與先前從 ROW 的 `mcfg_sw.mbn` 取出的政策逐位元組相同 |
| `policies.xml`、`generic_band_restrictions.xml`、`disable_sa_ndds.xml`、`lte_feature_restrictions.xml` | 可讀取 | 四份內容均與無卡時相同 |
| `pre.xml` | 查無檔案 | 仍查無檔案 |

`carrier_policy.xml` 第 11–12 行將 `rf_bands` 和 `rat_capability` 都設為 `hardware`，未針對台灣 MCC 466 清空 SA 清單。台灣適用的通用頻段規則保留目前的 SA 頻段。硬體篩選檔排除 SA 毫米波，雙卡規則只清空非預設數據卡的 SA 清單。本次確認使用中的數據卡與預設數據卡一致。

22:24:10 至 22:24:25 的六次取樣均為 PS/WWAN `HOME / LTE`，顯示 `NR_NSA`。實體通道只列出 LTE 主連線，未觀察到 NR 副連線或 SA 註冊。表中的「✅ 是」僅表示已讀政策允許預設數據卡使用 SA 頻段。

**A32 5G** 使用聯發科 `MT6853V/NZA`。在 USBSettings 選用 `DM + ACM + ADB` 後，Android 回報 `acm,dm,adb`。Windows 辨識出 ACM、`DiagSerd / MI_02` 和 ADB。無卡與插卡時的 ACM 查詢均未取得有效的 5G 註冊狀態或可用制式清單。基本 `AT` 回覆 `OK`，插卡後複核 `C5GREG` 和 `WS46` 仍收到 `+CME ERROR`。未對 DM 埠發送指令。

12 月 19 日插入中華電信 SIM（`46692`）後，22:14:33 至 22:15:45 的六次取樣均為 PS/WWAN `HOME / LTE`，顯示 `NR_NSA`。實體通道只列出 LTE 主連線，未觀察到 NR 副連線或 SA 註冊。無卡與插卡時的 `carrier_nr_availabilities_int_array` 均為 `[1, 2]`，這也可能是 [Android 預設值](https://developer.android.com/reference/android/telephony/CarrierConfigManager#KEY_CARRIER_NR_AVAILABILITIES_INT_ARRAY)。目前仍無法判定台灣 SA 政策。
