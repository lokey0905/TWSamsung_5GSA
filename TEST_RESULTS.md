# 5G SA 實測紀錄

[回到支援機型與韌體表](README.md#支援機型) · [S23 Ultra 兩輪測試](#s23-ultra-兩輪測試) · [換卡覆寫與 SA 註冊](#換卡覆寫與-sa-註冊) · [S21 系列](#s21-系列唯讀檢查) · [Z Flip3 5G](#z-flip3-5g-插卡複核) · [A 系列](#a-系列唯讀檢查)

**S23 Ultra 第二輪重插同一張 SIM 後，兩項修改都還在，當時連線為 5G NSA。** 重啟後兩次讀回仍與修改版一致，但兩槽皆無卡。這批實測尚未確認任何一支手機成功註冊 5G SA。

> [!NOTE]
> **電信商可能尚未在測試地點部署 5G SA 網路。** 即使手機硬體支援 SA、政策也已成功寫入，當地若沒有可用的 SA 訊號，手機仍可能連上 5G NSA 或 4G。要確認當地是否有 SA 涵蓋，可參考[同地對照測試](#後續驗證方式)。

## 各機型實測結果

**測試用 SIM 卡**　測試門號使用中華電信（PLMN `46692`），已換發新版加密 SIM 卡（[SUCI 卡](https://www.cht.com.tw/home/consumer/mobservice/basic/950)）。換卡資訊由測試者提供。兩支 A52 5G 中，只有搭載 Android 14 的手機使用這張測試卡。

紀錄來自 2026-12-11、2026-12-18、2026-12-19 與 2026-12-20，時間均為台灣時間。下表列出本專案修改前或唯讀取得的規則。「換卡刷新」指 `policies.xml` 中載入 `carrier_policy.xml` 的 `refresh_on_sim_change` 值。無卡時可檢查檔案，插卡後實際載入的政策仍需複核。

| 機型 | 台灣適用條件 | SA 頻段 | 換卡刷新 | 實機觀察 |
|---|---|---|---|---|
| S23 Ultra | 所在地 MCC 466 | SA 清單為空，保留 NSA | `true` | 第二輪改為 `hardware` 和 `false`，同卡重插後仍為 NSA |
| S23+ | 所在地 MCC 466 | SA 清單為空，保留 NSA | `true` | 兩次唯讀備份均與 S23 Ultra 原廠相同，四次數據註冊均為 LTE |
| S23 FE | 所在地 MCC 466 走預設分支 | SA 清單為空，保留 NSA | `true` | 無卡，兩次讀回的六份 XML 一致，未驗證 SA 註冊 |
| S21 Ultra | SIM 與所在地 MCC 均為 466 | `rf_bands base="hardware"` | `true` | 插卡後註冊 LTE，顯示 `NR_NSA`，未見 SA |
| S21+ | SIM 與所在地 MCC 均為 466 | `rf_bands base="hardware"` | `true` | 無卡，未驗證 SA 註冊。六份檔案與 S21 相同 |
| S21 | SIM 與所在地 MCC 均為 466 | `rf_bands base="hardware"` | `true` | 無卡，未驗證 SA 註冊 |
| S21 FE 5G | 所在地 MCC 466 走預設分支 | SA 清單為空，保留 NSA | `true` | 無卡，未驗證 SA 註冊。電信商政策與 A52 5G 相同 |
| Z Flip3 5G | 所在地 MCC 466 走預設分支 | SA 清單為空，保留 NSA | `true` | 插卡後讀到電信商政策，六次數據註冊均為 `HOME / LTE` |
| A52 5G | 所在地 MCC 466 走預設分支 | SA 清單為空，保留 NSA | `true` | Android 14 插卡後讀到與 Android 13 相同的電信商政策，六次取樣均為 `HOME / LTE` |
| A42 5G | 台灣適用 ROW 通用政策，預設數據卡 | 以硬體頻段為基準，保留 SA | `true` | 插卡後兩次讀到與 ROW 相同的政策，六次取樣均為 `HOME / LTE` |
| A32 5G | 尚未取得 MTK 政策 | 未確認 | 未確認 | 插卡後六次取樣均為 `HOME / LTE`，未見 SA 註冊 |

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

**連線判讀**依[預設數據卡的 PS/WWAN 註冊與接取技術](README.md#如何確認真的連上-sa)確認。

- **S23 Ultra** 同卡重插後兩次均為 `HOME / LTE`、`NR_NSA`，實體通道同時列出 LTE B3 主連線和 NR 副連線，可確認當時使用 NSA。
- **S23+** 使用中華電信 `46692`。四次均為 `HOME / LTE`、`NR_NSA`，實體通道只列出 LTE B3 主連線。取樣時未觀察到 NR 副連線或 SA 註冊。這支手機僅做唯讀檢查與備份。

## 換卡覆寫與 SA 註冊

**第一輪能確認哪個檔案恢復原值？** 只有 `carrier_policy.xml` 曾被修改，插卡後該檔確實恢復原值。其餘五份一直與原廠相同。僅憑比對結果無法知道有幾份檔案被重寫，也無法追溯寫入來源。

**是否由 `mcfg_sw.mbn` 寫回？** 目前沒有 S23 Ultra 在插卡時啟用哪份 MBN 或由哪個程序寫入 EFS 的紀錄。A52 5G（Android 13）的 ROW 設定檔包含與 EFS 相同的電信商政策，A42 5G 無卡時 EFS 查無該檔，插卡後讀到的內容與 ROW 設定檔中的政策完全相同。這些比對無法確認是哪個程序寫入，也無法據此判定 S23 Ultra 的回寫機制。

**第二輪為什麼仍是 NSA？** 兩次觀察到 NSA 時，EFS 中兩項修改都還在，沒有證據支持「檔案已恢復原廠」造成這次連不上 SA。讀回只能確認儲存內容，無法證明基頻已重新載入並採用修改後的分支。測試地點的 SA 涵蓋也尚未獨立確認。

**換另一張 SIM 會覆寫政策嗎？** 兩輪的插卡時機與換卡刷新值都不同，無法單獨判斷 `refresh_on_sim_change="false"` 的效果。第二輪重插的是同一張中華電信測試卡，重啟後兩次讀回時均無卡。改用另一張 SIM、帶卡重啟或更新韌體後是否保留修改，仍待驗證。

### 後續驗證方式

1. **查連線時**，用同一張已開通 SA 的 SIM，在相同地點與相近時間，先以已知能註冊 SA 的手機確認 PS/WWAN 為 `HOME` 或 `ROAMING` 且同筆 RAT 為 `NR`。再換到 S23 Ultra，待註冊後同時核對六份政策與網路狀態。
2. **查覆寫時**，換另一張 SIM 或帶卡重啟時，每次只改變一項條件，前後分別唯讀備份。先比對兩項欄位與六份檔案的 SHA-256，再判斷是否恢復原值。若要確認覆寫來源，還需要能對應當次設定檔啟用與 EFS 寫入的紀錄。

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
