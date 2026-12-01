# Security policy

## Reporting a vulnerability

Please report security issues through
[private vulnerability reporting](https://github.com/Wh1teHatUn1c0rn/Auto-Shoot/security/advisories/new)
rather than a public issue, and allow time for a fix before discussing it in the open.

Include the version (the release you downloaded), what you ran, and what happened.

## What counts

- A password appearing on a command line, in the process list, in a log or in a report. Passwords are read without echo.
- An admin-only option (packet capture, repair, installing prerequisites) starting work without elevation.
- A repair starting without the typed confirmation, or `fsck` running on a mounted disk.

## What does not

- Findings about the machine you ran it on. Those belong to that machine, not to Auto-Shoot.

Only use this on systems you own or are authorized to test.

## Supported versions

The latest release is supported. Fixes go to `main` and into the next release; older versions are not patched.
