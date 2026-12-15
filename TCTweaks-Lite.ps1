#Requires -Version 5.1
<#
  TC Tweaks - Windows 11 performance / gaming optimizer
  Every option is an on/off switch that applies instantly. Original values are saved
  before anything changes, so switching off (or "Undo all") puts your PC back how it was.
#>

param([switch]$Updated)

$AppVersion = '1.5.0'

# Paste the web address of the newest TCTweaks.ps1 between the quotes to turn on auto-update.
$UpdateUrl = 'https://raw.githubusercontent.com/TC-Tweaks/TC-tweaks-Extreme/refs/heads/main/tweaks/TCTweaks-Lite.ps1'

# Which edition this file is: 'Pro' (everything) or 'Lite' (fewer tweaks and tools).
$Edition = 'Lite'

# Lemon Squeezy product ID. When this is filled in, a purchase code is needed to use the app.
# Blank = no login (use this for your own testing copy).
$LicenseProductId = ''

# ---------- Self-elevate (tweaks need admin rights) ----------
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Start-Process powershell.exe -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    exit
}

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()
$ErrorActionPreference = 'Stop'

# ---------- Custom on/off switch control ----------
if (-not ('ToggleSwitch' -as [type])) {
Add-Type -ReferencedAssemblies 'System.Windows.Forms', 'System.Drawing' -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Windows.Forms;

public class ToggleSwitch : Control
{
    private bool _on;
    public event EventHandler Toggled;

    public bool On
    {
        get { return _on; }
        set { if (_on != value) { _on = value; Invalidate(); } }
    }

    public ToggleSwitch()
    {
        Width = 54; Height = 28;
        Cursor = Cursors.Hand;
        SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint |
                 ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
    }

    protected override void OnClick(EventArgs e)
    {
        base.OnClick(e);
        if (!Enabled) return;
        _on = !_on;
        Invalidate();
        if (Toggled != null) Toggled(this, EventArgs.Empty);
    }

    protected override void OnPaint(PaintEventArgs e)
    {
        Graphics g = e.Graphics;
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.Clear(Parent != null ? Parent.BackColor : BackColor);
        Color track = _on ? Color.FromArgb(46, 184, 114) : Color.FromArgb(62, 78, 115);
        if (!Enabled) track = Color.FromArgb(40, 52, 80);
        int h = Height - 1;
        int w = Width - 1;
        using (GraphicsPath path = new GraphicsPath())
        {
            path.AddArc(0, 0, h, h, 90, 180);
            path.AddArc(w - h, 0, h, h, 270, 180);
            path.CloseFigure();
            using (SolidBrush b = new SolidBrush(track)) { g.FillPath(b, path); }
        }
        int d = h - 6;
        int x = _on ? w - d - 3 : 3;
        using (SolidBrush k = new SolidBrush(Color.White)) { g.FillEllipse(k, x, 3, d, d); }
    }
}
'@
}

# ---------- Storage for original values ----------
$DataDir    = Join-Path $env:LOCALAPPDATA 'PCTweaker'
$BackupFile = Join-Path $DataDir 'backup.json'
New-Item -ItemType Directory -Force -Path $DataDir | Out-Null
$GuidRx = '([0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12})'
$BalancedGuid = '381b4222-f694-41f0-9685-ff5bb260df2e'

# ---------- Auto-update ----------
# Every time the app opens it checks $UpdateUrl (at the top of this file). If the file there
# has a higher AppVersion, this copy replaces itself and restarts. Blank = auto-update off.
function Invoke-SelfUpdate {
    try {
        $url = $UpdateUrl
        if (-not $url) {
            $cfg = Join-Path (Split-Path -Parent $PSCommandPath) 'update-url.txt'
            if (Test-Path $cfg) { $url = (Get-Content $cfg -Raw).Trim() }
        }
        if ($url -notmatch '^https://') { return }
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $tmp = Join-Path $env:TEMP 'TCTweaks.update.ps1'
        Invoke-WebRequest -Uri $url -OutFile $tmp -UseBasicParsing -TimeoutSec 8
        $txt = Get-Content $tmp -Raw
        if ($txt -match "AppVersion\s*=\s*'([0-9.]+)'") { $remote = $Matches[1] } else { return }
        if ([version]$remote -le [version]$AppVersion) { Remove-Item $tmp -Force -ErrorAction SilentlyContinue; return }
        # keep this copy's own settings (update address, product ID) inside the new version
        foreach ($name in @('UpdateUrl', 'LicenseProductId')) {
            $val = Get-Variable -Name $name -ValueOnly
            if ($val) {
                $pattern = "(?m)^(\`$$name\s*=\s*)'[^']*'"
                $txt = [regex]::Replace($txt, $pattern, { param($m) $m.Groups[1].Value + "'" + $val + "'" })
            }
        }
        Set-Content -Path $tmp -Value $txt -Encoding UTF8
        # only install the download if it is a valid PowerShell script
        $parseErrors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($tmp, [ref]$null, [ref]$parseErrors)
        if ($parseErrors -and $parseErrors.Count -gt 0) { return }
        Copy-Item -Path $tmp -Destination $PSCommandPath -Force
        Remove-Item $tmp -Force -ErrorAction SilentlyContinue
        Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Updated"
        exit
    } catch { }   # offline or blocked: carry on with the current version
}
Invoke-SelfUpdate

function Load-Backup {
    $b = @{ Reg = @{}; Svc = @{}; Tasks = @{}; Power = $null }
    if (Test-Path $BackupFile) {
        $j = Get-Content $BackupFile -Raw | ConvertFrom-Json
        foreach ($e in @($j.Reg)) { if ($e) { $b.Reg["$($e.Path)|$($e.Name)"] = $e } }
        foreach ($e in @($j.Svc)) { if ($e) { $b.Svc[$e.Name] = $e } }
        foreach ($e in @($j.Tasks)) { if ($e) { $b.Tasks["$($e.Path)$($e.Name)"] = $e } }
        $b.Power = $j.Power
    }
    return $b
}
function Save-Backup($b) {
    @{ Reg = @($b.Reg.Values); Svc = @($b.Svc.Values); Tasks = @($b.Tasks.Values); Power = $b.Power } |
        ConvertTo-Json -Depth 5 | Set-Content -Path $BackupFile -Encoding UTF8
}

# ---------- Registry / service / power helpers ----------
function Get-RegState($path, $name) {
    $item = Get-ItemProperty -Path $path -Name $name -ErrorAction SilentlyContinue
    if ($null -ne $item -and $null -ne $item.PSObject.Properties[$name]) {
        $kind = (Get-Item -Path $path).GetValueKind($name).ToString()
        return [pscustomobject]@{ Path = $path; Name = $name; Existed = $true; Value = $item.$name; Kind = $kind }
    }
    return [pscustomobject]@{ Path = $path; Name = $name; Existed = $false; Value = $null; Kind = $null }
}
function Set-Reg($path, $name, $value, $kind) {
    if (-not (Test-Path $path)) { New-Item -Path $path -Force | Out-Null }
    Set-ItemProperty -Path $path -Name $name -Value $value -Type $kind -Force
}
function Restore-Reg($e) {
    if ($e.Existed) { Set-Reg $e.Path $e.Name $e.Value $e.Kind }
    else { Remove-ItemProperty -Path $e.Path -Name $e.Name -ErrorAction SilentlyContinue }
}
function Get-SvcStart($name) {
    return (Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Services\$name" -ErrorAction SilentlyContinue).Start
}
function Set-SvcMode($name, $mode) { sc.exe config $name start= $mode | Out-Null }
function Svc-Exists($name) { return [bool](Get-Service -Name $name -ErrorAction SilentlyContinue) }
function Task-Exists($t) { return [bool](Get-ScheduledTask -TaskPath $t.Path -TaskName $t.Name -ErrorAction SilentlyContinue) }

function Get-ActiveScheme {
    if ((powercfg /getactivescheme | Out-String) -match $GuidRx) { return $Matches[1] }
    return $null
}
function Set-PerformancePlan {
    $g = $null
    if ((powercfg /list | Out-String) -match "$GuidRx\s+\(Ultimate Performance\)") { $g = $Matches[1] }
    if (-not $g) {
        $out = powercfg -duplicatescheme e9a42b02-d5df-448d-aa00-03f14749eb61 2>&1 | Out-String
        if ($out -match $GuidRx) { $g = $Matches[1] }
    }
    if (-not $g) { $g = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c' }   # High performance fallback
    powercfg /setactive $g | Out-Null
}

# ---------- Tweak catalogue ----------
# Items: P=path N=name V=value when ON, D=value when OFF (no saved original), K=type ($null D = delete)
$G = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games'
$SP = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
$CD = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
# Network adapters that have an IP address (for the "turn off Nagle" tweak)
$NagleItems = @()
$ifRoot = 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces'
if (Test-Path $ifRoot) {
    foreach ($k in (Get-ChildItem -Path $ifRoot -ErrorAction SilentlyContinue)) {
        $ifPath = "$ifRoot\$($k.PSChildName)"
        $pr = Get-ItemProperty -Path $ifPath -ErrorAction SilentlyContinue
        $ip = @($pr.IPAddress) | Where-Object { $_ -and $_ -ne '0.0.0.0' }
        if ($pr.DhcpIPAddress -or $ip) {
            $NagleItems += @{P=$ifPath; N='TcpAckFrequency'; V=1; D=$null; K='DWord'}
            $NagleItems += @{P=$ifPath; N='TCPNoDelay';      V=1; D=$null; K='DWord'}
        }
    }
}
$Tweaks = @(
    # ---------------- POWER ----------------
    @{ Cat='Power'; Name='Max performance power mode'; Rec=$true; Type='power'
       Desc='Keeps your CPU at full speed instead of saving power. (Uses more battery on laptops.)' },

    # ---------------- GAMING ----------------
    @{ Cat='Gaming'; Name='Game Mode'; Rec=$true; Type='reg'
       Desc='Tells Windows to give priority to the game you are playing.'
       Items=@(
         @{P='HKCU:\Software\Microsoft\GameBar'; N='AutoGameModeEnabled'; V=1; D=0; K='DWord'},
         @{P='HKCU:\Software\Microsoft\GameBar'; N='AllowAutoGameMode';    V=1; D=0; K='DWord'}) },

    @{ Cat='Gaming'; Name='Stop background game recording'; Rec=$true; Type='reg'
       Desc='Stops hidden Xbox recording that can cost a few FPS. Screenshots still work.'
       Items=@(
         @{P='HKCU:\System\GameConfigStore'; N='GameDVR_Enabled'; V=0; D=1; K='DWord'},
         @{P='HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR'; N='AppCaptureEnabled'; V=0; D=1; K='DWord'}) },

    @{ Cat='Gaming'; Name='Stop Game Bar pop-ups'; Rec=$true; Type='reg'
       Desc='Stops the Xbox Game Bar tips and "press Win+G" pop-ups that appear over games.'
       Items=@(
         @{P='HKCU:\Software\Microsoft\GameBar'; N='ShowStartupPanel';          V=0; D=1; K='DWord'},
         @{P='HKCU:\Software\Microsoft\GameBar'; N='UseNexusForGameBarEnabled'; V=0; D=1; K='DWord'}) },

    @{ Cat='Gaming'; Name='Prioritise games'; Rec=$true; Type='reg'
       Desc='Gives games more CPU, GPU and disk priority than background tasks.'
       Items=@(
         @{P=$G; N='GPU Priority';         V=8;      D=8;        K='DWord'},
         @{P=$G; N='Priority';             V=6;      D=2;        K='DWord'},
         @{P=$G; N='Scheduling Category';  V='High'; D='Medium'; K='String'},
         @{P=$G; N='SFIO Priority';        V='High'; D='Normal'; K='String'}) },

    @{ Cat='Gaming'; Name='Stop CPU throttling'; Rec=$true; Restart=$true; Type='reg'
       Desc='Stops Windows slowing down apps it thinks are in the background. Best on desktops.'
       Items=@( @{P='HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerThrottling'; N='PowerThrottlingOff'; V=1; D=$null; K='DWord'} ) },

    @{ Cat='Gaming'; Name='Boost the app you are using'; Advanced=$true; Restart=$true; Type='reg'
       Desc='Gives the window in front more CPU time than background tasks. Test it in your game.'
       Items=@( @{P='HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl'; N='Win32PrioritySeparation'; V=38; D=2; K='DWord'} ) },

    @{ Cat='Gaming'; Name='Faster graphics scheduling'; Advanced=$true; Restart=$true; Type='reg'
       Desc='Can lower latency on newer graphics cards, but may cause stutter on some. Test it.'
       Items=@( @{P='HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers'; N='HwSchMode'; V=2; D=1; K='DWord'} ) },

    @{ Cat='Gaming'; Name='Turn off fullscreen optimizations'; Advanced=$true; Type='reg'
       Desc='Some games run smoother in true fullscreen, others worse. Test it per game.'
       Items=@(
         @{P='HKCU:\System\GameConfigStore'; N='GameDVR_FSEBehaviorMode';              V=2; D=$null; K='DWord'},
         @{P='HKCU:\System\GameConfigStore'; N='GameDVR_HonorUserFSEBehaviorMode';     V=1; D=$null; K='DWord'},
         @{P='HKCU:\System\GameConfigStore'; N='GameDVR_DXGIHonorFSEWindowsCompatible'; V=1; D=$null; K='DWord'},
         @{P='HKCU:\System\GameConfigStore'; N='GameDVR_EFSEFeatureFlags';             V=0; D=$null; K='DWord'}) },

    @{ Cat='Gaming'; Name='Windows timer boost'; Advanced=$true; Restart=$true; Type='reg'
       Desc='Lets games request a finer system timer. Can smooth frame pacing and lower input delay.'
       Items=@( @{P='HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\kernel'; N='GlobalTimerResolutionRequests'; V=1; D=$null; K='DWord'} ) },

    @{ Cat='Gaming'; Name='Fix flicker and stutter (disable MPO)'; Advanced=$true; Restart=$true; Type='reg'
       Desc='Turns off Multi-Plane Overlay. Fixes black flicker and stutter on some graphics cards.'
       Items=@( @{P='HKLM:\SOFTWARE\Microsoft\Windows\Dwm'; N='OverlayTestMode'; V=5; D=$null; K='DWord'} ) },

    @{ Cat='Gaming'; Name='Block notification pop-ups'; Type='reg'
       Desc='No Windows notification banners popping up over your game.'
       Items=@( @{P='HKCU:\Software\Microsoft\Windows\CurrentVersion\PushNotifications'; N='ToastEnabled'; V=0; D=1; K='DWord'} ) },

    @{ Cat='Gaming'; Name='Optimise windowed and borderless games'; Rec=$true; Type='reg'
       Desc='Lets Windows use a faster display path for games in windowed mode. Lower delay, smoother frames.'
       Items=@( @{P='HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'; N='DirectXUserGlobalSettings'; V='SwapEffectUpgradeEnable=1;VRROptimizeEnable=1;'; D=$null; K='String'} ) },

    @{ Cat='Gaming'; Name='Turn off Game Bar completely'; Restart=$true; Type='reg'
       Desc='Switches off the Xbox Game Bar and its recording features entirely. Win+G stops working.'
       Items=@( @{P='HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR'; N='AllowGameDVR'; V=0; D=$null; K='DWord'} ) },

    # ---------------- MOUSE / KEYBOARD / USB ----------------
    @{ Cat='Input'; Name='Turn off mouse acceleration'; Rec=$true; Restart=$true; Type='reg'
       Desc='Your cursor moves the same distance however fast you move the mouse. Better aim.'
       Items=@(
         @{P='HKCU:\Control Panel\Mouse'; N='MouseSpeed';      V='0'; D='1';  K='String'},
         @{P='HKCU:\Control Panel\Mouse'; N='MouseThreshold1'; V='0'; D='6';  K='String'},
         @{P='HKCU:\Control Panel\Mouse'; N='MouseThreshold2'; V='0'; D='10'; K='String'}) },

    @{ Cat='Input'; Name='Stop Sticky Keys pop-ups'; Rec=$true; Type='reg'
       Desc='No more pop-up when you tap Shift five times or hold a key in the middle of a game.'
       Items=@(
         @{P='HKCU:\Control Panel\Accessibility\StickyKeys';       N='Flags'; V='506'; D='510'; K='String'},
         @{P='HKCU:\Control Panel\Accessibility\Keyboard Response'; N='Flags'; V='122'; D='126'; K='String'},
         @{P='HKCU:\Control Panel\Accessibility\ToggleKeys';       N='Flags'; V='58';  D='62';  K='String'}) },

    @{ Cat='Input'; Name='Keep USB devices awake'; Advanced=$true; Restart=$true; Type='reg'
       Desc='Stops Windows powering down USB mice, keyboards and headsets to save energy.'
       Items=@( @{P='HKLM:\SYSTEM\CurrentControlSet\Services\USB'; N='DisableSelectiveSuspend'; V=1; D=$null; K='DWord'} ) },

    @{ Cat='Input'; Name='Faster key repeat delay'; Restart=$true; Type='reg'
       Desc='Held keys start repeating sooner. Movement keys feel more responsive.'
       Items=@( @{P='HKCU:\Control Panel\Keyboard'; N='KeyboardDelay'; V='0'; D='1'; K='String'} ) },

    # ---------------- NETWORK ----------------
    @{ Cat='Network'; Name='Stop sharing updates with other PCs'; Rec=$true; Type='reg'
       Desc='Windows will no longer use your internet to upload updates to strangers. Saves bandwidth.'
       Items=@( @{P='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DeliveryOptimization\Config'; N='DODownloadMode'; V=0; D=$null; K='DWord'} ) },

    @{ Cat='Network'; Name='Network and multimedia boost'; Advanced=$true; Restart=$true; Type='reg'
       Desc='Removes Windows network throttling and reserves less CPU for background media.'
       Items=@(
         @{P=$SP; N='NetworkThrottlingIndex'; V=-1; D=10; K='DWord'},
         @{P=$SP; N='SystemResponsiveness';   V=0;  D=20; K='DWord'}) },

    @{ Cat='Network'; Name='Lower network delay (turn off Nagle)'; Advanced=$true; Restart=$true; Type='reg'
       Desc='Sends small packets immediately. Helps TCP games (many MMOs); little effect on most shooters.'
       Items=$NagleItems },

    # ---------------- SPEED ----------------
    @{ Cat='Speed'; Name='Faster menus'; Rec=$true; Type='reg'
       Desc='Menus open instantly instead of after a short delay.'
       Items=@( @{P='HKCU:\Control Panel\Desktop'; N='MenuShowDelay'; V='0'; D='400'; K='String'} ) },

    @{ Cat='Speed'; Name='No startup delay'; Rec=$true; Type='reg'
       Desc='Your startup apps launch straight away instead of waiting a few seconds.'
       Items=@( @{P='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Serialize'; N='StartupDelayInMSec'; V=0; D=$null; K='DWord'} ) },

    @{ Cat='Speed'; Name='Block apps running in the background'; Rec=$true; Type='reg'
       Desc='Store apps stop using CPU and memory when closed. They will not notify you while closed.'
       Items=@( @{P='HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications'; N='GlobalUserDisabled'; V=1; D=0; K='DWord'} ) },

    @{ Cat='Speed'; Name='Turn off Fast Startup'; Advanced=$true; Restart=$true; Type='reg'
       Desc='Makes Shut down a true shutdown. Can fix driver glitches, but boot may be a bit slower.'
       Items=@( @{P='HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power'; N='HiberbootEnabled'; V=0; D=1; K='DWord'} ) },

    @{ Cat='Speed'; Name='Turn off Widgets'; Restart=$true; Type='reg'
       Desc='Stops the Widgets panel and its background processes. Frees memory and CPU.'
       Items=@( @{P='HKLM:\SOFTWARE\Policies\Microsoft\Dsh'; N='AllowNewsAndInterests'; V=0; D=$null; K='DWord'} ) },

    @{ Cat='Speed'; Name='Stop Edge running in the background'; Restart=$true; Type='reg'
       Desc='Edge stops pre-loading and staying active after you close it. Frees memory.'
       Items=@(
         @{P='HKLM:\SOFTWARE\Policies\Microsoft\Edge'; N='StartupBoostEnabled';   V=0; D=$null; K='DWord'},
         @{P='HKLM:\SOFTWARE\Policies\Microsoft\Edge'; N='BackgroundModeEnabled'; V=0; D=$null; K='DWord'}) },

    @{ Cat='Speed'; Name='Stop background telemetry tasks'; Rec=$true; Type='task'
       Desc='Turns off Windows scheduled data-collection jobs that cause random CPU and disk spikes.'
       Tasks=@(
         @{Path='\Microsoft\Windows\Application Experience\'; Name='Microsoft Compatibility Appraiser'},
         @{Path='\Microsoft\Windows\Application Experience\'; Name='ProgramDataUpdater'},
         @{Path='\Microsoft\Windows\Customer Experience Improvement Program\'; Name='Consolidator'},
         @{Path='\Microsoft\Windows\Customer Experience Improvement Program\'; Name='UsbCeip'}) },

    @{ Cat='Speed'; Name='Keep Windows core in RAM'; Advanced=$true; Restart=$true; Type='reg'
       Desc='Stops Windows swapping its own core to disk. Only for PCs with 16 GB of RAM or more.'
       Items=@( @{P='HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management'; N='DisablePagingExecutive'; V=1; D=0; K='DWord'} ) },

    @{ Cat='Speed'; Name='Faster shutdown'; Restart=$true; Type='reg'
       Desc='Windows waits less time for stuck apps and services to close when you shut down.'
       Items=@(
         @{P='HKLM:\SYSTEM\CurrentControlSet\Control'; N='WaitToKillServiceTimeout'; V='2000'; D='5000';  K='String'},
         @{P='HKCU:\Control Panel\Desktop';            N='WaitToKillAppTimeout';     V='5000'; D='20000'; K='String'},
         @{P='HKCU:\Control Panel\Desktop';            N='HungAppTimeout';           V='2000'; D='5000';  K='String'}) },

    # ---------------- LOOK AND FEEL ----------------
    @{ Cat='Look'; Name='Turn off transparency'; Type='reg'
       Desc='Removes the see-through blur effect. Saves a little graphics power on weaker PCs.'
       Items=@( @{P='HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'; N='EnableTransparency'; V=0; D=1; K='DWord'} ) },

    @{ Cat='Look'; Name='Turn off animations'; Restart=$true; Type='reg'
       Desc='Windows open, close and minimise instantly. Feels snappier.'
       Items=@(
         @{P='HKCU:\Control Panel\Desktop\WindowMetrics'; N='MinAnimate'; V='0'; D='1'; K='String'},
         @{P='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; N='TaskbarAnimations'; V=0; D=1; K='DWord'}) },

    @{ Cat='Look'; Name='Show file extensions'; Restart=$true; Type='reg'
       Desc='Shows .exe, .jpg and .txt on file names so you can spot fake files.'
       Items=@( @{P='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; N='HideFileExt'; V=0; D=1; K='DWord'} ) },

    @{ Cat='Look'; Name='Turn off search highlights'; Restart=$true; Type='reg'
       Desc='Removes the daily doodles and trending pictures from the search box.'
       Items=@( @{P='HKCU:\Software\Microsoft\Windows\CurrentVersion\SearchSettings'; N='IsDynamicSearchBoxEnabled'; V=0; D=1; K='DWord'} ) },

    # ---------------- PRIVACY AND CLUTTER ----------------
    @{ Cat='Privacy'; Name='Stop Windows tips, ads and suggestions'; Type='reg'
       Desc='Removes suggested apps, tips and promotions from Start, Settings and the lock screen.'
       Items=@(
         @{P=$CD; N='SubscribedContent-338388Enabled'; V=0; D=1; K='DWord'},
         @{P=$CD; N='SubscribedContent-338389Enabled'; V=0; D=1; K='DWord'},
         @{P=$CD; N='SubscribedContent-310093Enabled'; V=0; D=1; K='DWord'},
         @{P=$CD; N='SubscribedContent-353694Enabled'; V=0; D=1; K='DWord'},
         @{P=$CD; N='SubscribedContent-353696Enabled'; V=0; D=1; K='DWord'},
         @{P=$CD; N='SystemPaneSuggestionsEnabled';    V=0; D=1; K='DWord'},
         @{P=$CD; N='SilentInstalledAppsEnabled';      V=0; D=1; K='DWord'}) },

    @{ Cat='Privacy'; Name='Turn off advertising ID'; Type='reg'
       Desc='Stops apps using a personal ID to show you targeted ads.'
       Items=@( @{P='HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo'; N='Enabled'; V=0; D=1; K='DWord'} ) },

    @{ Cat='Privacy'; Name='Stop web results in Start search'; Restart=$true; Type='reg'
       Desc='Searching from Start only looks at your PC, not the web. Faster and cleaner.'
       Items=@( @{P='HKCU:\Software\Policies\Microsoft\Windows\Explorer'; N='DisableSearchBoxSuggestions'; V=1; D=$null; K='DWord'} ) },

    @{ Cat='Privacy'; Name='Turn off activity history'; Restart=$true; Type='reg'
       Desc='Windows stops recording the apps and files you open to build a timeline.'
       Items=@(
         @{P='HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'; N='EnableActivityFeed';    V=0; D=$null; K='DWord'},
         @{P='HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'; N='PublishUserActivities'; V=0; D=$null; K='DWord'},
         @{P='HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'; N='UploadUserActivities';  V=0; D=$null; K='DWord'}) },

    @{ Cat='Privacy'; Name='Turn off location service'; Type='svc'
       Desc='Stops the Windows location service so apps cannot track where you are.'
       Svcs=@( @{N='lfsvc'; T='disabled'; D='demand'} ) },

    # ---------------- BACKGROUND SERVICES ----------------
    @{ Cat='Services'; Name='Stop Windows telemetry'; Rec=$true; Type='svc'
       Desc='Stops Windows collecting and sending usage data in the background.'
       Svcs=@( @{N='DiagTrack'; T='disabled'; D='auto'}, @{N='dmwappushservice'; T='demand'; D='demand'} ) },

    @{ Cat='Services'; Name='Stop crash report sending'; Rec=$true; Type='svc'
       Desc='Windows stops packaging and sending error reports after a crash.'
       Svcs=@( @{N='WerSvc'; T='demand'; D='demand'} ) },

    @{ Cat='Services'; Name='Turn off unused services'; Rec=$true; Type='svc'
       Desc='Switches off maps downloads, retail demo and fax services that most PCs never use.'
       Svcs=@( @{N='MapsBroker'; T='demand'; D='delayed-auto'}, @{N='RetailDemo'; T='demand'; D='demand'}, @{N='Fax'; T='demand'; D='demand'} ) },

    @{ Cat='Services'; Name='Turn off Superfetch (SSD only)'; Advanced=$true; Type='svc'
       Desc='Helps on SSDs. If you have a hard drive, leave this off: apps may open slower.'
       Svcs=@( @{N='SysMain'; T='disabled'; D='auto'} ) },

    @{ Cat='Services'; Name='Turn off search indexing'; Advanced=$true; Type='svc'
       Desc='Less disk and CPU use, but searching for files becomes slower.'
       Svcs=@( @{N='WSearch'; T='disabled'; D='delayed-auto'} ) },

    @{ Cat='Services'; Name='Turn off printing (only if you have no printer)'; Advanced=$true; Type='svc'
       Desc='Stops the print service. Switch it back on before you print anything.'
       Svcs=@( @{N='Spooler'; T='disabled'; D='auto'} ) },

    @{ Cat='Services'; Name='Turn off Xbox background services'; Advanced=$true; Type='svc'
       Desc='Breaks Xbox app and Game Pass sign-in. Only for people who do not use them.'
       Svcs=@( @{N='XblAuthManager'; T='disabled'; D='demand'}, @{N='XblGameSave'; T='disabled'; D='demand'}, @{N='XboxNetApiSvc'; T='disabled'; D='demand'} ) }
)
$CatTitles = [ordered]@{ Power='POWER'; Gaming='GAMING'; Input='MOUSE, KEYBOARD AND USB'; Network='NETWORK'; Speed='SPEED AND RESPONSIVENESS'; Look='LOOK AND FEEL'; Privacy='PRIVACY AND CLUTTER'; Services='BACKGROUND SERVICES' }

# Hide service tweaks whose services do not exist on this PC
$script:Visible = @($Tweaks | Where-Object {
    ($_.Type -eq 'svc'  -and @($_.Svcs  | Where-Object { Svc-Exists $_.N }).Count -gt 0) -or
    ($_.Type -eq 'task' -and @($_.Tasks | Where-Object { Task-Exists $_ }).Count -gt 0) -or
    ($_.Type -eq 'reg'  -and @($_.Items).Count -gt 0) -or
    ($_.Type -eq 'power')
})
$script:HiddenTweaks = 0
if ($Edition -eq 'Lite') {
    $allTweaks = @($script:Visible)
    $script:Visible = @($allTweaks | Where-Object { $_.Rec })
    $script:HiddenTweaks = $allTweaks.Count - $script:Visible.Count
}

# ---------- Read current state ----------
function Get-TweakState($t) {
    switch ($t.Type) {
        'reg' {
            foreach ($i in $t.Items) {
                $s = Get-RegState $i.P $i.N
                if (-not $s.Existed -or "$($s.Value)" -ne "$($i.V)") { return $false }
            }
            return $true
        }
        'svc' {
            foreach ($sv in $t.Svcs) {
                if (-not (Svc-Exists $sv.N)) { continue }
                $st = Get-SvcStart $sv.N
                if ($sv.T -eq 'disabled') { if ($st -ne 4) { return $false } }
                else { if ($st -lt 3) { return $false } }
            }
            return $true
        }
        'task' {
            foreach ($k in $t.Tasks) {
                $x = Get-ScheduledTask -TaskPath $k.Path -TaskName $k.Name -ErrorAction SilentlyContinue
                if ($x -and $x.State -ne 'Disabled') { return $false }
            }
            return $true
        }
        'power' {
            if ((powercfg /getactivescheme | Out-String) -match 'Ultimate Performance|High performance') { return $true }
            $b = Load-Backup
            if ($b.Power) { return ((Get-ActiveScheme) -ne $b.Power) }
            return $false
        }
    }
    return $false
}

# ---------- Switch ON / OFF ----------
function Apply-Tweak($t, $b) {
    switch ($t.Type) {
        'reg' {
            foreach ($i in $t.Items) {
                $key = "$($i.P)|$($i.N)"
                if (-not $b.Reg.ContainsKey($key)) { $b.Reg[$key] = Get-RegState $i.P $i.N }
                Set-Reg $i.P $i.N $i.V $i.K
            }
        }
        'svc' {
            foreach ($sv in $t.Svcs) {
                if (-not (Svc-Exists $sv.N)) { continue }
                if (-not $b.Svc.ContainsKey($sv.N)) {
                    $rp = "HKLM:\SYSTEM\CurrentControlSet\Services\$($sv.N)"
                    $delayed = (Get-ItemProperty -Path $rp -Name DelayedAutostart -ErrorAction SilentlyContinue).DelayedAutostart
                    $b.Svc[$sv.N] = [pscustomobject]@{ Name = $sv.N; Start = [int](Get-SvcStart $sv.N); Delayed = [int]($delayed -eq 1) }
                }
                Set-SvcMode $sv.N $sv.T
                Stop-Service -Name $sv.N -Force -ErrorAction SilentlyContinue
            }
        }
        'task' {
            $ok = 0; $fail = 0
            foreach ($k in $t.Tasks) {
                $x = Get-ScheduledTask -TaskPath $k.Path -TaskName $k.Name -ErrorAction SilentlyContinue
                if (-not $x) { continue }
                $key = "$($k.Path)$($k.Name)"
                if (-not $b.Tasks.ContainsKey($key)) {
                    $b.Tasks[$key] = [pscustomobject]@{ Path = $k.Path; Name = $k.Name; WasDisabled = [bool]($x.State -eq 'Disabled') }
                }
                try { Disable-ScheduledTask -TaskPath $k.Path -TaskName $k.Name | Out-Null; $ok++ } catch { $fail++ }
            }
            if ($ok -eq 0 -and $fail -gt 0) { throw 'Windows would not let these tasks be changed.' }
        }
        'power' {
            if (-not $b.Power) { $b.Power = Get-ActiveScheme }
            Set-PerformancePlan
        }
    }
}

function Revert-Tweak($t, $b) {
    switch ($t.Type) {
        'reg' {
            foreach ($i in $t.Items) {
                $key = "$($i.P)|$($i.N)"
                if ($b.Reg.ContainsKey($key)) { Restore-Reg $b.Reg[$key]; $b.Reg.Remove($key) }
                elseif ($null -eq $i.D) { Remove-ItemProperty -Path $i.P -Name $i.N -ErrorAction SilentlyContinue }
                else { Set-Reg $i.P $i.N $i.D $i.K }
            }
        }
        'svc' {
            foreach ($sv in $t.Svcs) {
                if (-not (Svc-Exists $sv.N)) { continue }
                if ($b.Svc.ContainsKey($sv.N)) {
                    $e = $b.Svc[$sv.N]
                    $mode = switch ([int]$e.Start) {
                        2 { if ([int]$e.Delayed -eq 1) { 'delayed-auto' } else { 'auto' } }
                        3 { 'demand' }
                        4 { 'disabled' }
                        default { 'demand' }
                    }
                    Set-SvcMode $sv.N $mode
                    $b.Svc.Remove($sv.N)
                } else { Set-SvcMode $sv.N $sv.D }
            }
        }
        'task' {
            foreach ($k in $t.Tasks) {
                if (-not (Task-Exists $k)) { continue }
                $key = "$($k.Path)$($k.Name)"
                $was = $false
                if ($b.Tasks.ContainsKey($key)) { $was = [bool]$b.Tasks[$key].WasDisabled; $b.Tasks.Remove($key) }
                if (-not $was) { Enable-ScheduledTask -TaskPath $k.Path -TaskName $k.Name | Out-Null }
            }
        }
        'power' {
            if ($b.Power) { powercfg /setactive $b.Power | Out-Null; $b.Power = $null }
            else { powercfg /setactive $BalancedGuid | Out-Null }
        }
    }
}

function Revert-All {
    if (-not (Test-Path $BackupFile)) { return $false }
    $b = Load-Backup
    foreach ($e in $b.Reg.Values) { try { Restore-Reg $e } catch {} }
    foreach ($e in $b.Svc.Values) {
        try {
            $mode = switch ([int]$e.Start) {
                2 { if ([int]$e.Delayed -eq 1) { 'delayed-auto' } else { 'auto' } }
                3 { 'demand' }
                4 { 'disabled' }
                default { 'demand' }
            }
            Set-SvcMode $e.Name $mode
        } catch {}
    }
    foreach ($e in $b.Tasks.Values) { try { if (-not [bool]$e.WasDisabled) { Enable-ScheduledTask -TaskPath $e.Path -TaskName $e.Name | Out-Null } } catch {} }
    if ($b.Power) { powercfg /setactive $b.Power | Out-Null }
    Remove-Item $BackupFile -Force
    return $true
}

# ---------- Startup apps ----------
function Get-StartupEntries {
    $sources = @(
        @{ Run='HKCU:\Software\Microsoft\Windows\CurrentVersion\Run';             App='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run';    Scope='Your account' },
        @{ Run='HKLM:\Software\Microsoft\Windows\CurrentVersion\Run';             App='HKLM:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run';    Scope='All users' },
        @{ Run='HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'; App='HKLM:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run32';  Scope='All users (32-bit)' }
    )
    foreach ($s in $sources) {
        if (-not (Test-Path $s.Run)) { continue }
        $props = Get-ItemProperty -Path $s.Run
        foreach ($p in $props.PSObject.Properties) {
            if ($p.Name -match '^PS(Path|ParentPath|ChildName|Drive|Provider)$') { continue }
            $enabled = $true
            if (Test-Path $s.App) {
                $v = Get-ItemProperty -Path $s.App -Name $p.Name -ErrorAction SilentlyContinue
                if ($v -and $v.PSObject.Properties[$p.Name]) {
                    $bytes = $v.($p.Name)
                    if ($bytes -and ($bytes[0] -band 1)) { $enabled = $false }
                }
            }
            [pscustomobject]@{ Name = $p.Name; Command = "$($p.Value)"; Scope = $s.Scope; AppKey = $s.App; Enabled = $enabled }
        }
    }
}
function Set-StartupState($e, $enable) {
    if (-not (Test-Path $e.AppKey)) { New-Item -Path $e.AppKey -Force | Out-Null }
    $bytes = New-Object byte[] 12
    $bytes[0] = if ($enable) { 2 } else { 3 }
    Set-ItemProperty -Path $e.AppKey -Name $e.Name -Value $bytes -Type Binary
}

# ================= UI =================
$cBg     = [Drawing.Color]::FromArgb(10, 22, 48)
$cHead   = [Drawing.Color]::FromArgb(14, 32, 70)
$cRow    = [Drawing.Color]::FromArgb(22, 44, 90)
$cStatus = [Drawing.Color]::FromArgb(8, 17, 38)
$cText   = [Drawing.Color]::FromArgb(236, 243, 255)
$cMuted  = [Drawing.Color]::FromArgb(142, 162, 205)
$cAccent = [Drawing.Color]::FromArgb(46, 184, 114)
$cBlue   = [Drawing.Color]::FromArgb(47, 128, 237)
$cAmber  = [Drawing.Color]::FromArgb(230, 170, 70)
$cRed    = [Drawing.Color]::FromArgb(235, 90, 90)

$script:needRestart  = $false
$script:restoreDone  = $false
$script:page         = 'perf'

$form = New-Object Windows.Forms.Form
$form.Text = "TC Tweaks $Edition"
$form.ClientSize = New-Object Drawing.Size(900, 700)
$form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = 'FixedSingle'
$form.MaximizeBox = $false
$form.BackColor = $cBg
$form.Font = New-Object Drawing.Font('Segoe UI', 9)
$form.Opacity = 0.95    # slight see-through effect (1.0 = solid, lower = more transparent)

function New-RoundPath($x, $y, $w, $h, $r) {
    $gp = New-Object Drawing.Drawing2D.GraphicsPath
    $d = $r * 2
    $gp.AddArc($x, $y, $d, $d, 180, 90)
    $gp.AddArc(($x + $w - $d), $y, $d, $d, 270, 90)
    $gp.AddArc(($x + $w - $d), ($y + $h - $d), $d, $d, 0, 90)
    $gp.AddArc($x, ($y + $h - $d), $d, $d, 90, 90)
    $gp.CloseFigure()
    return $gp
}
function Set-Round($c, $r) {
    $gp = New-RoundPath 0 0 $c.Width $c.Height $r
    $c.Region = New-Object Drawing.Region($gp)
}

# Monitor logo with "TC TWEAKS" on the screen and "1000 FPS" in the top corner
function New-LogoBitmap($W, $H) {
    $bmp = New-Object Drawing.Bitmap($W, $H)
    $g = [Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'
    $g.TextRenderingHint = [Drawing.Text.TextRenderingHint]::AntiAliasGridFit
    $g.Clear([Drawing.Color]::Transparent)
    $s = [Math]::Min($W / 160.0, $H / 104.0)
    $g.TranslateTransform(($W - 160 * $s) / 2, ($H - 104 * $s) / 2)
    $g.ScaleTransform($s, $s)

    # stand
    $bStand = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(52, 78, 128))
    $g.FillRectangle($bStand, 70, 80, 20, 12)
    $g.FillEllipse($bStand, 44, 89, 72, 12)

    # body + bezel outline
    $body = New-RoundPath 2 2 156 79 9
    $g.FillPath((New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(18, 30, 60))), $body)
    $g.DrawPath((New-Object Drawing.Pen([Drawing.Color]::FromArgb(110, 150, 220), 2)), $body)

    # screen
    $screen = New-RoundPath 9 9 142 62 4
    $grad = New-Object Drawing.Drawing2D.LinearGradientBrush((New-Object Drawing.Rectangle(9, 9, 142, 62)), [Drawing.Color]::FromArgb(6, 16, 44), [Drawing.Color]::FromArgb(24, 74, 160), [single]45)
    $g.FillPath($grad, $screen)

    # glass reflection
    $g.SetClip($screen)
    $pts = [Drawing.Point[]]@([Drawing.Point]::new(9, 9), [Drawing.Point]::new(82, 9), [Drawing.Point]::new(42, 71), [Drawing.Point]::new(9, 71))
    $g.FillPolygon((New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(16, 255, 255, 255))), $pts)
    $g.ResetClip()

    # "TC TWEAKS"
    $sf = [Drawing.StringFormat]::GenericTypographic
    $fMain = New-Object Drawing.Font('Segoe UI', 13, [Drawing.FontStyle]::Bold)
    $wTC = $g.MeasureString('TC', $fMain, 1000, $sf).Width
    $wTW = $g.MeasureString('TWEAKS', $fMain, 1000, $sf).Width
    $gap = 6
    $total = $wTC + $gap + $wTW
    $x0 = 9 + (142 - $total) / 2
    $g.DrawString('TC', $fMain, (New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(90, 170, 255))), $x0, 27, $sf)
    $g.DrawString('TWEAKS', $fMain, (New-Object Drawing.SolidBrush([Drawing.Color]::White)), ($x0 + $wTC + $gap), 27, $sf)
    $g.DrawLine((New-Object Drawing.Pen([Drawing.Color]::FromArgb(90, 170, 255), 1.5)), [single]$x0, [single]52, [single]($x0 + $total), [single]52)

    # "1000 FPS" in the top-right corner of the screen
    $fFps = New-Object Drawing.Font('Segoe UI', 7.5, [Drawing.FontStyle]::Bold)
    $wF = $g.MeasureString('1000 FPS', $fFps, 1000, $sf).Width
    $g.DrawString('1000 FPS', $fFps, (New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(90, 235, 150))), (146 - $wF), 13, $sf)

    # power LED
    $g.FillEllipse((New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(90, 235, 150))), 77, 73, 5, 5)

    $g.Dispose()
    return $bmp
}

try { $form.Icon = [Drawing.Icon]::FromHandle((New-LogoBitmap 64 64).GetHicon()) } catch { }

function New-Label($text, $x, $y, $w, $h, $size, $style, $color) {
    $l = New-Object Windows.Forms.Label
    $l.Text = $text; $l.Location = New-Object Drawing.Point($x, $y)
    $l.Size = New-Object Drawing.Size($w, $h)
    $l.Font = New-Object Drawing.Font('Segoe UI', $size, $style)
    $l.ForeColor = $color; $l.BackColor = [Drawing.Color]::Transparent
    return $l
}
function New-FlatButton($text, $x, $y, $w, $h, $back, $fore) {
    $b = New-Object Windows.Forms.Button
    $b.Text = $text; $b.Location = New-Object Drawing.Point($x, $y); $b.Size = New-Object Drawing.Size($w, $h)
    $b.FlatStyle = 'Flat'; $b.FlatAppearance.BorderSize = 0
    $b.BackColor = $back; $b.ForeColor = $fore
    $b.Font = New-Object Drawing.Font('Segoe UI', 9.5, [Drawing.FontStyle]::Bold)
    $b.Cursor = [Windows.Forms.Cursors]::Hand
    Set-Round $b 8
    return $b
}

# ---------- License / login ----------
$LicenseFile = Join-Path $DataDir 'license.json'
$LicenseApi  = 'https://api.lemonsqueezy.com/v1/licenses'

function Invoke-LicenseApi($action, $body) {
    $j = $null
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $r = Invoke-RestMethod -Method Post -Uri "$LicenseApi/$action" -Body $body -Headers @{ Accept = 'application/json' } -TimeoutSec 10
        return @{ Ok = $true; Data = $r }
    } catch {
        $msg = $null; $net = $true
        if ($_.ErrorDetails -and $_.ErrorDetails.Message) {
            try { $j = $_.ErrorDetails.Message | ConvertFrom-Json; $net = $false; if ($j.error) { $msg = $j.error } } catch { }
        }
        return @{ Ok = $false; NetworkError = $net; Message = $msg; Data = $j }
    }
}
function Test-ProductMatch($meta) {
    if (-not $LicenseProductId) { return $true }
    return ("$($meta.product_id)" -eq "$LicenseProductId")
}
function Get-StoredLicense {
    if (Test-Path $LicenseFile) { try { return (Get-Content $LicenseFile -Raw | ConvertFrom-Json) } catch { } }
    return $null
}
function Save-StoredLicense($key, $inst) {
    [pscustomobject]@{ Key = $key; Instance = $inst; Validated = (Get-Date).ToString('o') } | ConvertTo-Json | Set-Content -Path $LicenseFile -Encoding UTF8
}
function Test-StoredLicense {
    $st = Get-StoredLicense
    if (-not $st -or -not $st.Key -or -not $st.Instance) { return $false }
    try { if (((Get-Date) - [datetime]$st.Validated).TotalHours -lt 24) { return $true } } catch { }   # checked recently
    $r = Invoke-LicenseApi 'validate' @{ license_key = $st.Key; instance_id = $st.Instance }
    if ($r.Ok) {
        $ok = ($r.Data.valid -eq $true) -and (Test-ProductMatch $r.Data.meta)
        if ($ok) { Save-StoredLicense $st.Key $st.Instance }
        return $ok
    }
    if ($r.NetworkError) {   # offline: allow up to 7 days after the last good check
        try { return (((Get-Date) - [datetime]$st.Validated).TotalDays -lt 7) } catch { return $false }
    }
    return $false
}
function Request-Activation($key) {
    $r = Invoke-LicenseApi 'activate' @{ license_key = $key; instance_name = $env:COMPUTERNAME }
    if (-not $r.Ok) {
        if ($r.NetworkError) { return @{ Ok = $false; Message = 'Could not reach the license server. Check your internet and try again.' } }
        $m = if ($r.Message) { $r.Message } else { 'That code was not accepted.' }
        return @{ Ok = $false; Message = $m }
    }
    $d = $r.Data
    if ($d.activated -ne $true) {
        $m = if ($d.error) { $d.error } else { 'That code was not accepted.' }
        return @{ Ok = $false; Message = $m }
    }
    if (-not (Test-ProductMatch $d.meta)) {
        [void](Invoke-LicenseApi 'deactivate' @{ license_key = $key; instance_id = $d.instance.id })
        return @{ Ok = $false; Message = 'That code is not for this product.' }
    }
    Save-StoredLicense $key $d.instance.id
    return @{ Ok = $true }
}
function Invoke-Deactivate {
    $st = Get-StoredLicense
    if ($st -and $st.Key -and $st.Instance) { [void](Invoke-LicenseApi 'deactivate' @{ license_key = $st.Key; instance_id = $st.Instance }) }
    Remove-Item $LicenseFile -Force -ErrorAction SilentlyContinue
}

function Show-LicenseLogin {
    $script:licenseOk = $false
    $dlg = New-Object Windows.Forms.Form
    $dlg.Text = 'TC Tweaks - Activate'
    $dlg.ClientSize = New-Object Drawing.Size(460, 250)
    $dlg.StartPosition = 'CenterScreen'; $dlg.FormBorderStyle = 'FixedDialog'
    $dlg.MaximizeBox = $false; $dlg.MinimizeBox = $false
    $dlg.BackColor = $cBg; $dlg.Font = New-Object Drawing.Font('Segoe UI', 9)
    if ($form.Icon) { $dlg.Icon = $form.Icon }
    $dlg.Controls.Add((New-Label 'Activate TC Tweaks' 28 20 400 38 18 ([Drawing.FontStyle]::Bold) $cText))
    $dlg.Controls.Add((New-Label 'Enter the code from your purchase email.' 30 62 400 22 10 ([Drawing.FontStyle]::Regular) $cMuted))

    $box = New-Object Windows.Forms.TextBox
    $box.Location = New-Object Drawing.Point(30, 98); $box.Size = New-Object Drawing.Size(400, 30)
    $box.Font = New-Object Drawing.Font('Consolas', 11)
    $box.BackColor = $cRow; $box.ForeColor = $cText; $box.BorderStyle = 'FixedSingle'
    $dlg.Controls.Add($box)

    $msg = New-Label '' 30 136 400 38 9 ([Drawing.FontStyle]::Regular) $cRed
    $dlg.Controls.Add($msg)
    $btnGo   = New-FlatButton 'Activate' 30 190 190 40 $cBlue ([Drawing.Color]::White)
    $btnQuit = New-FlatButton 'Exit'     240 190 190 40 $cRow $cText
    $dlg.Controls.AddRange(@($btnGo, $btnQuit))

    $script:licDlg = $dlg; $script:licBox = $box; $script:licMsg = $msg
    $btnGo.Add_Click({
        $key = $script:licBox.Text.Trim()
        if (-not $key) { $script:licMsg.ForeColor = $cRed; $script:licMsg.Text = 'Please enter your code.'; return }
        $script:licMsg.ForeColor = $cMuted; $script:licMsg.Text = 'Checking your code...'
        $script:licDlg.Cursor = [Windows.Forms.Cursors]::WaitCursor
        $script:licDlg.Refresh()
        $res = Request-Activation $key
        $script:licDlg.Cursor = [Windows.Forms.Cursors]::Default
        if ($res.Ok) { $script:licenseOk = $true; $script:licDlg.Close() }
        else { $script:licMsg.ForeColor = $cRed; $script:licMsg.Text = $res.Message }
    })
    $btnQuit.Add_Click({ $script:licDlg.Close() })
    $dlg.AcceptButton = $btnGo
    [void]$dlg.ShowDialog()
    return $script:licenseOk
}

if ($LicenseProductId -and -not (Test-StoredLicense)) {
    if (-not (Show-LicenseLogin)) { exit }
}

# Header
$header = New-Object Windows.Forms.Panel
$header.Location = New-Object Drawing.Point(0, 0); $header.Size = New-Object Drawing.Size(900, 112); $header.BackColor = $cHead
$header.Add_Paint({
    param($s, $e)
    $r = New-Object Drawing.Rectangle(0, 0, $s.Width, $s.Height)
    $br = New-Object Drawing.Drawing2D.LinearGradientBrush($r, [Drawing.Color]::FromArgb(24, 56, 120), [Drawing.Color]::FromArgb(10, 24, 54), [single]0)
    $e.Graphics.FillRectangle($br, $r)
    $br.Dispose()
    $ln = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(47, 128, 237))
    $e.Graphics.FillRectangle($ln, 0, ($s.Height - 3), $s.Width, 3)
    $ln.Dispose()
})
$logo = New-Object Windows.Forms.PictureBox
$logo.Image = New-LogoBitmap 160 104
$logo.Size = New-Object Drawing.Size(160, 104); $logo.Location = New-Object Drawing.Point(22, 4)
$logo.BackColor = [Drawing.Color]::Transparent
$header.Controls.Add($logo)
$header.Controls.Add((New-Label 'TC Tweaks' 200 24 400 44 24 ([Drawing.FontStyle]::Bold) $cText))
$badge = New-Label $Edition.ToUpper() 372 38 54 22 9 ([Drawing.FontStyle]::Bold) ([Drawing.Color]::White)
$badge.BackColor = $(if ($Edition -eq 'Lite') { [Drawing.Color]::FromArgb(110, 122, 156) } else { $cBlue })
$badge.TextAlign = 'MiddleCenter'
$header.Controls.Add($badge)
$header.Controls.Add((New-Label 'Flip a switch to speed up your PC. Flip it back any time to undo it.' 203 72 440 22 10 ([Drawing.FontStyle]::Regular) $cMuted))
$btnBoost = New-FlatButton 'Gaming Boost' 640 34 140 44 $cBlue ([Drawing.Color]::White)
$btnUndo  = New-FlatButton 'Undo all' 790 34 90 44 $cRow $cText
$header.Controls.AddRange(@($btnBoost, $btnUndo))
$header.Controls.Add((New-Label "v$AppVersion" 790 88 90 18 8 ([Drawing.FontStyle]::Regular) $cMuted))
if ($LicenseProductId) {
    $lnkOut = New-Label 'Sign out this PC' 676 88 108 18 8 ([Drawing.FontStyle]::Regular) $cMuted
    $lnkOut.Cursor = [Windows.Forms.Cursors]::Hand
    $lnkOut.Add_Click({
        $ans = [Windows.Forms.MessageBox]::Show('Sign out and free up your code so you can use it on another PC?', 'Sign out', 'YesNo', 'Question')
        if ($ans -ne 'Yes') { return }
        Invoke-Deactivate
        [void][Windows.Forms.MessageBox]::Show('This PC has been signed out.', 'TC Tweaks')
        $form.Close()
    })
    $header.Controls.Add($lnkOut)
}
$form.Controls.Add($header)

# Navigation
$btnNavPerf  = New-FlatButton 'Performance'  20  124 150 34 $cBlue ([Drawing.Color]::White)
$btnNavStart = New-FlatButton 'Startup apps' 178 124 150 34 $cRow $cMuted
$btnNavClean = New-FlatButton 'Quick tools' 336 124 150 34 $cRow $cMuted
$form.Controls.AddRange(@($btnNavPerf, $btnNavStart, $btnNavClean))

# Scrolling content
$content = New-Object Windows.Forms.FlowLayoutPanel
$content.Location = New-Object Drawing.Point(0, 166); $content.Size = New-Object Drawing.Size(900, 498)
$content.FlowDirection = 'TopDown'; $content.WrapContents = $false; $content.AutoScroll = $true
$content.BackColor = $cBg
$form.Controls.Add($content)

# Status bar
$statusLbl = New-Object Windows.Forms.Label
$statusLbl.Location = New-Object Drawing.Point(0, 664); $statusLbl.Size = New-Object Drawing.Size(900, 36)
$statusLbl.BackColor = $cStatus; $statusLbl.ForeColor = $cMuted; $statusLbl.TextAlign = 'MiddleLeft'
$statusLbl.Padding = New-Object Windows.Forms.Padding(20, 0, 0, 0)
$form.Controls.Add($statusLbl)

function Status($msg, $kind = 'info') {
    $statusLbl.ForeColor = switch ($kind) { 'ok' { $cAccent } 'err' { $cRed } default { $cMuted } }
    $suffix = if ($script:needRestart) { '     |     Restart or sign out to finish applying changes' } else { '' }
    $statusLbl.Text = $msg + $suffix
}

function Ensure-Restore {
    if ($script:restoreDone) { return }
    $script:restoreDone = $true
    Status 'Creating a restore point first (one time, takes a few seconds)...'
    $form.Refresh()
    try {
        Enable-ComputerRestore -Drive "$env:SystemDrive\"
        Checkpoint-Computer -Description 'TC Tweaks' -RestorePointType MODIFY_SETTINGS
    } catch { }   # Windows allows one per 24h; originals are saved for undo anyway
}

# Row builders
function Add-Header($text) {
    $l = New-Label $text 0 0 840 24 8.5 ([Drawing.FontStyle]::Bold) $cMuted
    $l.Margin = New-Object Windows.Forms.Padding(14, 16, 0, 2)
    $content.Controls.Add($l)
}
function New-Row($title, $desc, $tagText, $tagColor, $isOn, $tagObj, $handler) {
    $p = New-Object Windows.Forms.Panel
    $p.Size = New-Object Drawing.Size(840, 76); $p.BackColor = $cRow
    $p.Margin = New-Object Windows.Forms.Padding(12, 6, 0, 0)
    Set-Round $p 10

    $l1 = New-Label $title 16 9 700 24 11 ([Drawing.FontStyle]::Bold) $cText
    $l2 = New-Label $desc 16 34 720 20 9 ([Drawing.FontStyle]::Regular) $cMuted
    $l2.AutoEllipsis = $true
    $l3 = New-Label $tagText 16 54 720 18 7.5 ([Drawing.FontStyle]::Bold) $tagColor

    $sw = New-Object ToggleSwitch
    $sw.Location = New-Object Drawing.Point(768, 24)
    $sw.On = [bool]$isOn
    $sw.Tag = $tagObj
    $sw.add_Toggled($handler)

    $p.Controls.AddRange(@($l1, $l2, $l3, $sw))
    $content.Controls.Add($p)
    return $sw
}

# Handlers
function Invoke-Toggle($sw) {
    $t = $sw.Tag; $want = $sw.On
    $form.Cursor = [Windows.Forms.Cursors]::WaitCursor
    try {
        Ensure-Restore
        $b = Load-Backup
        if ($want) { Apply-Tweak $t $b } else { Revert-Tweak $t $b }
        Save-Backup $b
        if ($t.Restart) { $script:needRestart = $true }
        Status ("{0}: {1}" -f $(if ($want) { 'ON' } else { 'OFF' }), $t.Name) 'ok'
    } catch {
        $sw.On = -not $want
        Status "Could not change '$($t.Name)': $($_.Exception.Message)" 'err'
    } finally {
        $form.Cursor = [Windows.Forms.Cursors]::Default
    }
}
$onPerf  = { param($s, $e) Invoke-Toggle $s }
$onStart = {
    param($s, $e)
    $en = $s.Tag
    try {
        Set-StartupState $en $s.On
        $en.Enabled = $s.On
        Status ("{0} at startup: {1}" -f $(if ($s.On) { 'Allowed' } else { 'Blocked' }), $en.Name) 'ok'
    } catch {
        $s.On = -not $s.On
        Status "Could not change '$($en.Name)': $($_.Exception.Message)" 'err'
    }
}

# Pages
function Get-FolderSize($paths) {
    $t = 0
    foreach ($p in $paths) {
        if (Test-Path $p) {
            $m = Get-ChildItem -Path $p -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum
            if ($m.Sum) { $t += $m.Sum }
        }
    }
    return $t
}

$Actions = @(
    @{ Name='Test your ping'; Btn='Test'
       Desc='Measures your connection delay to Cloudflare and Google (4 quick tests each).'
       Run={
           $targets = @( @{N='Cloudflare'; A='1.1.1.1'}, @{N='Google'; A='8.8.8.8'} )
           $parts = @()
           foreach ($t in $targets) {
               $r = @(Test-Connection -ComputerName $t.A -Count 4 -ErrorAction SilentlyContinue)
               if ($r.Count -gt 0) {
                   $avg = [math]::Round(($r | Measure-Object -Property ResponseTime -Average).Average, 0)
                   $parts += "$($t.N): $avg ms"
               } else { $parts += "$($t.N): no reply" }
           }
           return ('Average ping  ->  ' + ($parts -join '     '))
       } },

    @{ Name='Make a game use your best graphics card'; Btn='Choose game'
       Desc='Laptops often run games on weak built-in graphics. Pick the game file to use your strong card.'
       Run={
           $dlg = New-Object Windows.Forms.OpenFileDialog
           $dlg.Title = 'Pick the game program (.exe)'
           $dlg.Filter = 'Programs (*.exe)|*.exe'
           if ($dlg.ShowDialog() -ne 'OK') { return 'Cancelled. Nothing was changed.' }
           $k = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
           if (-not (Test-Path $k)) { New-Item -Path $k -Force | Out-Null }
           Set-ItemProperty -Path $k -Name $dlg.FileName -Value 'GpuPreference=2;' -Type String
           return ('Done. ' + [IO.Path]::GetFileName($dlg.FileName) + ' will now use your high-performance graphics card. Restart the game.')
       } },

    @{ Name='Undo graphics card choice for a game'; Btn='Choose game'
       Desc='Puts a game back to the normal Windows graphics setting.'
       Run={
           $dlg = New-Object Windows.Forms.OpenFileDialog
           $dlg.Title = 'Pick the game program (.exe)'
           $dlg.Filter = 'Programs (*.exe)|*.exe'
           if ($dlg.ShowDialog() -ne 'OK') { return 'Cancelled. Nothing was changed.' }
           $k = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
           Remove-ItemProperty -Path $k -Name $dlg.FileName -ErrorAction SilentlyContinue
           return ('Done. ' + [IO.Path]::GetFileName($dlg.FileName) + ' is back to the Windows default.')
       } },

    @{ Name='Clear temporary files'; Btn='Clean'
       Desc='Deletes junk from the Windows and user Temp folders. Files in use are skipped.'
       Confirm='Delete temporary files now? Files that are in use will be skipped.'
       Run={
           $paths = @($env:TEMP, (Join-Path $env:WINDIR 'Temp'))
           $before = Get-FolderSize $paths
           foreach ($p in $paths) { Get-ChildItem -Path $p -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue }
           $after = Get-FolderSize $paths
           return ('Done. Freed about {0} MB of temporary files.' -f [math]::Round(($before - $after) / 1MB, 1))
       } },

    @{ Name='Empty the Recycle Bin'; Btn='Empty'
       Desc='Permanently deletes everything in the Recycle Bin.'
       Confirm='Permanently delete everything in the Recycle Bin?'
       Run={
           Clear-RecycleBin -Force -ErrorAction SilentlyContinue
           return 'Recycle Bin emptied.'
       } },

    @{ Name='Clear graphics shader cache'; Btn='Clear'
       Desc='Fixes some game stutter and glitches. Games stutter briefly the first time you reopen them.'
       Confirm='Clear the graphics shader caches? Games may stutter briefly the first time you launch them afterwards while the cache rebuilds.'
       Run={
           $paths = @("$env:LOCALAPPDATA\D3DSCache", "$env:LOCALAPPDATA\NVIDIA\DXCache", "$env:LOCALAPPDATA\NVIDIA\GLCache", "$env:LOCALAPPDATA\AMD\DxCache")
           $before = Get-FolderSize $paths
           foreach ($p in $paths) { if (Test-Path $p) { Get-ChildItem -Path $p -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue } }
           $after = Get-FolderSize $paths
           return ('Done. Cleared about {0} MB of shader cache.' -f [math]::Round(($before - $after) / 1MB, 1))
       } },

    @{ Name='Clear thumbnail cache'; Btn='Clear'
       Desc='Deletes saved picture previews. Windows rebuilds them as you browse folders.'
       Confirm='Clear the thumbnail cache? Windows will rebuild it automatically.'
       Run={
           $d = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Explorer'
           $files = @(Get-ChildItem -Path $d -Filter 'thumbcache_*.db' -Force -ErrorAction SilentlyContinue)
           $size = ($files | Measure-Object -Property Length -Sum).Sum
           $files | Remove-Item -Force -ErrorAction SilentlyContinue
           return ('Done. Cleared up to {0} MB of thumbnails (any in use are skipped).' -f [math]::Round($size / 1MB, 1))
       } },

    @{ Name='Flush DNS cache'; Btn='Flush'
       Desc='Clears saved website addresses. Can fix pages that will not load after a network change.'
       Run={
           ipconfig /flushdns | Out-Null
           return 'DNS cache flushed.'
       } },

    @{ Name='Refresh your connection'; Btn='Refresh'
       Desc='Gets a fresh IP address and clears DNS. Fixes many lag spikes and dropped connections.'
       Confirm='Briefly disconnect and reconnect your network?'
       Run={
           ipconfig /release | Out-Null
           ipconfig /renew | Out-Null
           ipconfig /flushdns | Out-Null
           return 'Connection refreshed. Run the ping test to compare.'
       } },

    @{ Name='Reset network settings'; Btn='Reset'
       Desc='Resets the Windows network stack. Fixes stubborn connection problems. Needs a restart.'
       Confirm='Reset Windows network settings? This fixes many connection problems and needs a restart. If you use a fixed (static) IP address you may need to enter it again.'
       Run={
           netsh winsock reset | Out-Null
           netsh int ip reset | Out-Null
           $script:needRestart = $true
           return 'Network settings reset. Restart your PC to finish.'
       } }
)

$script:HiddenActions = 0
if ($Edition -eq 'Lite') {
    $liteActions = @('Test your ping', 'Clear temporary files', 'Empty the Recycle Bin', 'Flush DNS cache')
    $allActions = @($Actions)
    $Actions = @($allActions | Where-Object { $liteActions -contains $_.Name })
    $script:HiddenActions = $allActions.Count - $Actions.Count
}

function New-ActionRow($a) {
    $p = New-Object Windows.Forms.Panel
    $p.Size = New-Object Drawing.Size(840, 76); $p.BackColor = $cRow
    $p.Margin = New-Object Windows.Forms.Padding(12, 6, 0, 0)
    Set-Round $p 10
    $l1 = New-Label $a.Name 16 9 600 24 11 ([Drawing.FontStyle]::Bold) $cText
    $l2 = New-Label $a.Desc 16 34 660 20 9 ([Drawing.FontStyle]::Regular) $cMuted
    $l2.AutoEllipsis = $true
    $l3 = New-Label 'ONE-TIME ACTION' 16 54 600 18 7.5 ([Drawing.FontStyle]::Bold) $cMuted
    $btn = New-FlatButton $a.Btn 700 20 120 36 $cBlue ([Drawing.Color]::White)
    $btn.Tag = $a
    $btn.Add_Click({ param($s, $e) Invoke-Action $s.Tag })
    $p.Controls.AddRange(@($l1, $l2, $l3, $btn))
    $content.Controls.Add($p)
}

function Invoke-Action($a) {
    if ($a.Confirm) {
        $ans = [Windows.Forms.MessageBox]::Show($a.Confirm, $a.Name, 'YesNo', 'Question')
        if ($ans -ne 'Yes') { return }
    }
    $form.Cursor = [Windows.Forms.Cursors]::WaitCursor
    Status "Working on: $($a.Name)..."
    $form.Refresh()
    try {
        $out = @(& $a.Run)
        Status ([string]$out[-1]) 'ok'
    } catch {
        Status "Could not finish '$($a.Name)': $($_.Exception.Message)" 'err'
    } finally {
        $form.Cursor = [Windows.Forms.Cursors]::Default
    }
}

function Set-NavStyle {
    $map = @{ perf = $btnNavPerf; start = $btnNavStart; clean = $btnNavClean }
    foreach ($k in $map.Keys) {
        if ($k -eq $script:page) { $map[$k].BackColor = $cBlue; $map[$k].ForeColor = [Drawing.Color]::White }
        else { $map[$k].BackColor = $cRow; $map[$k].ForeColor = $cMuted }
    }
}

function Show-Page($name) {
    $script:page = $name
    Set-NavStyle
    $content.SuspendLayout()
    foreach ($c in @($content.Controls)) { $c.Dispose() }

    if ($name -eq 'perf') {
        $lastCat = ''
        foreach ($t in $script:Visible) {
            if ($t.Cat -ne $lastCat) { Add-Header $CatTitles[$t.Cat]; $lastCat = $t.Cat }
            $tags = @()
            if ($t.Rec)      { $tags += 'RECOMMENDED' }
            if ($t.Advanced) { $tags += 'ADVANCED' }
            if ($t.Restart)  { $tags += 'NEEDS RESTART OR SIGN-OUT' }
            $col = if ($t.Advanced) { $cAmber } elseif ($t.Rec) { $cAccent } else { $cMuted }
            [void](New-Row $t.Name $t.Desc ($tags -join '   |   ') $col (Get-TweakState $t) $t $onPerf)
        }
        if ($Edition -eq 'Lite' -and ($script:HiddenTweaks + $script:HiddenActions) -gt 0) {
            $up = New-Label ('TC Tweaks Pro unlocks ' + $script:HiddenTweaks + ' more tweaks and ' + $script:HiddenActions + ' more tools, including advanced FPS, network and privacy options.') 0 0 840 50 10 ([Drawing.FontStyle]::Bold) $cAmber
            $up.Margin = New-Object Windows.Forms.Padding(14, 20, 0, 20)
            $content.Controls.Add($up)
        }
    } elseif ($name -eq 'start') {
        $intro = New-Label 'These apps launch when Windows starts. Switch off the ones you do not need to boot faster. You can switch them back on any time.' 0 0 840 40 9.5 ([Drawing.FontStyle]::Regular) $cMuted
        $intro.Margin = New-Object Windows.Forms.Padding(14, 14, 0, 0)
        $content.Controls.Add($intro)
        $entries = @(Get-StartupEntries)
        if ($entries.Count -eq 0) {
            $none = New-Label 'No startup apps found.' 0 0 840 30 10 ([Drawing.FontStyle]::Regular) $cText
            $none.Margin = New-Object Windows.Forms.Padding(14, 10, 0, 0)
            $content.Controls.Add($none)
        }
        foreach ($e in $entries) {
            [void](New-Row $e.Name $e.Command $e.Scope.ToUpper() $cMuted $e.Enabled $e $onStart)
        }
    } else {
        $intro = New-Label 'One-click tools. The clean-up jobs delete files and cannot be undone. The network tools fix lag and connection problems.' 0 0 840 40 9.5 ([Drawing.FontStyle]::Regular) $cMuted
        $intro.Margin = New-Object Windows.Forms.Padding(14, 14, 0, 0)
        $content.Controls.Add($intro)
        foreach ($a in $Actions) { New-ActionRow $a }
    }
    $content.ResumeLayout()
}

# Buttons
$btnNavPerf.Add_Click({ Show-Page 'perf' })
$btnNavStart.Add_Click({ Show-Page 'start' })
$btnNavClean.Add_Click({ Show-Page 'clean' })

$btnBoost.Add_Click({
    $ans = [Windows.Forms.MessageBox]::Show("Turn on all the recommended tweaks in one go?`r`n`r`nOn a laptop, 'Max performance power mode' will use more battery. You can switch any of them off again afterwards.", 'Gaming Boost', 'YesNo', 'Question')
    if ($ans -ne 'Yes') { return }
    $form.Cursor = [Windows.Forms.Cursors]::WaitCursor
    $n = 0
    try {
        Ensure-Restore
        $b = Load-Backup
        foreach ($t in $script:Visible) {
            if ($t.Rec -and -not (Get-TweakState $t)) {
                try { Apply-Tweak $t $b; if ($t.Restart) { $script:needRestart = $true }; $n++ } catch { }
            }
        }
        Save-Backup $b
    } finally { $form.Cursor = [Windows.Forms.Cursors]::Default }
    Show-Page 'perf'
    Status "Gaming Boost done: $n tweak(s) turned on." 'ok'
})

$btnUndo.Add_Click({
    $ans = [Windows.Forms.MessageBox]::Show('Put every setting this app changed back to how it was originally?', 'Undo all', 'YesNo', 'Warning')
    if ($ans -ne 'Yes') { return }
    $done = Revert-All
    Show-Page $script:page
    if ($done) { $script:needRestart = $true; Status 'Everything is back to how it was.' 'ok' }
    else { Status 'Nothing to undo yet.' }
})

$form.Add_Shown({
    try { Show-Page 'perf' } catch { Status "Could not read current settings: $($_.Exception.Message)" 'err' }
    if ($Updated) { Status "Updated to version $AppVersion. Click a switch to turn something on or off." 'ok' }
    else { Status 'Ready. Click a switch to turn something on or off. Changes apply instantly.' }
})
[void]$form.ShowDialog()
