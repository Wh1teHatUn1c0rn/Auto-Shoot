# Auto-Shoot

[![test](https://github.com/Wh1teHatUn1c0rn/Auto-Shoot/actions/workflows/test.yml/badge.svg)](https://github.com/Wh1teHatUn1c0rn/Auto-Shoot/actions/workflows/test.yml)
[![release](https://img.shields.io/github/v/release/Wh1teHatUn1c0rn/Auto-Shoot)](https://github.com/Wh1teHatUn1c0rn/Auto-Shoot/releases/latest)
[![platforms](https://img.shields.io/badge/platforms-Windows%20%7C%20Linux-blue)](#windows)
[![license](https://img.shields.io/github/license/Wh1teHatUn1c0rn/Auto-Shoot)](LICENSE)

Menu-driven troubleshooting scripts for helpdesk, tech support and system administrators (T1 to T3):
`autoshoot.ps1` for Windows and `autoshoot.sh` for Linux. Download both from the
[latest release](https://github.com/Wh1teHatUn1c0rn/Auto-Shoot/releases/latest), or clone the repository.

## What each script checks

| Check | Windows (`autoshoot.ps1`) | Linux (`autoshoot.sh`) |
|---|---|---|
| Uptime | days, hours, minutes since boot | uptime and load average |
| Disk space | used and total per drive, % free | `df` for real filesystems only |
| Network | ping 8.8.8.8 and DNS resolution | ping 8.8.8.8 and DNS resolution |
| Services | status and start type | `systemctl` status with recent log lines |
| Database | SQL Server login test | MySQL or MariaDB login test |
| Logs | errors from System, Application and (elevated) Security audit failures on one timeline, with the noisiest sources | `journalctl` errors from the last hour |
| Packet capture | built-in `pktmon`, saved as `.pcapng` for Wireshark (elevated) | `tcpdump` on the default interface for a set time (sudo) |
| Repair | DISM RestoreHealth and SFC, after confirmation (elevated) | finishes interrupted package installs and regenerates GRUB, after confirmation (sudo) |
| Processes | top 10 by live CPU %, with memory | top 10 by CPU |
| Remote access | ping and the RDP port (TCP 3389) | SSH port 22 and key-based login |
| Audit report | text report with OS, uptime, CPU, memory and disks | text report with uptime, disks, memory, processes and recent errors |

Passwords are read without echo and never placed on a command line.

## Windows

Requirements: Windows PowerShell 5.1 or PowerShell 7. Packet capture, repair and installing prerequisites need an elevated PowerShell (Run as administrator); the script says so instead of failing halfway.

```powershell
Set-ExecutionPolicy -Scope Process Bypass
.\autoshoot.ps1
```

Option 0 installs Chocolatey, Wireshark (to open captures), SQL Server Management Studio and the `SqlServer` and `PSWindowsUpdate` modules. The SQL Server test uses `System.Data.SqlClient`, which ships with Windows PowerShell 5.1.

Bootloader repair (`bootrec`) only exists inside the Windows Recovery Environment, so the repair option prints the exact steps for it instead of pretending to run it.

## Linux

Requirements: bash, plus `tcpdump`, `tshark` and a MySQL client for the matching options. Option 1 installs them with apt, dnf, yum or pacman.

```bash
chmod +x autoshoot.sh
./autoshoot.sh
```

Filesystem checks (`fsck`) must never run on mounted disks, so the repair option tells you to run them from recovery mode instead.

## Tests

```powershell
powershell -File tests\Run-Tests.ps1      # Windows PowerShell 5.1 (pwsh works too)
```
```bash
bash tests/test_autoshoot.sh               # Linux
```

Only read-only checks run for real. The admin-only actions (capture, repair, installing) are run with elevation switched off, and must refuse without starting anything.

- **Windows, 14 tests:**
  - uptime, disk figures that add up, and service status for real and unknown services
  - process CPU %
  - an unreachable host that must never be called reachable
  - network and DNS failures reported as failures
  - the audit report, written to a temporary folder
  - the error timeline
  - the admin-only refusals
  - the menu, driven with scripted answers through options, bad input and exit
- **Linux, 11 tests:** drives `autoshoot.sh` through every option that needs neither sudo nor extra services. It then checks the output, the exit code, that the shell reported no errors, and the audit report.

GitHub Actions runs them on Windows PowerShell 5.1, PowerShell 7 and Ubuntu, together with PSScriptAnalyzer and shellcheck.

## Verifying a download

Release files are built by GitHub Actions, which signs a record of how each one was built.
To check that a file you downloaded came from this repository's CI, use the GitHub CLI:

```bash
gh attestation verify autoshoot.ps1 --repo Wh1teHatUn1c0rn/Auto-Shoot
```

## License

MIT, see [LICENSE](LICENSE).
