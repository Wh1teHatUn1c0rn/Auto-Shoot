#Requires -Version 5.1
# Auto-Shoot: T1-T3 troubleshooting toolkit for Windows
# Author: Vuk Markovic

function Test-IsAdmin {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    (New-Object Security.Principal.WindowsPrincipal $identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Assert-Admin([string]$What) {
    if (Test-IsAdmin) { return $true }
    # Write-Host, not Write-Output: anything written to the pipeline would become part of the return value
    Write-Host "$What needs an elevated PowerShell. Right-click PowerShell, choose Run as administrator, and run the script again."
    return $false
}

function Confirm-Action([string]$Question) {
    (Read-Host "$Question Type YES to continue") -ceq "YES"
}

# 0. Install prerequisites
function Install-Prerequisites {
    if (-not (Assert-Admin "Installing prerequisites")) { return }
    if (-not (Get-Command choco -ErrorAction SilentlyContinue)) {
        Write-Output "Installing Chocolatey..."
        Set-ExecutionPolicy Bypass -Scope Process -Force
        [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor 3072
        Invoke-Expression ((New-Object System.Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1'))
    }
    if (-not (Get-Command tshark -ErrorAction SilentlyContinue)) {
        Write-Output "Installing Wireshark (to open the captures from option 7)..."
        choco install wireshark -y
    }
    if (-not (Get-Command ssms -ErrorAction SilentlyContinue)) {
        Write-Output "Installing SQL Server Management Studio..."
        choco install sql-server-management-studio -y
    }
    if (-not (Get-PackageProvider -ListAvailable -Name NuGet -ErrorAction SilentlyContinue)) {
        Install-PackageProvider -Name NuGet -Force -Scope CurrentUser | Out-Null
    }
    Install-Module -Name SqlServer -Force -Scope CurrentUser -AllowClobber
    Install-Module -Name PSWindowsUpdate -Force -Scope CurrentUser
    Write-Output "All prerequisites installed."
}

# 1. Uptime
function Check-SystemUptime {
    $uptime = (Get-Date) - (Get-CimInstance Win32_OperatingSystem).LastBootUpTime
    Write-Output "System uptime: $($uptime.Days) days, $($uptime.Hours) hours, $($uptime.Minutes) minutes"
}

# 2. Disk space
function Get-DiskLines {
    Get-PSDrive -PSProvider FileSystem | Where-Object { $null -ne $_.Used } | ForEach-Object {
        $total = $_.Used + $_.Free
        $pctFree = if ($total -gt 0) { [math]::Round($_.Free / $total * 100, 1) } else { 0 }
        "Drive $($_.Name): $([math]::Round($_.Used / 1GB, 2)) GB used of $([math]::Round($total / 1GB, 2)) GB ($pctFree% free)"
    }
}
function Check-DiskSpace { Get-DiskLines | ForEach-Object { Write-Output $_ } }

# 3. Network
function Check-NetworkConnectivity {
    param([string]$PingTarget = "8.8.8.8", [string]$DnsName = "www.microsoft.com")
    Write-Output "Pinging $PingTarget..."
    if (Test-Connection -ComputerName $PingTarget -Count 2 -Quiet) { Write-Output "Internet (IP): reachable." }
    else { Write-Output "Internet (IP): unreachable. Check the cable, Wi-Fi or default gateway." }
    try {
        Resolve-DnsName -Name $DnsName -ErrorAction Stop | Out-Null
        Write-Output "DNS resolution: working."
    } catch {
        Write-Output "DNS resolution: failing. Check the DNS servers (ipconfig /all)."
    }
}

# 4. Service status
function Check-ServiceStatus {
    param([string]$ServiceName = "wuauserv")
    $service = Get-Service -Name $ServiceName -ErrorAction SilentlyContinue
    if ($null -eq $service) { Write-Output "Service '$ServiceName' not found." }
    else { Write-Output "Service '$($service.Name)' ($($service.DisplayName)) is $($service.Status), start type $($service.StartType)." }
}

# 5. SQL Server connectivity
function Test-DatabaseConnectivity {
    param([string]$ServerName, [string]$DatabaseName, [string]$Username, [Security.SecureString]$Password)
    if (-not ('System.Data.SqlClient.SqlConnection' -as [type])) {
        Write-Output "System.Data.SqlClient is not available in this PowerShell. Use Windows PowerShell 5.1, or Invoke-Sqlcmd from the SqlServer module."
        return
    }
    $plain = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($Password))
    $builder = New-Object System.Data.SqlClient.SqlConnectionStringBuilder
    $builder["Server"] = $ServerName
    $builder["Database"] = $DatabaseName
    $builder["User Id"] = $Username
    $builder["Password"] = $plain
    $builder["Connect Timeout"] = 5
    $connection = New-Object System.Data.SqlClient.SqlConnection($builder.ConnectionString)
    try {
        $connection.Open()
        Write-Output "Connected to $DatabaseName on $ServerName (SQL Server $($connection.ServerVersion))."
    } catch {
        Write-Output "Could not connect to $DatabaseName on ${ServerName}: $($_.Exception.Message)"
    } finally {
        $connection.Dispose()
        $plain = $null
    }
}

# 6. Log correlation: errors from every log on one timeline
function Correlate-Logs {
    param([int]$Hours = 24)
    $since = (Get-Date).AddHours(-$Hours)
    Write-Output "Collecting errors from the last $Hours hours..."
    $events = @()
    foreach ($log in "System", "Application") {
        $events += Get-WinEvent -FilterHashtable @{ LogName = $log; Level = 1, 2; StartTime = $since } -MaxEvents 200 -ErrorAction SilentlyContinue
    }
    if (Test-IsAdmin) {
        # Security has no error level: failures are audit-failure events
        $events += Get-WinEvent -FilterHashtable @{ LogName = "Security"; Keywords = 4503599627370496; StartTime = $since } -MaxEvents 200 -ErrorAction SilentlyContinue
    } else {
        Write-Output "(Run elevated to include Security audit failures such as failed logons.)"
    }
    if (-not $events) { Write-Output "No errors logged in the last $Hours hours."; return }
    $events | Sort-Object TimeCreated -Descending | Select-Object -First 40 | ForEach-Object {
        $msg = ($_.Message -split "`r?`n")[0]
        Write-Output ("{0:yyyy-MM-dd HH:mm:ss}  {1,-11} {2,-28} {3}" -f $_.TimeCreated, $_.LogName, $_.ProviderName, $msg)
    }
    Write-Output "Most frequent sources:"
    $events | Group-Object ProviderName | Sort-Object Count -Descending | Select-Object -First 5 |
        ForEach-Object { Write-Output ("  {0,4} x {1}" -f $_.Count, $_.Name) }
}

# 7. Packet capture with Windows' built-in pktmon
function Capture-NetworkPackets {
    param([int]$Seconds = 30)
    if (-not (Assert-Admin "Packet capture")) { return }
    if (-not (Get-Command pktmon -ErrorAction SilentlyContinue)) { Write-Output "pktmon is not available (needs Windows 10 1809 or later)."; return }
    $stamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $etl = Join-Path (Get-Location) "capture-$stamp.etl"
    $pcap = [IO.Path]::ChangeExtension($etl, ".pcapng")
    Write-Output "Capturing all traffic for $Seconds seconds..."
    $started = pktmon start --capture --pkt-size 0 --file-name $etl 2>&1
    if ($LASTEXITCODE -ne 0) { Write-Output "pktmon could not start: $($started -join ' ')"; return }
    Start-Sleep -Seconds $Seconds
    pktmon stop | Out-Null
    if (-not (Test-Path $etl)) { Write-Output "pktmon did not write a capture file."; return }
    pktmon etl2pcap $etl --out $pcap 2>&1 | Out-Null
    if ((Test-Path $pcap) -and (Get-Item $pcap).Length -gt 0) {
        Remove-Item $etl -ErrorAction SilentlyContinue
        Write-Output "Capture saved to $pcap. Open it in Wireshark."
    } else {
        Remove-Item $pcap -ErrorAction SilentlyContinue
        Write-Output "Capture saved to $etl. This Windows version cannot convert it to pcapng; open it with Microsoft Network Monitor or pktmon format."
    }
}

# 8. System file repair
function Rebuild-SystemComponents {
    if (-not (Assert-Admin "System repair")) { return }
    if (-not (Confirm-Action "This runs DISM RestoreHealth and SFC, which can take 15-30 minutes.")) { Write-Output "Cancelled."; return }
    Write-Output "Repairing the component store (DISM)..."
    DISM /Online /Cleanup-Image /RestoreHealth
    $dism = $LASTEXITCODE
    Write-Output "Checking system files (SFC)..."
    sfc /scannow
    $sfc = $LASTEXITCODE
    Write-Output "DISM exit code: $dism. SFC exit code: $sfc (0 means no problems or all repaired)."
    Write-Output "Boot problems: start Windows Recovery Environment > Troubleshoot > Command Prompt, then run bootrec /fixmbr, bootrec /fixboot and bootrec /rebuildbcd. bootrec only exists there."
}

# 9. Processes: live CPU % over one second, plus memory
function Analyze-Processes {
    Write-Output "Sampling CPU for one second..."
    $cores = [Environment]::ProcessorCount
    $first = @{}
    Get-Process | ForEach-Object { if ($_.CPU -ne $null) { $first[$_.Id] = $_.TotalProcessorTime.TotalSeconds } }
    Start-Sleep -Seconds 1
    Get-Process | Where-Object { $first.ContainsKey($_.Id) -and $_.CPU -ne $null } | ForEach-Object {
        [pscustomobject]@{
            Name   = $_.ProcessName
            Id     = $_.Id
            CpuPct = [math]::Round(($_.TotalProcessorTime.TotalSeconds - $first[$_.Id]) / $cores * 100, 1)
            MemMB  = [math]::Round($_.WorkingSet64 / 1MB, 1)
        }
    } | Sort-Object CpuPct, MemMB -Descending | Select-Object -First 10 | ForEach-Object {
        Write-Output ("{0,-28} pid {1,-7} CPU {2,5}%   memory {3,8} MB" -f $_.Name, $_.Id, $_.CpuPct, $_.MemMB)
    }
}

# 10. Remote access: ping and the RDP port
function Test-RemoteAccess {
    param([string]$RemoteHost)
    if ([string]::IsNullOrWhiteSpace($RemoteHost)) { Write-Output "No host given."; return }
    $ping = Test-Connection -ComputerName $RemoteHost -Count 2 -Quiet -ErrorAction SilentlyContinue
    $rdp = Test-NetConnection -ComputerName $RemoteHost -Port 3389 -InformationLevel Quiet -WarningAction SilentlyContinue -ErrorAction SilentlyContinue
    Write-Output "Ping to ${RemoteHost}: $(if ($ping) { 'answers' } else { 'no answer (ICMP may be blocked)' })"
    Write-Output "RDP (TCP 3389) on ${RemoteHost}: $(if ($rdp) { 'open, RDP is reachable' } else { 'not reachable' })"
}

# 11. Audit report
function Generate-AuditReport {
    param([string]$Folder = [Environment]::GetFolderPath("Desktop"))
    if (-not $Folder -or -not (Test-Path $Folder)) { $Folder = (Get-Location).Path }
    $reportPath = Join-Path $Folder "AuditReport-$(Get-Date -Format yyyyMMdd-HHmm).txt"
    $os = Get-CimInstance Win32_OperatingSystem
    $uptime = (Get-Date) - $os.LastBootUpTime
    $cpu = (Get-CimInstance Win32_Processor | Measure-Object -Property LoadPercentage -Average).Average
    $memUsed = [math]::Round(($os.TotalVisibleMemorySize - $os.FreePhysicalMemory) / $os.TotalVisibleMemorySize * 100, 2)
@"
System Audit Report, $(Get-Date -Format "yyyy-MM-dd HH:mm")
==================================================
Computer: $env:COMPUTERNAME
Operating system: $($os.Caption) $($os.Version) ($($os.OSArchitecture))
Uptime: $($uptime.Days) days, $($uptime.Hours) hours
CPU load: $cpu%
Memory in use: $memUsed%
Disks:
$((Get-DiskLines | ForEach-Object { "  $_" }) -join "`r`n")
"@ | Out-File -FilePath $reportPath -Encoding utf8
    Write-Output "Audit report saved to $reportPath"
}

function Show-Menu {
    Clear-Host
    Write-Output "=================================="
    Write-Output " Auto-Shoot: T1/T2/T3 troubleshooting"
    Write-Output "=================================="
    Write-Output "0. Install prerequisites (admin)"
    Write-Output "1. System uptime"
    Write-Output "2. Disk space"
    Write-Output "3. Network connectivity"
    Write-Output "4. Service status"
    Write-Output "5. SQL Server connectivity"
    Write-Output "6. Error log timeline"
    Write-Output "7. Packet capture (admin)"
    Write-Output "8. Repair system files (admin)"
    Write-Output "9. Top processes by CPU"
    Write-Output "10. Remote access test (ping + RDP)"
    Write-Output "11. Audit report"
    Write-Output "12. Exit"
    Write-Output "=================================="
}

function Start-AutoShoot {
    $running = $true
    while ($running) {
        Show-Menu
        $choice = Read-Host "Enter your choice"
        switch ($choice) {
            "0" { Install-Prerequisites }
            "1" { Check-SystemUptime }
            "2" { Check-DiskSpace }
            "3" { Check-NetworkConnectivity }
            "4" {
                $service = Read-Host "Service name (default: wuauserv)"
                if ([string]::IsNullOrWhiteSpace($service)) { $service = "wuauserv" }
                Check-ServiceStatus -ServiceName $service
            }
            "5" {
                $server = Read-Host "Database server"
                $database = Read-Host "Database name"
                $username = Read-Host "Username"
                $password = Read-Host "Password" -AsSecureString
                Test-DatabaseConnectivity -ServerName $server -DatabaseName $database -Username $username -Password $password
            }
            "6" { Correlate-Logs }
            "7" {
                $seconds = Read-Host "Seconds to capture (default 30)"
                if ($seconds -notmatch '^\d+$') { $seconds = 30 }
                Capture-NetworkPackets -Seconds ([int]$seconds)
            }
            "8" { Rebuild-SystemComponents }
            "9" { Analyze-Processes }
            "10" { Test-RemoteAccess -RemoteHost (Read-Host "Remote host name or IP") }
            "11" { Generate-AuditReport }
            "12" { $running = $false }
            default { Write-Output "Invalid choice. Pick a number from the menu." }
        }
        if ($running) { [void](Read-Host "Press Enter to continue") }
    }
}

# Run the menu when the script is started; dot-sourcing it (as the tests do) only loads the functions.
if ($MyInvocation.InvocationName -ne '.') { Start-AutoShoot }
