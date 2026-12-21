$ErrorActionPreference = 'Stop'
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class NativeMouse {
  public struct POINT { public int X; public int Y; }
  public static volatile int CaptureMode=0, CapturedMode=0, CapturedX=0, CapturedY=0;
  static NativeMouse() { var t=new System.Threading.Thread(WatchF8); t.IsBackground=true; t.Start(); }
  [DllImport("user32.dll")] static extern short GetAsyncKeyState(int key);
  [DllImport("user32.dll")] static extern bool GetCursorPos(out POINT point);
  static void WatchF8() { bool prior=false; while(true) { bool down=(GetAsyncKeyState(0x77)&0x8000)!=0; if(down&&!prior&&CaptureMode!=0) { POINT p; if(GetCursorPos(out p)) { CapturedX=p.X; CapturedY=p.Y; CapturedMode=CaptureMode; CaptureMode=0; } } prior=down; System.Threading.Thread.Sleep(20); } }
  public static void ArmCapture(int mode) { CapturedMode=0; CaptureMode=mode; }
  public static int[] TakeCapture() { if(CapturedMode==0) return null; int[] v=new int[]{CapturedMode,CapturedX,CapturedY}; CapturedMode=0; return v; }
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint flags, uint dx, uint dy, uint data, UIntPtr extra);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  public static void Click(int x, int y) { SetCursorPos(x,y); System.Threading.Thread.Sleep(120); mouse_event(0x0002,0,0,0,UIntPtr.Zero); System.Threading.Thread.Sleep(80); mouse_event(0x0004,0,0,0,UIntPtr.Zero); }
}
'@
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes
$script:State = [ordered]@{ enabled=$false; threshold=60; durationSeconds=300; offsetX=0; offsetY=0; realClick=$false; count=$null; belowSince=$null; phase='idle'; phaseText='Waiting to start'; message='Local helper ready. Open this dashboard and Webex.'; manualEndPoint=$null; manualConfirmPoint=$null; lastAction=$null }
function Send-Click($Point) {
    if ($null -eq $Point -or $null -eq $Point.x -or $null -eq $Point.y) { return $false }
    $x=[int][Math]::Round([double]$Point.x)+[int]$script:State.offsetX
    $y=[int][Math]::Round([double]$Point.y)+[int]$script:State.offsetY
    [NativeMouse]::Click($x,$y)
    return $true
}
function Invoke-WebexConfirmation {
    try {
        $hwnd=[NativeMouse]::GetForegroundWindow()
        if ($hwnd -eq [IntPtr]::Zero) { return $false }
        $root=[System.Windows.Automation.AutomationElement]::FromHandle($hwnd)
        $dialogs=$root.FindAll([System.Windows.Automation.TreeScope]::Descendants,(New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty,[System.Windows.Automation.ControlType]::Window)))
        foreach ($dialog in $dialogs) {
            $buttons=$dialog.FindAll([System.Windows.Automation.TreeScope]::Descendants,(New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button)))
            foreach ($button in $buttons) {
                $name=$button.Current.Name
                if ($name -match '^(Leave( meeting)?|End meeting( for all)?)$') {
                    $invoke=$button.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern)
                    $invoke.Invoke(); return $true
                }
            }
        }
    } catch { }
    return $false
}
function Get-StateJson {
    $remaining = [int]$script:State.durationSeconds
    if ($script:State.enabled -and $null -ne $script:State.belowSince) {
        $remaining = [Math]::Max(0, [int]$script:State.durationSeconds - [int]((Get-Date)-$script:State.belowSince).TotalSeconds)
    }
    $out = [ordered]@{ enabled=$script:State.enabled; threshold=$script:State.threshold; durationSeconds=$script:State.durationSeconds; offsetX=$script:State.offsetX; offsetY=$script:State.offsetY; realClick=$script:State.realClick; count=$script:State.count; remainingSeconds=$remaining; phaseText=$script:State.phaseText; message=$script:State.message; calibratedX=($null -ne $script:State.manualEndPoint); calibratedConfirm=($null -ne $script:State.manualConfirmPoint) }
    return ($out | ConvertTo-Json -Compress)
}
function Handle-Count($Data) {
    if (-not $script:State.enabled) { return }
    $count = $Data.count
    if ($null -eq $count) {
        $script:State.count=$null
        if ($script:State.phase -eq 'confirm') { $script:State.phase='done'; $script:State.phaseText='Count disappeared after click'; $script:State.message='Webex count is no longer visible after the click; check whether the meeting was left.' }
        else { $script:State.belowSince=$null; $script:State.phaseText='Waiting for participant count' }
        return
    }
    $script:State.count=[int]$count
    if ($script:State.phase -eq 'confirm') {
        $confirmPoint=$script:State.manualConfirmPoint; if ($null -eq $confirmPoint) { $confirmPoint=$Data.confirmPoint }
        if ($script:State.realClick -and $confirmPoint) {
            if (Send-Click $confirmPoint) { $script:State.phase='done'; $script:State.phaseText='Confirmation clicked'; $script:State.message='Mouse clicked the Webex confirmation button.' }
        } elseif ($script:State.realClick -and (Invoke-WebexConfirmation)) {
            $script:State.phase='done'; $script:State.phaseText='Confirmation invoked'; $script:State.message='Windows accessibility invoked the Webex Leave/End confirmation.'
        } elseif ($script:State.phase -eq 'confirm' -and $Data.count -eq 0) { $script:State.phase='done'; $script:State.phaseText='Meeting left'; $script:State.message='Webex participant count disappeared after leaving.' }
        return
    }
    if ($script:State.phase -eq 'done') { return }
    if ([int]$count -gt [int]$script:State.threshold) {
        $script:State.belowSince=$null; $script:State.phase='watching'; $script:State.phaseText="Watching; trigger is $($script:State.threshold) or fewer"; return
    }
    if ($null -eq $script:State.belowSince) { $script:State.belowSince=Get-Date }
    $elapsed=[int]((Get-Date)-$script:State.belowSince).TotalSeconds
    $remaining=[Math]::Max(0,[int]$script:State.durationSeconds-$elapsed)
    $script:State.phase='countdown'; $script:State.phaseText='Threshold met; countdown running';
    if ($Data.endPoint) { $script:State.message='End meeting control found. If the count rises above threshold, timer resets.' }
    elseif ($Data.leavePoint) { $script:State.message='Leave meeting control found. If the count rises above threshold, timer resets.' }
    else { $script:State.message='No Leave/End button position detected yet; keep Webex controls visible.' }
    if ($remaining -gt 0) { return }
    $point=$script:State.manualEndPoint
    if ($null -eq $point) { $point=$Data.endPoint }
    if ($null -eq $point) { $point=$Data.leavePoint }
    if (-not $script:State.realClick) { $script:State.phase='done'; $script:State.phaseText='Dry run complete'; $script:State.message='Dry run: would click the Webex Leave/End control.'; return }
    if (Send-Click $point) {
        if ($Data.endPoint) { $script:State.action='end' } else { $script:State.action='leave' }
        $script:State.phase='confirm'; $script:State.phaseText='Clicked Webex X; waiting for confirmation'; $script:State.message='Real mouse click sent. Waiting for Webex Leave/End confirmation.'
    } else { $script:State.phase='done'; $script:State.phaseText='No click target'; $script:State.message='Webex control position was not detected; no click sent.' }
}

$listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 8765)
try { $listener.Start() } catch { Write-Error "Could not start local helper on 127.0.0.1:8765: $($_.Exception.Message)"; exit 1 }
Write-Host 'Webex local helper listening at http://127.0.0.1:8765' -ForegroundColor Cyan
Write-Host 'Press Ctrl+C to stop this helper.'
Start-Process 'http://127.0.0.1:8765/'
while ($true) {
    $client=$listener.AcceptTcpClient(); $stream=$client.GetStream(); $stream.ReadTimeout=5000
    try {
        $reader=[System.IO.StreamReader]::new($stream,[System.Text.Encoding]::ASCII,$false,1024,$true)
        $requestLine=$reader.ReadLine(); if (-not $requestLine) { $client.Close(); continue }
        $capture=[NativeMouse]::TakeCapture()
        if ($capture) { $pt=[ordered]@{x=$capture[1];y=$capture[2]}; if ($capture[0] -eq 1) { $script:State.manualEndPoint=$pt; $script:State.message='Webex X position calibrated.' } else { $script:State.manualConfirmPoint=$pt; $script:State.message='Webex confirmation position calibrated.' } }
        $headers=@{}; while ($true) { $line=$reader.ReadLine(); if ([string]::IsNullOrEmpty($line)) { break }; $idx=$line.IndexOf(':'); if ($idx -gt 0) { $headers[$line.Substring(0,$idx).Trim().ToLowerInvariant()]=$line.Substring($idx+1).Trim() } }
        $parts=$requestLine.Split(' '); $method=$parts[0]; $path=$parts[1].Split('?')[0]; $length=0; if ($headers.ContainsKey('content-length')) { $length=[int]$headers['content-length'] }
        $body=''; if ($length -gt 0) { $chars=New-Object char[] $length; $read=$reader.Read($chars,0,$length); if ($read -gt 0) { $body=-join $chars[0..($read-1)] } }
        $status='200 OK'; $contentType='application/json; charset=utf-8'; $response='{}'
        if ($method -eq 'OPTIONS') { $response='{}' }
        elseif ($method -eq 'GET' -and $path -eq '/') { $contentType='text/html; charset=utf-8'; $response=[System.IO.File]::ReadAllText((Join-Path $PSScriptRoot 'dashboard.html')) }
        elseif ($method -eq 'GET' -and $path -eq '/api/state') { $response=Get-StateJson }
        elseif ($method -eq 'POST' -and $path -eq '/api/calibrate') { $d=$body | ConvertFrom-Json; if ($d.target -eq 'x') { [NativeMouse]::ArmCapture(1); $script:State.message='Move the mouse over Webex X and press F8.' } else { [NativeMouse]::ArmCapture(2); $script:State.message='Move the mouse over the Leave/End confirmation and press F8.' }; $response=Get-StateJson }
        elseif ($method -eq 'POST' -and $path -eq '/api/config') {
            $d=$body | ConvertFrom-Json; $script:State.enabled=[bool]$d.enabled
            if ($null -ne $d.threshold) { $script:State.threshold=[int]$d.threshold }; if ($null -ne $d.durationSeconds) { $script:State.durationSeconds=[int]$d.durationSeconds }; if ($null -ne $d.offsetX) { $script:State.offsetX=[int]$d.offsetX }; if ($null -ne $d.offsetY) { $script:State.offsetY=[int]$d.offsetY }; if ($null -ne $d.realClick) { $script:State.realClick=[bool]$d.realClick }
            if (-not $script:State.enabled) { $script:State.phase='idle'; $script:State.belowSince=$null; $script:State.phaseText='Stopped'; $script:State.message='Monitoring stopped.' } else { $script:State.phase='watching'; $script:State.phaseText='Waiting for threshold'; $script:State.message='Monitoring enabled; start the extension on Webex.' }
            $response=Get-StateJson
        }
        elseif ($method -eq 'POST' -and $path -eq '/api/count') { $d=$body | ConvertFrom-Json; Handle-Count $d; $response=Get-StateJson }
        else { $status='404 Not Found'; $response='{"error":"not found"}' }
        $bytes=[System.Text.Encoding]::UTF8.GetBytes($response)
        $head="HTTP/1.1 $status`r`nContent-Type: $contentType`r`nContent-Length: $($bytes.Length)`r`nAccess-Control-Allow-Origin: *`r`nAccess-Control-Allow-Methods: GET, POST, OPTIONS`r`nAccess-Control-Allow-Headers: Content-Type`r`nConnection: close`r`n`r`n"
        $hb=[System.Text.Encoding]::ASCII.GetBytes($head); $stream.Write($hb,0,$hb.Length); $stream.Write($bytes,0,$bytes.Length); $stream.Flush()
    } catch { Write-Host "Request error: $($_.Exception.Message)" -ForegroundColor Red }
    finally { $stream.Dispose(); $client.Close() }
}
