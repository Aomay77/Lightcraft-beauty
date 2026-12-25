param([switch]$Restore, [string]$Target = "")
# Install (or remove) the LightCraft Beauty build over the official LightCraft installation.
# Only lightcraft.exe / lightcraft-cli.exe change; the official ones are backed up first.
$ErrorActionPreference = "Stop"
$here = $PSScriptRoot

function Say($m) { Write-Host $m }
function Done($m) { Write-Host ""; Write-Host $m -ForegroundColor Green; Read-Host "按 Enter 結束"; exit 0 }
function Fail($m) { Write-Host ""; Write-Host "[錯誤] $m" -ForegroundColor Red; Read-Host "按 Enter 結束"; exit 1 }

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) {
    $a = @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "`"$PSCommandPath`"")
    if ($Restore) { $a += "-Restore" }
    if ($Target) { $a += @("-Target", "`"$Target`"") }
    $p = Start-Process powershell -Verb RunAs -ArgumentList $a -Wait -PassThru
    # Loupedeck: set up as this user (it lives in this user's profile), after the exe is in place
    $ld = Join-Path $env:USERPROFILE "LoupedeckLightCraft"
    $helper = Join-Path $here "official_lightcraft.ps1"
    if (-not $Restore -and $p.ExitCode -eq 0 -and (Test-Path $ld) -and (Test-Path $helper)) {
        Write-Host ""
        Write-Host "設定 Loupedeck 指向美顏版…"
        $cfg = @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", $helper, "-Action", "Configure", "-KitRoot", $here)
        if ($Target) { $cfg += @("-TargetDir", $Target) }
        & powershell @cfg
    }
    # AI 臉部分割模型（包在美顏版裡時）：放到這個使用者的人臉模型資料夾
    $fpSrc = Join-Path $here "faceparse-r18\model.onnx"
    if (-not $Restore -and $p.ExitCode -eq 0 -and (Test-Path $fpSrc)) {
        $fpDir = Join-Path $env:APPDATA "LightCraft\models\faceparse-r18"
        $fpDst = Join-Path $fpDir "model.onnx"
        if (-not (Test-Path $fpDst) -or (Get-FileHash $fpDst -Algorithm SHA256).Hash -ne (Get-FileHash $fpSrc -Algorithm SHA256).Hash) {
            New-Item -ItemType Directory -Force -Path $fpDir | Out-Null
            Copy-Item $fpSrc $fpDst -Force
            Copy-Item (Join-Path $here "faceparse-r18\LICENSE.txt") $fpDir -Force -ErrorAction SilentlyContinue
            Write-Host "已安裝 AI 臉部分割模型。"
        }
    }
    # 美顏比較圖：「圖片\LightCraft美顏比較」裡有照片時，用新版自動各輸出一次（只在這台電腦處理）
    $samples = Join-Path ([Environment]::GetFolderPath("MyPictures")) "LightCraft美顏比較"
    $compare = Join-Path $here "beauty_compare.ps1"
    if (-not $Restore -and $p.ExitCode -eq 0 -and (Test-Path $compare) -and (Test-Path $samples) -and
        (Get-ChildItem $samples -File -ErrorAction SilentlyContinue | Select-Object -First 1)) {
        Write-Host ""
        Write-Host "產生美顏比較圖…"
        & powershell -NoProfile -ExecutionPolicy Bypass -File $compare -Samples $samples
    }
    if (-not $Restore -and $p.ExitCode -eq 0 -and ((Test-Path $ld) -or (Test-Path $samples))) { Read-Host "按 Enter 結束" }
    exit $p.ExitCode
}

if (Get-Process -Name lightcraft -ErrorAction SilentlyContinue) { Fail "LightCraft 仍在執行，請先自行關閉再重新執行。" }

# ---- the official installation ----
$candidates = @()
if ($Target) { $candidates += $Target }
$candidates += @((Join-Path $env:ProgramFiles "ArtCraft\LightCraft"), (Join-Path $env:ProgramFiles "LightCraft"))
foreach ($hive in @("HKLM:", "HKCU:")) {
    foreach ($key in @("Software\Microsoft\Windows\CurrentVersion\Uninstall", "Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall")) {
        Get-ChildItem "$hive\$key" -ErrorAction SilentlyContinue | ForEach-Object {
            $p = Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue
            if ($p.DisplayName -like "LightCraft*" -and $p.DisplayName -notmatch "Beauty|美顏|Loupedeck" -and $p.InstallLocation) { $candidates += $p.InstallLocation }
        }
    }
}
$dir = $candidates | Where-Object { $_ -and (Test-Path (Join-Path $_ "lightcraft.exe")) } | Select-Object -First 1
if (-not $dir) { Fail "找不到官方 LightCraft 安裝目錄。請先安裝官方版，或在 BAT 後面加上安裝路徑。" }
$dir = (Resolve-Path $dir).Path
$exe = Join-Path $dir "lightcraft.exe"
$cli = Join-Path $dir "lightcraft-cli.exe"
$marker = Join-Path $dir "lightcraft.beauty.txt"
Say "LightCraft 安裝目錄：$dir"

# ---- restore ----
if ($Restore) {
    $bak = Get-ChildItem $dir -Filter "lightcraft.exe.official.*.bak" | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (-not $bak) { Fail "沒有找到官方版備份（lightcraft.exe.official.*.bak）。" }
    $ver = $bak.Name -replace '^lightcraft\.exe\.official\.(.+)\.bak$', '$1'
    Copy-Item $bak.FullName $exe -Force
    $cbak = Join-Path $dir "lightcraft-cli.exe.official.$ver.bak"
    if (Test-Path $cbak) { Copy-Item $cbak $cli -Force }
    Remove-Item $marker -ErrorAction SilentlyContinue
    Done "已還原官方版 $ver（備份檔保留）。"
}

# ---- install ----
$newExe = Join-Path $here "lightcraft.exe"
if (-not (Test-Path $newExe)) { Fail "這個資料夾裡沒有 lightcraft.exe，請先完整解壓縮再執行。" }
$newVer = (Get-Item $newExe).VersionInfo.ProductVersion
$curVer = (Get-Item $exe).VersionInfo.ProductVersion
Say "官方版本：$curVer　　美顏版：$newVer"

if (-not (Test-Path $marker)) {
    # the exe there now is the official one: keep it
    $bak = Join-Path $dir "lightcraft.exe.official.$curVer.bak"
    if (-not (Test-Path $bak)) { Copy-Item $exe $bak; Say "已備份官方版 → $(Split-Path $bak -Leaf)" }
    if ((Test-Path $cli) -and -not (Test-Path (Join-Path $dir "lightcraft-cli.exe.official.$curVer.bak"))) {
        Copy-Item $cli (Join-Path $dir "lightcraft-cli.exe.official.$curVer.bak")
    }
}
if ($curVer -and $newVer -and ([version]($newVer -replace '[^0-9.].*$', '') -lt [version]($curVer -replace '[^0-9.].*$', ''))) {
    Say "注意：美顏版 $newVer 比目前的 $curVer 舊。新版圖庫可能無法用舊版開啟。"
    if ((Read-Host "仍要繼續請輸入 Y") -ne "Y") { exit 1 }
}
Copy-Item $newExe $exe -Force
if (Test-Path (Join-Path $here "lightcraft-cli.exe")) { Copy-Item (Join-Path $here "lightcraft-cli.exe") $cli -Force }
"LightCraft Beauty $newVer installed $(Get-Date -Format 'yyyy-MM-dd HH:mm')" | Set-Content $marker -Encoding utf8

if (-not (Test-Path (Join-Path $dir "reflection-v3\python.exe"))) {
    Say ""
    Say "提醒：$dir 裡沒有 reflection-v3 資料夾，去反射功能會顯示缺少元件。"
    Say "　　　從舊的去反射套件把整個 reflection-v3 資料夾複製過來即可（之後更新都會保留）。"
}
Done "安裝完成：LightCraft $newVer 美顏版。設定、圖庫、臉部模型都沿用原本的。"
