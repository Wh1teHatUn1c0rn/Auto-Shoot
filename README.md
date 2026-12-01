# Auto-Shoot

Menu-driven troubleshooting scripts for helpdesk, tech support and system administrators (T1 to T3):
`autoshoot.ps1` for Windows and `autoshoot.sh` for Linux.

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

## License

MIT, see [LICENSE](LICENSE).
