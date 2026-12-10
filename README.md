# Auto-Shoot

Menu-driven troubleshooting scripts for helpdesk and sysadmins: `autoshoot.ps1` for Windows and
`autoshoot.sh` for Linux.

## What they do

Uptime, disk space, network (ping and DNS), service status, a database login test (SQL Server,
MySQL), recent errors from the logs on one timeline, packet capture (`pktmon`, `tcpdump`), repairs
(DISM and SFC on Windows, package and GRUB fixes on Linux, each one after you confirm), top
processes, RDP and SSH checks, and a text report. Passwords are never shown or put on a command
line.

Actions that need admin rights say so before they start. Commands that are unsafe on a running
system, like `bootrec` and `fsck`, print the recovery-mode steps instead of running.

![Auto-Shoot architecture](docs/architecture.drawio.svg)

## Usage

Download both scripts from the [latest release](https://github.com/Wh1teHatUn1c0rn/Auto-Shoot/releases/latest),
or clone the repo.

```powershell
Set-ExecutionPolicy -Scope Process Bypass
.\autoshoot.ps1      # Windows PowerShell 5.1 or 7; option 0 installs what it needs
```

```bash
chmod +x autoshoot.sh && ./autoshoot.sh      # Linux; option 1 installs tools with your package manager
```

## Tests

```powershell
pwsh -File tests\Run-Tests.ps1     # Windows
```

```bash
bash tests/test_autoshoot.sh       # Linux
```

## License

MIT, see [LICENSE](LICENSE).
