# zn-motd

A message of the day for Linux servers: system info, resource usage, services, who is logged in, and whether a reboot is pending. It shows at every interactive login, or whenever you run `zn-motd` (or `motd`).

![preview](assets/preview.png)

```
System Info:
  OS Name     : Debian GNU/Linux 13 (trixie)
  OS Version  : 13
  Kernel      : Linux 6.12.118+deb13-amd64
  Uptime      : 3 days, 4 hours, 12 minutes
  IP          : 10.0.0.12 (eth0)
  Public IP   : 203.0.113.7 (Example Networks)

Resources Usage:
  CPU         : 4% (4 CPU)
  Memory      : 31.20% (4.9Gi / 15.6Gi)
  Disk        : 42.10% (39.2Gi / 93.1Gi) (/)

Services:
  docker:   active    nginx:    active    postgresql: active

Active Logins:
  User  | Terminal   | Session Start    | From
  admin | sshd pts/0 | 2026-12-05 09:14 | 10.0.0.5
```

## Install

System-wide: installs to `/opt/zn-motd` (available to all users as `zn-motd` and `motd`) and shows at every user's interactive login:

```sh
curl -fsSL https://github.com/zharfanug/zn-motd/releases/latest/download/install.sh | sudo sh
```

Current user only: installs to `~/.local/zn-motd`. It does not show at login. The installer prints the line to add to your `~/.profile` if you want it to:

```sh
curl -fsSL https://github.com/zharfanug/zn-motd/releases/latest/download/install.sh | sh
```

No curl? Use `wget -qO- <url> | sh` instead.

The installer uses the bash build when bash is available and the POSIX `sh` build otherwise, and verifies the download against its published SHA-256 checksum.

Installing over zn-motd v3 or older replaces it: it removes `/etc/profile.d/.zn-motd.sh`, and `motd` now runs the new version.

`motd` is a link to `zn-motd`: `/usr/local/bin/motd` for a system-wide install, `~/.local/zn-motd/bin/motd` for the current user. Install and update replace anything else named `/usr/local/bin/motd`.

## Usage

```
zn-motd [-i] [-r] [-s] [-l] [-b]
```

| Option | Shows |
|---|---|
| (none) | The sections set in the settings file (all by default) |
| `-i` | System info: OS, kernel, uptime, local IPs, public IP |
| `-r` | Resource usage: CPU, memory, disks |
| `-s` | Services and their state |
| `-l` | Active logins |
| `-b` | Pending reboot (nothing if none) |
| `-U` | Update to the latest release |
| `-v`, `--version` | Show version |
| `-h`, `--help` | Show help |

Options can be combined: `zn-motd -i -l`.

## When it shows at login

A system-wide install adds `/etc/profile.d/zn-motd.sh`. It runs zn-motd only for an **interactive** login shell on a terminal. It stays silent for `scp`, `rsync`, `ssh host command` and display managers. zn-motd runs as its own process, so an error in it can never stop a login.

To stop it showing at login, delete `/etc/profile.d/zn-motd.sh` (an update puts it back) or uninstall.

## Settings

`/opt/zn-motd/conf/zn-motd.conf` for a system-wide install (applies to everyone), or `~/.local/zn-motd/conf/zn-motd.conf`. Updates keep your changes.

| Setting | Default | Meaning |
|---|---|---|
| `sections` | `info resources services logins reboot` | Sections shown, in this order |
| `exclude_services` | (empty) | Services to hide: a regular expression matched against the start of the name, e.g. `mysql\|nginx` |
| `include_services` | (empty) | Services to show even if hidden |
| `warn_usage` / `max_usage` | `50` / `85` | Percent at which CPU, memory and disks turn yellow / red |
| `public_ip` | `yes` | Look up the public IP and its network at [ifconfig.co](https://ifconfig.co) |
| `update_check` | `yes` | Say when a newer zn-motd is out |

Common system services (cron, dbus, getty, systemd-*, ssh, ...) are hidden unless listed in `include_services`.

## Network

zn-motd makes two lookups, each at most once a day per user and cached in `~/.cache/zn-motd`:
- the public IP (`ifconfig.co`);
- the latest zn-motd version.

Each waits 3 seconds at most. A failed lookup isn't retried for an hour, so a server without internet access doesn't wait at every login. Turn either off in the settings.

## Supported systems

- **Tested:** AlmaLinux 8-10, Amazon Linux 1/2/2023, CentOS 7, 8 and Stream 9/10, Debian 8-13, Oracle Linux 9/10, RHEL 7-10, Rocky Linux 8-10, SLES 12/15/16, Ubuntu 14.04-26.04, and Alpine. Both the bash and the POSIX `sh` build are tested on each.
- **Services:** systemd, OpenRC and SysV init.
- **CPU usage:** instant when `sysstat` is collecting data (`apt install sysstat`, `systemctl enable --now sysstat`). Otherwise it takes a one-second sample.

Needs `awk`, `sed` and `grep`. `curl` or `wget` is needed only for the network lookups.

## Update

```sh
sudo zn-motd -U   # system-wide install
zn-motd -U        # current-user install
```

## Uninstall

```sh
sudo rm -rf /opt/zn-motd /usr/local/bin/zn-motd /usr/local/bin/motd /etc/profile.d/zn-motd.sh   # system-wide
rm -rf ~/.local/zn-motd                                                                          # current user
rm -rf ~/.cache/zn-motd                                                                          # cached lookups, per user
```

## License

[GPL-3.0-or-later](LICENSE)
