# Tests for autoshoot.ps1 (no Pester needed). Run: powershell -File tests\Run-Tests.ps1
# Only read-only checks run for real. Admin-only actions are tested with elevation switched off.
$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "..\autoshoot.ps1")

$script:passed = 0
$script:failed = @()
function Test([string]$Name, [scriptblock]$Body) {
    try { & $Body; $script:passed++; Write-Host "  ok    $Name" }
    catch { $script:failed += $Name; Write-Host "  FAIL  $Name : $($_.Exception.Message)" -ForegroundColor Red }
}
function Assert($Condition, [string]$Message = "assertion failed") { if (-not $Condition) { throw $Message } }

$sandbox = Join-Path ([IO.Path]::GetTempPath()) ("autoshoot-tests-" + [guid]::NewGuid().ToString("N").Substring(0, 8))
New-Item -ItemType Directory -Path $sandbox | Out-Null
Write-Host "Auto-Shoot tests (PowerShell $($PSVersionTable.PSVersion))"

Test "uptime is reported in days, hours and minutes" {
    Assert ((Check-SystemUptime) -match '^System uptime: \d+ days, \d+ hours, \d+ minutes$')
}
Test "disk lines show used, total and free with sane numbers" {
    foreach ($line in @(Get-DiskLines)) {
        Assert ($line -match '^Drive (\w+): ([\d.]+) GB used of ([\d.]+) GB \(([\d.]+)% free\)$') "bad line: $line"
        Assert ([double]$Matches[2] -le [double]$Matches[3]) "used exceeds total: $line"
        Assert ([double]$Matches[3] -lt 100000) "implausible total: $line"
    }
}
Test "unknown service is reported as not found" {
    Assert ((Check-ServiceStatus -ServiceName "no-such-service-xyz") -eq "Service 'no-such-service-xyz' not found.")
}
Test "known service shows status and start type" {
    Assert ((Check-ServiceStatus -ServiceName "EventLog") -match "^Service 'EventLog' .* is \w+, start type \w+\.$")
}
Test "top processes: at most 10 lines with CPU % and memory" {
    $lines = @(Analyze-Processes | Select-Object -Skip 1)
    Assert ($lines.Count -ge 1 -and $lines.Count -le 10) "got $($lines.Count) lines"
    foreach ($l in $lines) { Assert ($l -match 'CPU\s+[\d.]+%\s+memory\s+[\d.]+ MB') "bad line: $l" }
}
Test "unreachable host is never reported as reachable" {
    $out = (Test-RemoteAccess -RemoteHost "no-such-host.invalid") -join "`n"
    Assert ($out -match 'not reachable' -and $out -notmatch 'is reachable|successful') $out
}
Test "network check reports failures for an unreachable IP and an unknown name" {
    # 192.0.2.1 is TEST-NET-1 (never routed); .invalid names never resolve
    $out = (Check-NetworkConnectivity -PingTarget "192.0.2.1" -DnsName "no-such-host.invalid") -join "`n"
    Assert ($out -match 'Internet \(IP\): unreachable' -and $out -match 'DNS resolution: failing') $out
}
Test "audit report is written to the chosen folder" {
    $msg = Generate-AuditReport -Folder $sandbox
    $file = Get-ChildItem $sandbox -Filter "AuditReport-*.txt" | Select-Object -First 1
    Assert ($file -and $msg -match [regex]::Escape($file.FullName)) "no report"
    $text = Get-Content $file.FullName -Raw
    Assert ($text -match 'Operating system:' -and $text -match 'Drive \w+: [\d.]+ GB used of') "report content"
}
Test "error log timeline runs" {
    $out = @(Correlate-Logs -Hours 1)
    Assert ($out[0] -match '^Collecting errors')
}

# admin-only actions must refuse cleanly when not elevated, without starting anything
function Test-IsAdmin { $false }
foreach ($case in @(
        @{ Name = "packet capture"; Run = { Capture-NetworkPackets -Seconds 1 } },
        @{ Name = "system repair"; Run = { Rebuild-SystemComponents } },
        @{ Name = "install prerequisites"; Run = { Install-Prerequisites } })) {
    Test "$($case.Name) refuses without elevation" {
        $out = (& $case.Run 6>&1 | Out-String)
        Assert ($out -match 'needs an elevated PowerShell') $out
        Assert ($out -notmatch 'Capturing all traffic|Repairing the component store|Installing Chocolatey|Installing Wireshark|All prerequisites installed') "it started anyway: $out"
    }
}

# the menu, driven with scripted answers
$global:answers = $null
function Read-Host { param([string]$Prompt, [switch]$AsSecureString) $global:answers.Dequeue() }
function Clear-Host { }
Test "menu runs options, rejects bad input and exits" {
    $global:answers = [System.Collections.Queue]::new(@("1", "", "99", "", "12"))
    $out = (Start-AutoShoot | Out-String)
    Assert ($out -match 'System uptime:') "uptime missing"
    Assert ($out -match 'Invalid choice') "invalid choice message missing"
    Assert ($global:answers.Count -eq 0) "menu did not exit on 12"
}
Test "repair asks for confirmation and cancels on anything but YES" {
    function Test-IsAdmin { $true }
    $global:answers = [System.Collections.Queue]::new(@("no"))
    $out = (Rebuild-SystemComponents | Out-String)
    Assert ($out -match 'Cancelled') $out
}

& "$env:SystemRoot\System32\icacls.exe" $sandbox /reset /T /C /Q 2>$null | Out-Null
Remove-Item -Recurse -Force $sandbox -ErrorAction SilentlyContinue
Write-Host ""
Write-Host "$script:passed passed, $($script:failed.Count) failed"
if ($script:failed.Count) { exit 1 }
