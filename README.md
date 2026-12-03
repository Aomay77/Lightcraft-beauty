# LightCraft Beauty（自動編譯）

把「美顏＋錨點定位＋去反射」自動套到官方 [LightCraft](https://github.com/storytold/lightcraft) 每一個新版本，
並在 GitHub 上編好 Windows 版 exe。你不用再手動打包。

## 運作方式

```
每天 02:00（台北）
  └─ 官方有新的正式版 vX.Y.Z？
       ├─ 沒有 → 什麼都不做
       └─ 有 → 下載官方原始碼 → 套用 patches/beauty.patch
                 ├─ 順利 → 在 Windows 上編譯 → 發佈 Release「beauty-vX.Y.Z」
                 │         → 把 patch 更新成對應新版本（下次合併更容易）
                 └─ 衝突 → 開一個 Issue 列出衝突的檔案，附上衝突內容供解決
```

- 成品在 **Releases** 頁：`LightCraft-X.Y.Z-Beauty.zip`，解壓縮後執行「安裝美顏版.bat」。
- 想立刻編譯：**Actions → Build LightCraft Beauty → Run workflow**（可指定版本，或勾選 force 重新編譯）。
- 修改 `patches/` 或 `kit/` 後 push，也會自動重新編譯。
- Loupedeck 一代：壓縮檔內附「設定Loupedeck指向官方目錄.bat」（沿用 0.21.1 套件的設定工具，版本無關）。

## 檔案

| 路徑 | 內容 |
|---|---|
| `patches/beauty.patch` | 美顏版對官方原始碼的全部修改 |
| `BASE` | 這份 patch 對應的官方版本 |
| `kit/` | 放進壓縮檔的安裝／還原腳本、Loupedeck 設定工具與說明 |
| `scripts/apply.sh` | 三方合併套用 patch，輸出衝突清單或更新後的 patch |
| `.github/workflows/build.yml` | 自動檢查、套用、編譯、發佈 |

## 遇到衝突時

官方改到美顏也改過的同一段程式時，Issue 會列出檔案。解決方式：

1. 到該次執行的 Actions 頁面下載 `conflicts` artifact（含 `conflicts.diff`）。
2. 交給 Claude 處理，或自行在官方原始碼上套用並解決衝突。
3. 產生新的 patch：`git add -A && git diff --cached --binary vX.Y.Z -- . ':(exclude)Cargo.lock' > patches/beauty.patch`，
   把 `BASE` 改成 `vX.Y.Z`，commit & push，系統會自動重新編譯。

## 美顏程式碼的結構（為了少衝突）

美顏的程式大多放在獨立的新檔案，只在官方檔案裡留少量接點：

- 新檔案：`crates/pipeline/src/beauty.rs`、`crates/gpu/src/wgsl/beauty.wgsl`、`crates/develop/src/beauty*`、
  `crates/engine/src/cmd/beauty_faces.rs`、`crates/engine/src/reflection.rs`、
  `crates/ui-egui/src/panels/edit/beauty.rs`、`crates/ui-egui/locales/beauty/*.json`、各個測試檔…
- 官方檔案的修改：約 35 個檔案、547 行（模組化前是 1,239 行）。

## 注意

- 這是個人使用的非官方版本，沒有程式碼簽章；Windows 第一次執行可能跳出 SmartScreen，選「仍要執行」。
- 去反射的 RDNet 模型（rdnet.onnx）不在這裡，裝在電腦上的 reflection-v3 資料夾裡會一直沿用。
- 私人 repo 的 GitHub Actions 每月有免費額度；Windows 編譯一次約 30～90 分鐘（第一次最久）。
