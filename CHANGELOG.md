# Changelog

All notable changes to this project are listed here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/).

## [Unreleased]

## [1.0.0] - 2026-12-10

### Added

- `port-check.sh`: check up to 5 TCP ports on the machine's own public IP
  from the internet, with open / closed / filtered and what to check.
- `--self-test`: list listening TCP ports locally with ss, netstat or lsof.
- `--listening`: test the ports the machine listens on publicly.
- `--json`, `--quiet`, `--ipv6`, and exit codes for scripts.
- `PORT_CHECK_API` to use another checker.
