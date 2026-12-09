# Changelog

## v4.1.2 - 2026-12-09

### Changed
- fprintd (fingerprint reader) hidden by default. Show it with `include_services`.

## v4.1.1 - 2026-12-09

### Changed
- More system services hidden by default: abrt, akmods, atd, authselect, dkms, fips, flatpak, foomaticrip, gssproxy, intel_lpmd, kmsconvt, livesys, lm_sensors, mcelog, nfsdcld, pcscd, plasma-setup, plasmalogin, plocate, rpcbind, smartd, stratisd, unbound-anchor, uresourced, vboxservice. Show any of them with `include_services`.

## v4.1.0 - 2026-12-09

### Added
- `motd` runs zn-motd again, alongside `zn-motd`: `/usr/local/bin/motd` for a system-wide install, `~/.local/zn-motd/bin/motd` for the current user. Install and update replace anything else at `/usr/local/bin/motd`.

## v4.0.0 - 2026-12-05

Rewrite, sharing install and update with the other zn tools. Installing it
replaces v3 and older automatically.

### Added
- Settings file (`/opt/zn-motd/conf/zn-motd.conf`) that updates keep. In v3, settings were edited inside the script and lost on every update.
- `sections` setting to choose what shows at login; `public_ip` and `update_check` settings to turn the lookups off.
- Bash and POSIX `sh` builds; the installer picks one and verifies its SHA-256 checksum.
- Tested on AlmaLinux, Amazon Linux, CentOS, Debian, Oracle Linux, RHEL, Rocky Linux, SLES, Ubuntu and Alpine (see README).

### Changed
- The command is `zn-motd` (was `motd`), installed to `/opt/zn-motd` (root) or `~/.local/zn-motd` (user).
- Options are `-i`, `-r`, `-s`, `-l`, `-b` (were `--info/-I`, `--resources/-R`, `--service/-S`, `--logins/-L`, `--reboot`); `-v` shows the version (was `-V`); `-U` updates (was `--update`).
- Shows at login only for interactive shells on a terminal: no output in `scp`, `rsync`, `ssh host command` or display manager sessions.
- The update notice only appears for a newer release, and says the exact command to run.
- Lookups are cached in `~/.cache/zn-motd` (was `~/.zn-motd`, removed automatically). A failed lookup waits an hour before retrying, so logins on servers without internet access don't wait every time.

### Fixed
- Active Logins parse every `who` format seen in the wild: terminals of one or two words (`sshd pts/0`, `sshd`, `seat0`), ISO and `Nov 4` dates, `who -H` headers, busybox, and uutils on Ubuntu 26.04.
- No false "Reboot Required" inside containers.
- A missing `awk` gives one clear error instead of a screen of errors.
- `/etc/os-release` is read, not run as shell code.

## v3.0.0 — 2026-11-24

3.0.0: fix a login lockup when installed to /etc/profile.d, exclude bluetooth/nvidia services by default, and switch distribution to GitHub Releases (checksum-verified) instead of a floating git tag

