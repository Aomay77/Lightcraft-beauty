# LightCraft Beauty (automatic builds)

Automatically apply "beauty + anchor positioning + reflection removal" to every new release of the official [LightCraft](https://github.com/storytold/lightcraft),
and build the Windows exe on GitHub. You no longer need to package it by hand.

## How it works

```
Every day at 02:00 (Taipei)
  └─ Does the official project have a new stable release vX.Y.Z?
       ├─ No → do nothing
       └─ Yes → download the official source → apply patches/beauty.patch
                 ├─ Success → build on Windows → publish Release "beauty-vX.Y.Z"
                 │            → update the patch to match the new version (easier to merge next time)
                 └─ Conflict → open an Issue listing the conflicting files, with the conflict content for resolving
```

- The finished build is on the **Releases** page: `LightCraft-X.Y.Z-Beauty.zip`. Unzip it and run 「安裝美顏版.bat」.
- To build right away: **Actions → Build LightCraft Beauty → Run workflow** (you can specify a version, or check force to rebuild).
- Pushing after you change `patches/` or `kit/` also rebuilds automatically.
- Loupedeck gen 1: the zip includes 「設定Loupedeck指向官方目錄.bat」 (the setup tool from the 0.21.1 package; it does not depend on the version).

## Files

| Path | Contents |
|---|---|
| `patches/beauty.patch` | All of the beauty version's changes to the official source |
| `BASE` | The official version this patch matches |
| `kit/` | Install and restore scripts, the Loupedeck setup tool, and instructions that go into the zip |
| `scripts/apply.sh` | Applies the patch with a three-way merge, and outputs a conflict list or an updated patch |
| `.github/workflows/build.yml` | Automatic check, apply, build, and publish |

## When there is a conflict

When the official project changes the same code the beauty version also changed, the Issue lists the files. How to resolve it:

1. On that run's Actions page, download the `conflicts` artifact (it contains `conflicts.diff`).
2. Give it to Claude to handle, or apply it on the official source yourself and resolve the conflicts.
3. Generate a new patch: `git add -A && git diff --cached --binary vX.Y.Z -- . ':(exclude)Cargo.lock' > patches/beauty.patch`,
   change `BASE` to `vX.Y.Z`, then commit & push. The system rebuilds automatically.

## Structure of the beauty code (to reduce conflicts)

Most of the beauty code is in separate new files, with only a few connection points left in the official files:

- New files: `crates/pipeline/src/beauty.rs`, `crates/gpu/src/wgsl/beauty.wgsl`, `crates/develop/src/beauty*`,
  `crates/engine/src/cmd/beauty_faces.rs`, `crates/engine/src/reflection.rs`,
  `crates/ui-egui/src/panels/edit/beauty.rs`, `crates/ui-egui/locales/beauty/*.json`, the test files…
- Changes to official files: about 35 files, 547 lines (1,239 lines before it was modularized).

## Notes

- This is an unofficial version for personal use and is not code-signed. The first time you run it on Windows, SmartScreen may appear; choose "Run anyway".
- The reflection-removal RDNet model (rdnet.onnx) is not here. It stays in the reflection-v3 folder installed on the computer and continues to be used.
- GitHub Actions for a private repo has a monthly free allowance. One Windows build takes about 30–90 minutes (the first one takes the longest).

---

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
