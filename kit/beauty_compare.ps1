param([string]$Samples = "", [string]$Cli = "", [switch]$NoOpen)
# 美顏比較圖：把「LightCraft美顏比較」資料夾裡的每張人像，用這一版的美顏風格各輸出一次，
# 排成一張對照圖（原圖 / 自然 / 韓系 / 網美 / 我的風格），存在 比較圖\<版本>\ 裡。
# 照片只在你的電腦上處理，不會上傳。
$ErrorActionPreference = "Continue"
$here = $PSScriptRoot
Add-Type -AssemblyName System.Drawing

if (-not $Samples) { $Samples = Join-Path ([Environment]::GetFolderPath("MyPictures")) "LightCraft美顏比較" }
if (-not (Test-Path $Samples)) {
    New-Item -ItemType Directory -Path $Samples | Out-Null
    Write-Host "已建立資料夾：$Samples"
    Write-Host "放 2-5 張人像照片進去（JPG / PNG / RAW 都可以），之後每次安裝新版都會自動產生比較圖。"
    if (-not $NoOpen) { Invoke-Item $Samples }
    exit 0
}

# 用哪個 lightcraft-cli：參數 > 套件裡的（就是這一版）> 已安裝的
if (-not $Cli) { $Cli = Join-Path $here "lightcraft-cli.exe" }
if (-not (Test-Path $Cli)) {
    $Cli = @("$env:LOCALAPPDATA\Programs\LightCraft\lightcraft-cli.exe", "$env:ProgramFiles\LightCraft\lightcraft-cli.exe") |
        Where-Object { Test-Path $_ } | Select-Object -First 1
}
if (-not $Cli) { Write-Host "[錯誤] 找不到 lightcraft-cli.exe" -ForegroundColor Red; exit 1 }
$ver = (Get-Item $Cli).VersionInfo.ProductVersion
if (-not $ver) { $ver = Get-Date -Format "yyyyMMdd-HHmm" }

$exts = ".jpg", ".jpeg", ".png", ".tif", ".tiff", ".heic", ".cr3", ".cr2", ".nef", ".arw", ".dng", ".raf", ".rw2", ".orf"
$photos = Get-ChildItem -Path $Samples -File | Where-Object { $exts -contains $_.Extension.ToLower() } | Select-Object -First 12
if (-not $photos) { Write-Host "「$Samples」裡還沒有照片：放幾張人像進去再執行。"; exit 0 }

function Run-Cli([string[]]$a) {
    $lines = & $Cli run @a 2>$null
    return @($lines | Where-Object { $_ -like "{*" } | ForEach-Object { $_ | ConvertFrom-Json })
}

# 風格：內建 + 我的風格（最多 2 個）
$styles = @(
    @{ label = "原圖"; cmd = @() },
    @{ label = "自然"; cmd = @("beauty.styleApply", "builtin=natural") },
    @{ label = "韓系"; cmd = @("beauty.styleApply", "builtin=korean") },
    @{ label = "網美"; cmd = @("beauty.styleApply", "builtin=glam") }
)
$listed = Run-Cli @("beauty.styles")
if ($listed -and $listed[0].ok) {
    $i = 0
    foreach ($n in @($listed[0].result.custom)) {
        if ($i -ge 2) { break }
        $styles += @{ label = "我的：$n"; cmd = @("beauty.styleApply", "index=$i") }
        $i++
    }
}

$out = Join-Path $Samples "比較圖\$ver"
New-Item -ItemType Directory -Force -Path $out | Out-Null
$tmp = Join-Path $env:TEMP ("lc-beauty-cmp-" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $tmp | Out-Null
$font = New-Object System.Drawing.Font("Microsoft JhengHei", 26, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
$small = New-Object System.Drawing.Font("Microsoft JhengHei", 18, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
$jpeg = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq "image/jpeg" }
$qp = New-Object System.Drawing.Imaging.EncoderParameters(1)
$qp.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter([System.Drawing.Imaging.Encoder]::Quality, [long]90)

$n = 0
foreach ($p in $photos) {
    $n++
    Write-Host ("[{0}/{1}] {2}" -f $n, $photos.Count, $p.Name)
    $tiles = @()
    $k = 0
    foreach ($s in $styles) {
        $f = Join-Path $tmp ("{0}_{1}.jpg" -f $n, $k)
        $a = @("--import", $p.FullName) + $s.cmd + @("app.export", "path=$f", "longEdge=1100", "quality=90")
        $r = Run-Cli $a
        if (Test-Path $f) { $tiles += @{ label = $s.label; file = $f } } else { Write-Host "　　$($s.label)：輸出失敗" -ForegroundColor Yellow }
        $k++
    }
    if (-not $tiles) { continue }
    $imgs = $tiles | ForEach-Object { [System.Drawing.Image]::FromFile($_.file) }
    $tw = ($imgs | Measure-Object -Property Width -Maximum).Maximum
    $th = ($imgs | Measure-Object -Property Height -Maximum).Maximum
    $cols = if ($imgs.Count -le 4) { [Math]::Min($imgs.Count, 2) } else { 3 }
    if ($tw -lt $th -and $imgs.Count -le 4) { $cols = $imgs.Count }  # 直幅：排一列
    $rows = [Math]::Ceiling($imgs.Count / $cols)
    $gap = 8; $head = 40
    $sheet = New-Object System.Drawing.Bitmap(($cols * $tw + ($cols + 1) * $gap), ($head + $rows * $th + ($rows + 1) * $gap))
    $g = [System.Drawing.Graphics]::FromImage($sheet)
    $g.Clear([System.Drawing.Color]::FromArgb(24, 24, 24))
    $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
    $g.DrawString("LightCraft 美顏 $ver　$($p.Name)", $small, [System.Drawing.Brushes]::Gainsboro, $gap, 10)
    for ($i = 0; $i -lt $imgs.Count; $i++) {
        $x = $gap + ($i % $cols) * ($tw + $gap)
        $y = $head + $gap + [Math]::Floor($i / $cols) * ($th + $gap)
        $g.DrawImage($imgs[$i], $x, $y, $imgs[$i].Width, $imgs[$i].Height)
        $sz = $g.MeasureString($tiles[$i].label, $font)
        $bg = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(160, 0, 0, 0))
        $g.FillRectangle($bg, $x, $y, $sz.Width + 16, $sz.Height + 8)
        $g.DrawString($tiles[$i].label, $font, [System.Drawing.Brushes]::White, $x + 8, $y + 4)
    }
    $g.Dispose()
    $dst = Join-Path $out ([IO.Path]::GetFileNameWithoutExtension($p.Name) + ".jpg")
    $sheet.Save($dst, $jpeg, $qp)
    $sheet.Dispose()
    $imgs | ForEach-Object { $_.Dispose() }
}
Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
Write-Host ""
Write-Host "比較圖完成：$out" -ForegroundColor Green
if (-not $NoOpen) { Invoke-Item $out }
