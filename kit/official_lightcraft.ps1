# Shared official-install resolver and overlay operations. Windows PowerShell 5.1.
[CmdletBinding()]
param(
    [ValidateSet('Detect','Copy','Restore','Configure')][string]$Action='Detect',
    [string]$KitRoot=$PSScriptRoot,
    [string]$TargetDir,
    [switch]$Elevated
)
$ErrorActionPreference='Stop'

function Get-OfficialRegistryInstalls {
    foreach($root in @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKCU:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*')) {
        Get-ItemProperty $root -ErrorAction SilentlyContinue | Where-Object {
            $_.DisplayName -match '(?i)LightCraft' -and
            $_.DisplayName -notmatch '(?i)beauty|美顏|Loupedeck|Launcher' -and
            -not [string]::IsNullOrWhiteSpace($_.InstallLocation)
        }
    }
}
function Get-OfficialCandidates {
    param(
        [string[]]$ProgramRoots=@($env:ProgramFiles,$env:ProgramW6432,${env:ProgramFiles(x86)}),
        [object[]]$RegistryInstalls=@(Get-OfficialRegistryInstalls)
    )
    $list=New-Object 'System.Collections.Generic.List[string]'
    # Explicit requested priority, then environment variants, then uninstall records.
    $list.Add('C:\Program Files\ArtCraft\LightCraft')
    $list.Add('C:\Program Files\LightCraft')
    foreach($root in $ProgramRoots) {
        if(-not [string]::IsNullOrWhiteSpace($root)) {
            $list.Add((Join-Path $root 'ArtCraft\LightCraft'))
            $list.Add((Join-Path $root 'LightCraft'))
        }
    }
    foreach($entry in $RegistryInstalls) {
        if($entry.DisplayName -notmatch '(?i)LightCraft' -or
           $entry.DisplayName -match '(?i)beauty|美顏|Loupedeck|Launcher') { continue }
        $location=[Environment]::ExpandEnvironmentVariables(([string]$entry.InstallLocation).Trim().Trim('"'))
        if([string]::IsNullOrWhiteSpace($location)) { continue }
        if([IO.Path]::GetFileName($location) -ieq 'lightcraft.exe') { $location=Split-Path $location -Parent }
        $list.Add($location)
        $list.Add((Join-Path $location 'LightCraft'))
        $list.Add((Join-Path $location 'ArtCraft\LightCraft'))
    }
    $seen=New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    foreach($candidate in $list) {
        $candidate=$candidate.TrimEnd('\','/')
        if($seen.Add($candidate)) { $candidate }
    }
}
function Select-OfficialDirectory {
    param([string[]]$Candidates,[scriptblock]$ContainsExe={param($dir) Test-Path -LiteralPath (Join-Path $dir 'lightcraft.exe') -PathType Leaf})
    foreach($candidate in $Candidates) { if(& $ContainsExe $candidate) { return $candidate } }
    throw '找不到官方 LightCraft。已檢查 ArtCraft 新目錄、舊目錄、ProgramFiles 環境路徑及解除安裝登錄資訊；資料夾必須包含 lightcraft.exe。請先安裝官方版本。'
}
function Resolve-OfficialDirectory {
    param([version]$PreferredVersion)
    if(-not [string]::IsNullOrWhiteSpace($TargetDir)) {
        return Select-OfficialDirectory @([IO.Path]::GetFullPath($TargetDir))
    }
    $candidates=@(Get-OfficialCandidates)
    if($PreferredVersion) {
        foreach($candidate in $candidates) {
            $exe=Join-Path $candidate 'lightcraft.exe'
            if((Test-Path -LiteralPath $exe -PathType Leaf) -and (Get-ExeVersion $exe) -eq $PreferredVersion) {
                return $candidate
            }
        }
    }
    Select-OfficialDirectory $candidates
}
function Get-ExeVersion {
    param([string]$Path)
    $text=(Get-Item -LiteralPath $Path).VersionInfo.ProductVersion
    if($text -match '(\d+\.\d+\.\d+(?:\.\d+)?)') { return [version]$matches[1] }
    return $null
}
function Assert-LightCraftClosed {
    if(Get-Process -Name lightcraft -ErrorAction SilentlyContinue) {
        throw 'LightCraft 正在執行。請自行關閉 LightCraft 後再執行；本工具不會強制關閉程式。'
    }
}
function Test-Administrator {
    $identity=[Security.Principal.WindowsIdentity]::GetCurrent()
    (New-Object Security.Principal.WindowsPrincipal $identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}
function Read-LauncherText {
    param([string]$Path)
    $bytes=[IO.File]::ReadAllBytes($Path)
    if($bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191) {
        return [pscustomobject]@{Text=[Text.Encoding]::UTF8.GetString($bytes,3,$bytes.Length-3);Encoding=(New-Object Text.UTF8Encoding $true)}
    }
    try { $text=(New-Object Text.UTF8Encoding($false,$true)).GetString($bytes); $encoding=New-Object Text.UTF8Encoding $false }
    catch { $encoding=[Text.Encoding]::GetEncoding(950); $text=$encoding.GetString($bytes) }
    [pscustomobject]@{Text=$text;Encoding=$encoding}
}
function Save-BackedUpText {
    param([string]$Path,[string]$Text,[Text.Encoding]$Encoding=(New-Object Text.UTF8Encoding $false))
    if(Test-Path -LiteralPath $Path) {
        $bak=$Path+'.before-official-path.bak'
        if(!(Test-Path -LiteralPath $bak)) { Copy-Item -LiteralPath $Path -Destination $bak }
    }
    [IO.File]::WriteAllText($Path,$Text,$Encoding)
}
function Update-PythonLauncherText {
    param([string]$Text)
    # Older Bng launcher had a constant rather than Aom's lcexe.txt reader.
    $oldPattern='(?m)^LCEXE\s*=\s*r?["''][^\r\n]*["'']\s*\r?$'
    if($Text -match $oldPattern) {
        $reader=@'
def _official_lcexe():
    try:
        with open(os.path.join(HERE, "lcexe.txt"), encoding="utf-8-sig") as f:
            value = f.read().strip()
        if value and os.path.isfile(value):
            return value
    except OSError:
        pass
    roots = [r"C:\Program Files", os.environ.get("ProgramFiles", ""),
             os.environ.get("ProgramW6432", ""), os.environ.get("ProgramFiles(x86)", "")]
    for relative in (r"ArtCraft\LightCraft\lightcraft.exe", r"LightCraft\lightcraft.exe"):
        for root in roots:
            candidate = os.path.join(root, relative) if root else ""
            if candidate and os.path.isfile(candidate):
                return candidate
    raise FileNotFoundError("Official LightCraft not found; run the overlay kit's path configuration.")
LCEXE = _official_lcexe()
'@
        $Text=[regex]::Replace($Text,$oldPattern,[Text.RegularExpressions.MatchEvaluator]{param($m) $reader})
    }
    elseif($Text.Contains('"lcexe.txt"') -or $Text.Contains("'lcexe.txt'")) {
        $old='r"C:\Program Files\LightCraft\lightcraft.exe"'
        if(!$Text.Contains('C:\Program Files\ArtCraft\LightCraft\lightcraft.exe')) {
            $Text=$Text.Replace($old,'r"C:\Program Files\ArtCraft\LightCraft\lightcraft.exe", '+$old)
        }
    }
    else { throw '無法辨識 Loupedeck Python 啟動器，為避免破壞現有設定，已停止。' }
    if(!$Text.Contains('Loupedeck2.exe')) {
        $anchor='    env = dict(os.environ,'
        if(!$Text.Contains($anchor)) { throw '找不到橋接啟動位置，無法安全保留關閉官方 Loupedeck 的步驟。' }
        $stop=@'
    # Free the hardware before starting the bridge (no LightCraft process is closed).
    for im in ("LoupedeckConfig.exe", "Loupedeck2.exe"):
        subprocess.run(["taskkill", "/F", "/IM", im], capture_output=True, creationflags=NOWIN)
    time.sleep(1)
'@
        $Text=$Text.Replace($anchor,$stop+"`r`n"+$anchor)
    }
    $Text
}
function Update-BridgeText {
    param([string]$Text,[string]$Exe)
    $pattern='(?im)^set\s+"LCEXE=[^\r\n]*"\s*\r?$'
    if($Text -notmatch $pattern) { throw '無法辨識 start_bridge.bat 的 LCEXE 設定，已停止。' }
    $replacement='set "LCEXE='+$Exe+'"'
    if(!$Text.Contains('lcexe.txt')) { $replacement+="`r`n"+'if exist "%DIR%\lcexe.txt" set /p LCEXE=<"%DIR%\lcexe.txt"' }
    $Text=[regex]::Replace($Text,$pattern,[Text.RegularExpressions.MatchEvaluator]{param($m) $replacement})
    if(!$Text.Contains('Loupedeck2.exe')) { throw 'start_bridge.bat 缺少官方 Loupedeck 關閉步驟，未修改。' }
    $Text
}
function Update-LauncherConfigText {
    param([string]$Text,[string]$Exe)
    $j=$Text | ConvertFrom-Json
    # The real bridge uses lightcraft.exe nested in the lightcraft object.
    if($j.PSObject.Properties['lightcraft'] -and $j.lightcraft -is [pscustomobject]) {
        $j.lightcraft | Add-Member -NotePropertyName exe -NotePropertyValue $Exe -Force
    }
    elseif($j.PSObject.Properties['exe']) {
        $j | Add-Member -NotePropertyName exe -NotePropertyValue $Exe -Force
    }
    else { throw '無法辨識 config.json 的 LightCraft 設定區，未修改現有按鍵對應。' }
    $j | ConvertTo-Json -Depth 100
}
function Set-OfficialLauncher {
    param([string]$Directory,[string]$ProfileDirectory=$env:USERPROFILE,
          [string]$DesktopDirectory=[Environment]::GetFolderPath('Desktop'))
    $ld=Join-Path $ProfileDirectory 'LoupedeckLightCraft'
    if(!(Test-Path -LiteralPath $ld -PathType Container)) { throw "找不到 Loupedeck 啟動器資料夾：$ld。請先安裝 Loupedeck 控制套件。" }
    $exe=Join-Path $Directory 'lightcraft.exe'
    # Validate all edits before writing. Existing mappings are preserved.
    $edits=New-Object 'System.Collections.Generic.List[object]'
    $launcher=Join-Path $ld 'lc_launcher.py'
    if(Test-Path -LiteralPath $launcher) {
        $file=Read-LauncherText $launcher
        $edits.Add([pscustomobject]@{Path=$launcher;Text=(Update-PythonLauncherText $file.Text);Encoding=$file.Encoding})
    }
    $bridge=Join-Path $ld 'start_bridge.bat'
    if(Test-Path -LiteralPath $bridge) {
        $file=Read-LauncherText $bridge
        $edits.Add([pscustomobject]@{Path=$bridge;Text=(Update-BridgeText $file.Text $exe);Encoding=$file.Encoding})
    }
    $config=Join-Path $ld 'config.json'
    if(Test-Path -LiteralPath $config) {
        $updated=Update-LauncherConfigText ([IO.File]::ReadAllText($config)) $exe
        $edits.Add([pscustomobject]@{Path=$config;Text=$updated;Encoding=(New-Object Text.UTF8Encoding $false)})
    }
    # Aom's wscript -> VBS -> Python shortcut already follows lcexe.txt.
    # Bng's old standalone desktop BAT must delegate to the updated bridge BAT.
    $standalone=Join-Path $DesktopDirectory 'LightCraft  Start.bat'
    if(Test-Path -LiteralPath $standalone) {
        $text="@echo off`r`nchcp 950 >nul`r`ncall `"%USERPROFILE%\LoupedeckLightCraft\start_bridge.bat`"`r`nexit /b %ERRORLEVEL%`r`n"
        $edits.Add([pscustomobject]@{Path=$standalone;Text=$text;Encoding=[Text.Encoding]::GetEncoding(950)})
    }
    foreach($edit in $edits) { Save-BackedUpText $edit.Path $edit.Text $edit.Encoding }
    Save-BackedUpText (Join-Path $ld 'lcexe.txt') $exe
    Write-Host "已設定 Loupedeck 啟動目標：$exe"
    Write-Host '桌面 Loupedeck 啟動器及使用者資料夾內啟動器會使用此路徑；控制埠仍為 7980。'
    Write-Host '原設定保留為 .before-official-path.bak。沒有啟動或關閉任何程式。'
    Write-Host '之後啟動橋接時，仍會關閉 Loupedeck2 官方軟體以釋放硬體。'
}
function Invoke-OfficialAction {
    $source=Join-Path ([IO.Path]::GetFullPath($KitRoot)) 'lightcraft.exe'
    $version=if(Test-Path -LiteralPath $source -PathType Leaf) { Get-ExeVersion $source }
    $dir=Resolve-OfficialDirectory -PreferredVersion $version
    $exe=Join-Path $dir 'lightcraft.exe'
    if($Action -eq 'Detect') { Write-Host $dir; return 0 }
    if($Action -eq 'Configure') {
        $matched=$false
        if(Test-Path -LiteralPath $source -PathType Leaf) {
            $expected=(Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash
            $candidates=if($TargetDir) { @($dir) } else { @(Get-OfficialCandidates) }
            foreach($candidate in $candidates) {
                $candidateExe=Join-Path $candidate 'lightcraft.exe'
                if(!(Test-Path -LiteralPath $candidateExe -PathType Leaf)) { continue }
                if((Get-FileHash -LiteralPath $candidateExe -Algorithm SHA256 -ErrorAction SilentlyContinue).Hash -eq $expected) {
                    $dir=$candidate
                    $matched=$true
                    break
                }
            }
        }
        Set-OfficialLauncher $dir
        if(!$matched) {
            Write-Warning '官方目錄中的程式與此套件的美顏版不同。若要用此套件的美顏功能，請先確認官方版本與套件相同，再執行「複製到官方目錄.bat」。'
        }
        return 0
    }
    if(!$version) { throw '套件內的 lightcraft.exe 不存在或無法辨識版本。' }
    $backup=$exe+".official.$version.bak"
    if($Action -eq 'Restore' -and !(Test-Path -LiteralPath $backup -PathType Leaf)) { throw "找不到此安裝目錄的備份：$backup。" }
    Assert-LightCraftClosed
    if(!(Test-Administrator)) {
        if($Elevated) { throw '沒有取得系統管理員權限，已停止。' }
        $arguments='-NoProfile -ExecutionPolicy Bypass -File "'+$PSCommandPath+'" -Action '+$Action+' -KitRoot "'+([IO.Path]::GetFullPath($KitRoot)).TrimEnd('\')+'" -TargetDir "'+$dir+'" -Elevated'
        $p=Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList $arguments -Verb RunAs -Wait -PassThru
        if($p.ExitCode -eq 0) { Write-Host '管理員作業已完成。' }
        else { Write-Host '管理員作業未完成，請檢查管理員視窗的錯誤訊息。' -ForegroundColor Yellow }
        return $p.ExitCode
    }
    Assert-LightCraftClosed
    Write-Host "官方目錄：$dir"
    if($Action -eq 'Copy') {
        $installed=Get-ExeVersion $exe
        Write-Host "目前版本：$installed；套件美顏版：$version"
        if($installed -ne $version) {
            throw "請先安裝同版本的官方 LightCraft $version，再套用此美顏版。"
        }
        if(!(Test-Path -LiteralPath $backup)) {
            Copy-Item -LiteralPath $exe -Destination $backup
            Write-Host "已備份目前版本：$backup"
        }
        $runtime=Join-Path $KitRoot 'reflection-v3'
        $destination=Join-Path $dir 'reflection-v3'
        foreach($component in @('python.exe','remove.py','model.onnx','packages\onnxruntime\capi\onnxruntime.dll')) {
            if(!(Test-Path -LiteralPath (Join-Path $runtime $component) -PathType Leaf)) {
                throw "去反射套件缺少檔案：$component"
            }
        }
        if(!(Test-Path -LiteralPath $destination)) {
            $stage=$destination+'.staging-'+[guid]::NewGuid().ToString('N')
            Copy-Item -LiteralPath $runtime -Destination $stage -Recurse
            [IO.Directory]::Move($stage,$destination)
        }
        foreach($component in @('python.exe','remove.py','model.onnx','packages\onnxruntime\capi\onnxruntime.dll')) {
            $expected=(Get-FileHash -LiteralPath (Join-Path $runtime $component)).Hash
            if((Get-FileHash -LiteralPath (Join-Path $destination $component)).Hash -ne $expected) {
                throw "既有的去反射元件版本不同：$component"
            }
        }
        if((Get-FileHash -LiteralPath $exe).Hash -eq (Get-FileHash -LiteralPath $source).Hash) {
            Write-Host '此安裝目錄已套用本美顏版。'
            return 0
        }
        Copy-Item -LiteralPath $source -Destination $exe -Force
        Write-Host '完成，已複製美顏版到偵測到的官方目錄。'
    }
    else {
        if((Get-ExeVersion $exe) -ne $version -or (Get-ExeVersion $backup) -ne $version) {
            throw "目前安裝與備份都必須為 $version 才能還原。"
        }
        Copy-Item -LiteralPath $backup -Destination $exe -Force
        Write-Host "已從同版本備份還原：$backup"
    }
    return 0
}
# Dot-sourcing is only for tests; no action is run in that case.
if($MyInvocation.InvocationName -ne '.') {
    try { exit ([int](Invoke-OfficialAction)) }
    catch { Write-Host "錯誤：$_" -ForegroundColor Red; exit 1 }
}
