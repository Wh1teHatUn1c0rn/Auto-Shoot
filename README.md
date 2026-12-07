# Auto-Shoot

[![test](https://github.com/Wh1teHatUn1c0rn/Auto-Shoot/actions/workflows/test.yml/badge.svg)](https://github.com/Wh1teHatUn1c0rn/Auto-Shoot/actions/workflows/test.yml)
[![release](https://img.shields.io/github/v/release/Wh1teHatUn1c0rn/Auto-Shoot)](https://github.com/Wh1teHatUn1c0rn/Auto-Shoot/releases/latest)
[![platforms](https://img.shields.io/badge/platforms-Windows%20%7C%20Linux-blue)](#usage)
[![license](https://img.shields.io/github/license/Wh1teHatUn1c0rn/Auto-Shoot)](LICENSE)

Menu-driven troubleshooting scripts for helpdesk and sysadmins: `autoshoot.ps1` (Windows) and
`autoshoot.sh` (Linux). Download both from the
[latest release](https://github.com/Wh1teHatUn1c0rn/Auto-Shoot/releases/latest), or clone the repo.

## Architecture

![Auto-Shoot architecture: the interactive menu, read-only checks, and admin actions behind an elevation check](docs/architecture.drawio.svg)

The SVG carries its draw.io source, so it opens for editing in [draw.io](https://app.diagrams.net).

## What each script does

Uptime, disk space, network (ping + DNS), service status, a database login test (SQL Server /
MySQL), an errors-on-one-timeline log view, packet capture (`pktmon` / `tcpdump`), guided repair
(DISM+SFC / package and GRUB fixes, after confirmation), top processes, remote-access checks
(RDP / SSH), and a text audit report. Passwords are read without echo and never put on a command line.

Admin-only actions (capture, repair, installs) say when they need elevation instead of failing
halfway, and operations that are unsafe on a running system — `bootrec`, `fsck` — print the
recovery-mode steps rather than pretending to run.

## Usage

```powershell
Set-ExecutionPolicy -Scope Process Bypass
.\autoshoot.ps1      # Windows PowerShell 5.1 or 7; option 0 installs prerequisites
```

```bash
chmod +x autoshoot.sh && ./autoshoot.sh      # Linux; option 1 installs tools via your package manager
```

## Tests & releases

```powershell
pwsh -File tests\Run-Tests.ps1     # Windows (5.1 and 7)
```
```bash
bash tests/test_autoshoot.sh       # Linux
```

Only read-only checks run for real; the admin-only actions are tested with elevation off and must
refuse without starting anything. 14 Windows tests and 11 Linux tests drive the menus end to end. CI
runs on PowerShell 5.1/7 and Ubuntu with PSScriptAnalyzer and shellcheck. Release provenance:
`gh attestation verify autoshoot.ps1 --repo Wh1teHatUn1c0rn/Auto-Shoot`.

## License

MIT, see [LICENSE](LICENSE).
