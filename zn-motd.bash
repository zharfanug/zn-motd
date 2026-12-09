#!/usr/bin/env bash
# zn-motd v4.1.2 - https://github.com/zharfanug/zn-motd
# SPDX-License-Identifier: GPL-3.0-or-later

TOOL_NAME=zn-motd
TOOL_REPO=zharfanug/zn-motd
TOOL_VERSION=4.1.2

# Logging and colors.

LOG_FILE=${LOG_FILE:-/tmp/${TOOL_NAME}.log}
LOG_TO_FILE=${LOG_TO_FILE:-false}

# shellcheck disable=SC2034
if [ -t 2 ]; then
  ESC=$(printf '\033')
  R="${ESC}[1;31m"
  G="${ESC}[1;32m"
  Y="${ESC}[1;33m"
  B="${ESC}[1;34m"
  DIM="${ESC}[2m"
  C0="${ESC}[0m"
else
  R='' G='' Y='' B='' DIM='' C0=''
fi

log_format() {
  _zn_level=$1
  shift
  _zn_ts=$(date '+%Y-%m-%d %H:%M:%S %z')
  _zn_msg="$_zn_ts - $_zn_level : $*"

  case $_zn_level in
    WARN)  printf '%s\n' "$_zn_ts - ${Y}WARN${C0} : $*" >&2 ;;
    ERROR) printf '%s\n' "$_zn_ts - ${R}ERROR${C0} : $*" >&2 ;;
    *)     printf '%s\n' "$_zn_msg" ;;
  esac

  if [ "$LOG_TO_FILE" = "true" ]; then
    printf '%s\n' "$_zn_msg" >>"$LOG_FILE"
  fi
}

log()       { log_format INFO "$@"; }
log_warn()  { log_format WARN "$@"; }
log_error() { log_format ERROR "$@"; }

die() {
  log_error "$@"
  exit 1
}

# Dependency guards.

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "Required command not found: $1"
}

require_cmd_list() {
  for _zn_cmd do
    require_cmd "$_zn_cmd"
  done
}

is_root() {
  [ "$(id -u)" -eq 0 ]
}

# Downloading release assets and verifying checksums.

# Where release assets come from. ZN_DL_BASE may point to a URL or to a local
# directory holding the same files (offline install).
zn_asset_base() {
  printf '%s\n' "${ZN_DL_BASE:-https://github.com/${TOOL_REPO}/releases/latest/download}"
}

# download URL OUTPUT: curl, falling back to wget. Returns non-zero on failure.
download() {
  _zn_url=$1
  _zn_out=$2

  if command -v curl >/dev/null 2>&1; then
    curl -fsSL --connect-timeout 5 --max-time 60 -o "$_zn_out" "$_zn_url"
  elif command -v wget >/dev/null 2>&1; then
    wget -qO "$_zn_out" --timeout=10 --tries=1 "$_zn_url"
  else
    log_error "Neither curl nor wget is available, please install one of them"
    return 1
  fi
}

# fetch_asset NAME OUTPUT: get one release asset from zn_asset_base.
fetch_asset() {
  _zn_base=$(zn_asset_base)
  if [ -d "$_zn_base" ]; then
    cp "$_zn_base/$1" "$2" 2>/dev/null
  else
    download "$_zn_base/$1" "$2"
  fi
}

# sha256_of FILE: prints the hash, or nothing if no sha256 tool exists.
sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | awk '{print $1}'
  elif command -v sha256 >/dev/null 2>&1; then
    sha256 -q "$1"
  fi
}

# verify_sha256 FILE HASH_FILE: 0 = verified or skipped (with warning),
# 1 = mismatch.
verify_sha256() {
  _zn_expected=$(awk '{print $1; exit}' "$2" 2>/dev/null)
  if [ -z "$_zn_expected" ]; then
    log_warn "Checksum file is empty, checksum NOT verified"
    return 0
  fi

  _zn_actual=$(sha256_of "$1")
  if [ -z "$_zn_actual" ]; then
    log_warn "No sha256 tool found (sha256sum/shasum/sha256), checksum NOT verified"
    return 0
  fi

  if [ "$_zn_expected" != "$_zn_actual" ]; then
    log_error "Checksum mismatch for ${1##*/} (expected $_zn_expected, got $_zn_actual)"
    return 1
  fi

  log "Checksum verified"
}

# Installing a tool: /opt/<tool> as root, ~/.local/<tool> otherwise.

zn_default_prefix() {
  if is_root; then
    printf '%s\n' "/opt/$TOOL_NAME"
  else
    printf '%s\n' "$HOME/.local/$TOOL_NAME"
  fi
}

# bash build if bash exists, POSIX sh build otherwise.
zn_variant() {
  if command -v bash >/dev/null 2>&1; then
    printf 'bash\n'
  else
    printf 'sh\n'
  fi
}

# zn_realdir DIR: physical path (symlinks and trailing slashes resolved),
# empty if DIR doesn't exist.
zn_realdir() {
  (cd "$1" 2>/dev/null && pwd -P)
}

# zn_path_hint BIN_DIR: warn only when typing the tool's name would NOT run
# the copy in BIN_DIR: either BIN_DIR isn't in PATH, or another copy of the
# tool comes earlier in PATH.
zn_path_hint() {
  _zn_bin=$1
  _zn_want=$(zn_realdir "$_zn_bin")
  _zn_first=
  _zn_first_dir=
  _zn_in_path=

  _zn_old_ifs=$IFS
  IFS=:
  set -f
  for _zn_d in $PATH; do
    [ -n "$_zn_d" ] || continue
    _zn_real=$(zn_realdir "$_zn_d")
    [ -n "$_zn_real" ] || continue
    if [ -z "$_zn_first" ] && [ -f "$_zn_d/$TOOL_NAME" ] && [ -x "$_zn_d/$TOOL_NAME" ]; then
      _zn_first=$_zn_d/$TOOL_NAME
      _zn_first_dir=$_zn_real
    fi
    [ "$_zn_real" = "$_zn_want" ] && _zn_in_path=1
  done
  set +f
  IFS=$_zn_old_ifs

  if [ -n "$_zn_in_path" ]; then
    [ "$_zn_first_dir" = "$_zn_want" ] && return 0
    log_warn "$_zn_first comes earlier in your PATH, so '$TOOL_NAME' runs that copy, not $_zn_bin/$TOOL_NAME"
    log_warn "Move $_zn_bin before $(dirname "$_zn_first") in PATH, or remove the other copy"
    return 0
  fi

  if [ -f "$HOME/.bashrc" ]; then
    # shellcheck disable=SC2088
    _zn_rc="~/.bashrc"
  else
    # shellcheck disable=SC2088
    _zn_rc="~/.profile"
  fi

  log_warn "$_zn_bin is not in your PATH. Add it with:"
  # shellcheck disable=SC2016
  printf '\n  echo '\''export PATH="%s:$PATH"'\'' >> %s\n\n' "$_zn_bin" "$_zn_rc" >&2
  log_warn "Then open a new shell. Install as root to get a /usr/local/bin/$TOOL_NAME link for all users instead."
  if [ -n "$_zn_first" ]; then
    log_warn "Until then, '$TOOL_NAME' runs $_zn_first"
  fi
}

# zn_install_files [PREFIX]: download, verify and swap in the latest release,
# and (as root) link it. The part of an install an old copy runs during -U,
# so keep it small and stable. Everything else belongs in zn_post_update.
zn_install_files() {
  _zn_prefix=${1:-$(zn_default_prefix)}
  _zn_variant=$(zn_variant)
  _zn_asset="$TOOL_NAME.$_zn_variant"
  _zn_bin_dir="$_zn_prefix/bin"
  _zn_target="$_zn_bin_dir/$TOOL_NAME"

  _zn_tmp=$(mktemp -d 2>/dev/null) || die "Could not create a temporary directory"
  # shellcheck disable=SC2064
  trap "rm -rf '$_zn_tmp'" EXIT INT TERM

  log "Downloading $_zn_asset from $(zn_asset_base)"
  fetch_asset "$_zn_asset" "$_zn_tmp/$_zn_asset" || die "Failed to download $_zn_asset"

  if fetch_asset "$_zn_asset.sha256" "$_zn_tmp/$_zn_asset.sha256"; then
    verify_sha256 "$_zn_tmp/$_zn_asset" "$_zn_tmp/$_zn_asset.sha256" || die "Aborting install, nothing was changed"
  else
    log_warn "Could not get $_zn_asset.sha256, checksum NOT verified"
  fi

  mkdir -p "$_zn_bin_dir" || die "Could not create $_zn_bin_dir"
  if is_root; then
    # Explicit modes: a hardened umask (e.g. 027) would otherwise leave
    # these 750 and block other users from running the tool.
    chmod 755 "$_zn_prefix" "$_zn_bin_dir" || die "Could not set permissions on $_zn_prefix"
  fi

  # Copy beside the target, then rename: replaces atomically, even while
  # the old copy is running (self-update).
  cp "$_zn_tmp/$_zn_asset" "$_zn_target.new" || die "Could not write to $_zn_bin_dir"
  chmod 755 "$_zn_target.new"
  mv -f "$_zn_target.new" "$_zn_target" || die "Could not install $_zn_target"
  log "Installed $_zn_target ($_zn_variant build)"

  if is_root; then
    ln -sf "$_zn_target" "/usr/local/bin/$TOOL_NAME" || die "Could not link /usr/local/bin/$TOOL_NAME"
    log "Linked /usr/local/bin/$TOOL_NAME"
  fi

  rm -rf "$_zn_tmp"
  trap - EXIT INT TERM
}

# zn_install: fresh install from install.sh (always the newest code). The
# installed copy then runs its own setup (tool_post_install), if it has any.
zn_install() {
  zn_install_files
  _zn_bin="$(zn_default_prefix)/bin/$TOOL_NAME"
  "$_zn_bin" --post-install || die "Setup failed, fix the problem and run: $_zn_bin --post-install"
  is_root || zn_path_hint "$(zn_default_prefix)/bin"
}

# Self-update (-U).

# zn_ver_gt A B: true if version A is newer than B (X.Y.Z, optional "v").
zn_ver_gt() {
  awk -v a="${1#v}" -v b="${2#v}" 'BEGIN {
    na = split(a, x, "."); nb = split(b, y, ".")
    n = na > nb ? na : nb
    for (i = 1; i <= n; i++) {
      if (x[i] + 0 > y[i] + 0) exit 0
      if (x[i] + 0 < y[i] + 0) exit 1
    }
    exit 1
  }'
}

zn_latest_version() {
  _zn_vf=$(mktemp 2>/dev/null) || return 1
  if fetch_asset VERSION "$_zn_vf"; then
    tr -d ' \r\n' <"$_zn_vf"
    rm -f "$_zn_vf"
  else
    rm -f "$_zn_vf"
    return 1
  fi
}

zn_self_update() {
  _zn_self=$(readlink -f "$0" 2>/dev/null) || _zn_self=$0
  _zn_prefix=${_zn_self%/bin/*}

  if [ "$_zn_self" != "$_zn_prefix/bin/$TOOL_NAME" ]; then
    die "$_zn_self is not an installed copy, use the install script instead"
  fi

  if [ ! -w "$_zn_prefix/bin" ]; then
    case $_zn_prefix in
      /opt/*) die "No write access to $_zn_prefix/bin, run as root: sudo $TOOL_NAME -U" ;;
      *) die "No write access to $_zn_prefix/bin, run -U as the user who installed it" ;;
    esac
  fi

  _zn_latest=$(zn_latest_version) || die "Could not get the latest version"
  case $_zn_latest in
    ''|*[!0-9.]*|.*|*.|*..*) die "Got an invalid latest version ('$(printf '%.40s' "$_zn_latest")'), check your network or proxy" ;;
  esac

  if ! zn_ver_gt "$_zn_latest" "$TOOL_VERSION"; then
    log "$TOOL_NAME v$TOOL_VERSION is up to date"
    return 0
  fi

  log "Updating $TOOL_NAME v$TOOL_VERSION -> v$_zn_latest"
  zn_install_files "$_zn_prefix"

  _zn_new="$_zn_prefix/bin/$TOOL_NAME"
  _zn_now=$("$_zn_new" -v 2>/dev/null)
  if [ "$_zn_now" != "$TOOL_NAME v$_zn_latest" ]; then
    die "Update finished but the installed copy reports '${_zn_now:-nothing}', expected v$_zn_latest"
  fi

  # Hand over: the rest of the update runs in the NEW version's code.
  exec "$_zn_new" --post-update "$TOOL_VERSION"
}

# zn_post_update OLD_VERSION: runs in the new copy right after -U swapped it
# in. Tools can define tool_post_update OLD_VERSION for config migrations,
# service restarts, cleanup.
zn_post_update() {
  _zn_old=$1
  [ -n "$_zn_old" ] || die "--post-update needs the previous version"

  _zn_self=$(readlink -f "$0" 2>/dev/null) || _zn_self=$0
  _zn_prefix=${_zn_self%/bin/*}

  if command -v tool_post_update >/dev/null 2>&1; then
    tool_post_update "$_zn_old" \
      || die "Post-update step failed, fix the problem and run: $TOOL_NAME --post-update $_zn_old"
  fi

  is_root || zn_path_hint "$_zn_prefix/bin"
  log "Updated to v$TOOL_VERSION"
}

# zn_post_install: runs in the installed copy right after install.sh put it
# in place. Tools can define tool_post_install for setup (settings files,
# hooks outside $PREFIX).
zn_post_install() {
  if command -v tool_post_install >/dev/null 2>&1; then
    tool_post_install
  fi
}

# Options every tool shares. Each tool defines show_help and calls
# zn_common_opt "$@" before parsing its own arguments.

zn_help_common() {
  cat <<EOF
  -U            Update to the latest release
  -v, --version Show version
  -h, --help    Show this help
EOF
}

zn_common_opt() {
  case $1 in
    -h|--help)
      show_help
      exit 0
      ;;
    -v|--version)
      printf '%s v%s\n' "$TOOL_NAME" "$TOOL_VERSION"
      exit 0
      ;;
    -U)
      zn_self_update
      exit $?
      ;;
    --post-install)
      # Internal, not in help: run by install.sh after installing.
      zn_post_install
      exit $?
      ;;
    --post-update)
      # Internal, not in help: run by the previous version after -U.
      zn_post_update "$2"
      exit $?
      ;;
  esac
}

# zn-motd: settings, output colors, per-user cache.

CONF_NAME=zn-motd.conf
PROFILE_SHIM=/etc/profile.d/zn-motd.sh
LABEL_WIDTH=12

# Defaults; $PREFIX/conf/zn-motd.conf overrides them (see write_default_conf).
sections="info resources services logins reboot"
exclude_services=
include_services=
warn_usage=50
max_usage=85
public_ip=yes
update_check=yes

# Output colors: only when stdout is a terminal.
if [ -t 1 ]; then
  c_r=$(printf '\033[1;31m')
  c_g=$(printf '\033[1;32m')
  c_y=$(printf '\033[1;33m')
  c_b=$(printf '\033[1;34m')
  c_0=$(printf '\033[0m')
else
  c_r='' c_g='' c_y='' c_b='' c_0=''
fi

self_path() {
  readlink -f "$0" 2>/dev/null || printf '%s\n' "$0"
}

# The settings next to the installed copy: $PREFIX/conf (a root install's
# settings apply to everyone's login).
conf_file() {
  _self=$(self_path)
  case $_self in
    */bin/"$TOOL_NAME") printf '%s/conf/%s\n' "${_self%/bin/*}" "$CONF_NAME" ;;
    *) printf '%s/conf/%s\n' "$(zn_default_prefix)" "$CONF_NAME" ;;
  esac
}

# Read key=value lines (never sourced: the file must not be able to run code).
load_conf() {
  _cf=$(conf_file)
  [ -r "$_cf" ] || return 0
  while IFS= read -r _line || [ -n "$_line" ]; do
    case $_line in ''|'#'*) continue ;; esac
    _key=${_line%%=*}
    _val=${_line#*=}
    [ "$_key" != "$_line" ] || continue
    case $_key in
      sections) sections=$_val ;;
      exclude_services) exclude_services=$_val ;;
      include_services) include_services=$_val ;;
      warn_usage) is_pct "$_val" && warn_usage=$_val ;;
      max_usage) is_pct "$_val" && max_usage=$_val ;;
      public_ip) public_ip=$_val ;;
      update_check) update_check=$_val ;;
    esac
  done <"$_cf"
}

is_pct() {
  case $1 in ''|*[!0-9]*) return 1 ;; esac
  [ "$1" -le 100 ]
}

write_default_conf() {
  cat <<'EOF'
# zn-motd settings. Kept when zn-motd is updated.

# Sections shown at login (and by zn-motd without options), in this order:
# info resources services logins reboot
sections=info resources services logins reboot

# Services to hide: a regular expression (grep -E) matched against the start
# of the service name, e.g. exclude_services=mysql|nginx
# Common system services (cron, dbus, getty, ...) are always hidden unless
# listed in include_services.
exclude_services=

# Services to show even if they are hidden (by default or above).
include_services=

# Usage percent at which CPU, memory and disks turn yellow, and red.
warn_usage=50
max_usage=85

# Show the public IP and its network (looked up at ifconfig.co once a day): yes or no
public_ip=yes

# Say when a newer zn-motd is out (checked once a day): yes or no
update_check=yes
EOF
}

# Per-user cache for the daily lookups. Empty if it can't be created:
# then the lookups are skipped, so a login never waits on the network
# more than once a day.
cache_dir() {
  [ -n "$HOME" ] || return 0
  _cd=${XDG_CACHE_HOME:-$HOME/.cache}/zn-motd
  if [ ! -d "$_cd" ]; then
    (umask 077 && mkdir -p "$_cd") 2>/dev/null || return 0
  fi
  [ -w "$_cd" ] && printf '%s\n' "$_cd"
}

# cache_get NAME: cached value, if still fresh. Successes are kept for the
# day, failures ("-") for the hour.
cache_get() {
  _cdir=$(cache_dir)
  [ -n "$_cdir" ] && [ -f "$_cdir/$1" ] || return 1
  IFS=' ' read -r _stamp _cval <"$_cdir/$1" || [ -n "$_stamp" ] || return 1
  if [ "$_cval" = - ]; then
    [ "$_stamp" = "$(date +%Y%m%d%H)" ] || return 1
  else
    [ "$_stamp" = "$(date +%Y%m%d)" ] || return 1
  fi
  printf '%s\n' "$_cval"
}

# cache_put NAME VALUE ("-" = lookup failed)
cache_put() {
  _cdir=$(cache_dir)
  [ -n "$_cdir" ] || return 0
  if [ "$2" = - ]; then _stamp=$(date +%Y%m%d%H); else _stamp=$(date +%Y%m%d); fi
  printf '%s %s\n' "$_stamp" "$2" >"$_cdir/$1.tmp" 2>/dev/null && mv -f "$_cdir/$1.tmp" "$_cdir/$1" 2>/dev/null
}

can_cache() {
  [ -n "$(cache_dir)" ]
}

# fetch_quick URL: body on stdout, 3 s at most (it may run at login).
fetch_quick() {
  if command -v curl >/dev/null 2>&1; then
    curl -fsS --connect-timeout 3 --max-time 3 "$1" 2>/dev/null
  elif command -v wget >/dev/null 2>&1; then
    wget -qO- -T 3 -t 1 "$1" 2>/dev/null
  else
    return 1
  fi
}

# label "Name" "value": one aligned "  Name        : value" line.
label() {
  printf '  %-*s: %s\n' "$LABEL_WIDTH" "$1" "$2"
}

# color_for PERCENT: green, yellow or red by the usage thresholds.
color_for() {
  _p=${1%%.*}
  case $_p in ''|*[!0-9]*) printf '%s' "$c_0"; return ;; esac
  if [ "$_p" -ge "$max_usage" ]; then printf '%s' "$c_r"
  elif [ "$_p" -ge "$warn_usage" ]; then printf '%s' "$c_y"
  else printf '%s' "$c_g"
  fi
}

# System Info: OS, kernel, uptime, local and public IPs.

# os_release_get KEY: value from /etc/os-release, quotes removed (read, not
# sourced).
os_release_get() {
  sed -n "s/^$1=//p" /etc/os-release 2>/dev/null | head -n 1 | sed 's/^"\(.*\)"$/\1/; s/^'"'"'\(.*\)'"'"'$/\1/'
}

get_osinfo() {
  OSNAME='' OSVER=''
  if [ -r /etc/os-release ]; then
    OSNAME=$(os_release_get PRETTY_NAME)
    [ -n "$OSNAME" ] || OSNAME=$(os_release_get NAME)
    OSVER=$(os_release_get VERSION_ID)
  fi
  if [ -z "$OSNAME" ] && [ -r /etc/lsb-release ]; then
    OSNAME=$(sed -n 's/^DISTRIB_DESCRIPTION=//p' /etc/lsb-release | tr -d '"')
    OSVER=${OSVER:-$(sed -n 's/^DISTRIB_RELEASE=//p' /etc/lsb-release | tr -d '"')}
  fi
  if [ -z "$OSVER" ] && [ -r /etc/debian_version ]; then
    OSNAME=${OSNAME:-Debian}
    OSVER=$(cat /etc/debian_version)
  fi
  if [ -z "$OSNAME" ] && [ -r /etc/redhat-release ]; then
    OSNAME=$(cat /etc/redhat-release)
  fi
  _core=/usr/local/opnsense/version/core
  if [ -z "$OSNAME" ] && [ -r "$_core" ]; then
    _j() { grep "\"$1\"" "$_core" | cut -d'"' -f4; }
    OSNAME="$(_j product_name) $(_j product_series) ($(_j product_nickname))"
    OSVER=$(_j product_version)
  fi
  OSNAME=${OSNAME:-$(uname -s 2>/dev/null)}
  OSVER=${OSVER:-$(uname -r 2>/dev/null)}
}

get_uptime() {
  UPTIME_STR=''
  # /proc/uptime: seconds, no locale, no parsing of `uptime` wording.
  if [ -r /proc/uptime ]; then
    UPTIME_STR=$(awk '{
      s = int($1); d = int(s / 86400); h = int(s % 86400 / 3600); m = int(s % 3600 / 60)
      out = ""
      if (d) out = d (d == 1 ? " day" : " days")
      if (h) out = out (out ? ", " : "") h (h == 1 ? " hour" : " hours")
      if (m || out == "") out = out (out ? ", " : "") m (m == 1 ? " minute" : " minutes")
      print out
    }' /proc/uptime 2>/dev/null)
    [ -n "$UPTIME_STR" ] && return 0
  fi
  command -v uptime >/dev/null 2>&1 || return 0
  # BSD: "up 3 days, 4:05," or "up 4:05,"
  UPTIME_STR=$(uptime 2>/dev/null | sed -n 's/.*up[[:space:]]*\([^,]*\(, *[0-9]*:[0-9]*\)\{0,1\}\),.*/\1/p')
}

get_ips() {
  IP_LIST=''
  if command -v ip >/dev/null 2>&1; then
    # "scope global" leaves out loopback and link-local.
    IP_LIST=$(ip -o -4 addr show scope global 2>/dev/null | awk '{ split($4, a, "/"); print a[1] " (" $2 ")" }')
  fi
  if [ -z "$IP_LIST" ] && command -v ifconfig >/dev/null 2>&1; then
    IP_LIST=$(ifconfig -a 2>/dev/null | awk '
      /^[^ \t]/ { iface = $1; sub(/:$/, "", iface) }
      /inet / {
        for (i = 1; i <= NF; i++) if ($i == "inet") { ip = $(i + 1); break }
        sub(/^addr:/, "", ip)
        if (ip != "127.0.0.1") print ip " (" iface ")"
      }')
  fi
  if [ -z "$IP_LIST" ] && command -v hostname >/dev/null 2>&1; then
    IP_LIST=$(hostname -I 2>/dev/null | tr -s ' \t' '\n' | sed '/^$/d')
  fi
}

# PUBLIC_IP: "1.2.3.4 (Org)", "Unavailable", or empty when switched off.
get_public_ip() {
  PUBLIC_IP=''
  [ "$public_ip" = yes ] || return 0
  if _c=$(cache_get public-ip); then
    [ "$_c" = - ] && _c=Unavailable
    PUBLIC_IP=$(printf '%s' "$_c" | tr '\037' ' ')
    return 0
  fi
  if ! can_cache; then
    PUBLIC_IP=Unavailable
    return 0
  fi
  _json=$(fetch_quick https://ifconfig.co/json)
  _ip=$(printf '%s' "$_json" | sed -n 's/.*"ip"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)
  _org=$(printf '%s' "$_json" | sed -n 's/.*"asn_org"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)
  # An error page or captive portal must not end up cached as an "IP".
  case $_ip in
    ''|*[!0-9A-Fa-f:.]*) cache_put public-ip -; PUBLIC_IP=Unavailable; return 0 ;;
  esac
  PUBLIC_IP=$_ip
  [ -n "$_org" ] && PUBLIC_IP="$_ip ($_org)"
  # The cache line is "STAMP VALUE": keep the value one word.
  cache_put public-ip "$(printf '%s' "$PUBLIC_IP" | tr ' ' '\037')"
}

print_sysinfo() {
  get_osinfo
  get_uptime
  get_ips
  get_public_ip

  printf '%sSystem Info:%s\n' "$c_b" "$c_0"
  label "OS Name" "$OSNAME"
  label "OS Version" "$OSVER"
  label "Kernel" "$(uname -sr 2>/dev/null)"
  [ -n "$UPTIME_STR" ] && label "Uptime" "$UPTIME_STR"
  _first=1
  printf '%s\n' "$IP_LIST" | while IFS= read -r _l; do
    [ -n "$_l" ] || continue
    if [ "$_first" = 1 ]; then
      label "IP" "$_l"
      _first=0
    else
      printf '  %-*s  %s\n' "$LABEL_WIDTH" "" "$_l"
    fi
  done
  [ -n "$PUBLIC_IP" ] && label "Public IP" "$PUBLIC_IP"
  return 0
}

# Resources Usage: CPU, memory, disks.

# bytes_h BYTES: IEC units, "15Gi" or "15.3Gi".
bytes_h() {
  awk -v b="$1" 'BEGIN {
    split("B Ki Mi Gi Ti Pi", u, " "); v = b; i = 1
    while (v >= 1024 && i < 6) { v /= 1024; i++ }
    if (v == int(v)) printf "%d%s", v, u[i]; else printf "%.1f%s", v, u[i]
  }'
}

is_num() {
  printf '%s' "$1" | grep -qE '^[0-9]+([.][0-9]+)?$'
}

get_cpu() {
  CPU_PCT=''
  # sysstat's collected samples: instant, no waiting for a live sample.
  if command -v sar >/dev/null 2>&1; then
    _idle=$(LC_ALL=C sar -u 2>/dev/null | awk '
      $1 == "Average:" { next }
      { for (i = 1; i <= NF; i++) if ($i == "all") idle = $NF }
      END { print idle }')
    is_num "$_idle" && CPU_PCT=$(awk -v i="$_idle" 'BEGIN { printf "%.0f", 100 - i }') && return 0
  fi
  if command -v mpstat >/dev/null 2>&1; then
    _idle=$(LC_ALL=C mpstat 1 1 2>/dev/null | awk '/^Average:/ { print $NF }')
    is_num "$_idle" && CPU_PCT=$(awk -v i="$_idle" 'BEGIN { printf "%.0f", 100 - i }') && return 0
  fi
  if [ -r /proc/stat ]; then
    _s1=$(awk '/^cpu / { t = 0; for (i = 2; i <= NF; i++) t += $i; print t, $5 + $6 }' /proc/stat)
    sleep 1
    _s2=$(awk '/^cpu / { t = 0; for (i = 2; i <= NF; i++) t += $i; print t, $5 + $6 }' /proc/stat)
    CPU_PCT=$(awk -v a="$_s1" -v b="$_s2" 'BEGIN {
      split(a, x, " "); split(b, y, " "); dt = y[1] - x[1]; di = y[2] - x[2]
      if (dt > 0) printf "%.0f", (dt - di) * 100 / dt }')
    [ -n "$CPU_PCT" ] && return 0
  fi
  if command -v top >/dev/null 2>&1; then
    # procps "79.5 id", busybox "79% idle", BSD "100% idle"
    _idle=$(LC_ALL=C top -bn1 2>/dev/null | grep -iE '^%?Cpu|^CPU:' | head -n 1 | tr -d '%' | tr ',' ' ' \
      | awk '{ for (i = 2; i <= NF; i++) if ($i == "id" || $i == "idle") { print $(i - 1); exit } }')
    is_num "$_idle" && CPU_PCT=$(awk -v i="$_idle" 'BEGIN { printf "%.0f", 100 - i }')
  fi
  return 0
}

get_ncpu() {
  NCPU=$(nproc 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null)
  case $NCPU in ''|*[!0-9]*) NCPU='' ;; esac
}

get_mem() {
  MEM_PCT='' MEM_USED='' MEM_TOTAL=''
  _tb='' _ub=''
  if [ -r /proc/meminfo ]; then
    # MemAvailable counts reclaimable cache as free, like `free`.
    # shellcheck disable=SC2046  # two numbers, split on purpose
    set -- $(awk '
      /^MemTotal:/ { t = $2 } /^MemAvailable:/ { a = $2; ha = 1 }
      /^MemFree:/ { f = $2 } /^Buffers:/ { b = $2 } /^Cached:/ { c = $2 }
      END { if (!ha) a = f + b + c; if (t > 0) print t * 1024, (t - a) * 1024 }' /proc/meminfo)
    _tb=${1:-} _ub=${2:-}
  fi
  if [ -z "$_tb" ] && command -v sysctl >/dev/null 2>&1; then
    _ps=$(sysctl -n hw.pagesize 2>/dev/null)
    _fp=$(sysctl -n vm.stats.vm.v_free_count 2>/dev/null)
    _pm=$(sysctl -n hw.physmem 2>/dev/null)
    if is_num "$_ps" && is_num "$_fp" && is_num "$_pm"; then
      _tb=$_pm _ub=$((_pm - _fp * _ps))
    fi
  fi
  is_num "$_tb" && [ "${_tb%%.*}" -gt 0 ] || return 0
  MEM_PCT=$(awk -v u="$_ub" -v t="$_tb" 'BEGIN { printf "%.2f", u * 100 / t }')
  MEM_USED=$(bytes_h "$_ub")
  MEM_TOTAL=$(bytes_h "$_tb")
}

# DISK_LIST: "PCT|USED|TOTAL|MOUNT" per real filesystem.
get_disks() {
  DISK_LIST=''
  command -v df >/dev/null 2>&1 || return 0
  if _raw=$(LC_ALL=C df -kPT 2>/dev/null) && [ -n "$_raw" ]; then
    _rows=$(printf '%s\n' "$_raw" | awk '
      NR == 1 { next }
      $2 ~ /^(tmpfs|devtmpfs|efivarfs|proc|sysfs|cgroup2?|devpts|securityfs|debugfs|tracefs|pstore|bpf|mqueue|hugetlbfs|fusectl|configfs|autofs|rpc_pipefs|overlay|squashfs|binfmt_misc|nsfs|ramfs|none)$/ { next }
      $3 !~ /^[0-9]+$/ || $3 == 0 { next }
      {
        mnt = $7; for (i = 8; i <= NF; i++) mnt = mnt " " $i
        if (mnt ~ /^\/boot($|\/)/) next
        # bind mounts and btrfs subvolumes: same source, same numbers
        if (seen[$1]++) next
        print $3 "|" $4 "|" mnt
      }')
  elif _raw=$(LC_ALL=C df -kP 2>/dev/null) && [ -n "$_raw" ]; then
    _rows=$(printf '%s\n' "$_raw" | awk '
      NR == 1 { next }
      $2 !~ /^[0-9]+$/ || $2 == 0 { next }
      {
        mnt = $6; for (i = 7; i <= NF; i++) mnt = mnt " " $i
        if (mnt ~ /^\/(proc|sys|dev|boot)($|\/)/) next
        if (seen[$1]++) next
        print $2 "|" $3 "|" mnt
      }')
  else
    return 0
  fi
  DISK_LIST=$(printf '%s\n' "$_rows" | while IFS='|' read -r _t _u _m; do
    [ -n "$_t" ] || continue
    printf '%s|%s|%s|%s\n' "$(awk -v u="$_u" -v t="$_t" 'BEGIN { printf "%.2f", u * 100 / t }')" \
      "$(bytes_h "$((_u * 1024))")" "$(bytes_h "$((_t * 1024))")" "$_m"
  done)
}

print_resources() {
  get_cpu
  get_ncpu
  get_mem
  get_disks

  printf '%sResources Usage:%s\n' "$c_b" "$c_0"
  if [ -n "$CPU_PCT" ]; then
    printf '  %-*s: %s%s%%%s%s\n' "$LABEL_WIDTH" "CPU" "$(color_for "$CPU_PCT")" "$CPU_PCT" "$c_0" "${NCPU:+ ($NCPU CPU)}"
  fi
  if [ -n "$MEM_PCT" ]; then
    _c=$(color_for "$MEM_PCT")
    printf '  %-*s: %s%s%%%s (%s%s%s / %s)\n' "$LABEL_WIDTH" "Memory" "$_c" "$MEM_PCT" "$c_0" "$_c" "$MEM_USED" "$c_0" "$MEM_TOTAL"
  fi
  _lbl=Disk _sep=:
  printf '%s\n' "$DISK_LIST" | while IFS='|' read -r _p _u _t _m; do
    [ -n "$_p" ] || continue
    _c=$(color_for "$_p")
    printf '  %-*s%s %s%s%%%s (%s%s%s / %s) (%s)\n' "$LABEL_WIDTH" "$_lbl" "$_sep" \
      "$_c" "$_p" "$c_0" "$_c" "$_u" "$c_0" "$_t" "$_m"
    _lbl='' _sep=' '
  done
  return 0
}

# Services: state of installed services (systemd, OpenRC, SysV, BSD rc.d).

# Hidden unless listed in include_services: system plumbing that is
# always there and rarely interesting at login.
BUILTIN_EXCLUDES='abrt|accounts-daemon|aide-|akmods|alsa-|anacron|apport|apt-|arp-|atd|audit-|auth-rpcgss-|authselect|auto-cpu|avahi-daemon|blk-availability|blueman-|bluetooth|bolt|cgroupfs-mount|chrony|cloud-|connman|console-|containerd|cpupower|cron|cryptdisks|cups|dailyaidecheck|dbus|debug-shell|dkms|dm-event|dmesg|dnf-|dpkg|dracut-|e2scrub|emergency|esm-cache|finalrd|fips|flatpak|foomaticrip|fprintd|friendly-recovery|fstrim|fwupd|getty|getty-|gpu-manager|grub-|grub2-|gssproxy|haveged|hwclock|ifup|initrd-|intel_lpmd|ipset|irqbalance|iscsi|kbd|kdump|keyboard-setup|kmod|kmsconvt|kvm_|landscape-|ldconfig|livesys|lm_sensors|logrotate|lvm-devices|lvm2|lxd-agent|man-db|mcelog|mdcheck|mdmonitor|microcode|mkinitcpio-|ModemManager|modprobe|motd-news|multipath-|multipathd|netplan-ovs-cleanup|networkd-dispatcher|networking|NetworkManager|nfs-common|nfs-idmapd|nfs-utils|nfsdcld|nis-|nm-|nslcd|nvidia-|open-iscsi|packagekit|pam_namespace|pcscd|phpsessionclean|plasma-setup|plasmalogin|plocate|plymouth|polkit|pollinate|power-profiles-|procps|quotaon|raid-|rc-local|rc.service|rcS.service|rdisc|rescue|rescue.service|rpc-gssd|rpc-statd|rpc-svcgssd|rpcbind|rpmdb-|rsync|rtkit-|screen-cleanup|sddm|secureboot-db|selinux-|serial-getty|setvtrgb|smartd|smartmontools|snap|snmpd|ssh|sssd|stratisd|sudo|swap-grow|switcheroo-control|sysstat-|system-update-cleanup|system76-|systemd-|thermald|tlp|tuned|ua-reboot-cmds|ua-timer|ubuntu-advantage|udev|udisks2|unattended-upgrades|unbound-anchor|update-hosts|update-notifier-download|update-notifier-motd|upower|uresourced|usbmuxd|user-|user@|uuidd|vapp-seed|vboxservice|vgauth|wazuh-indexer-|wpa_supplicant|wsl-|wtmpdb-|x11-common|xfs_scrub_all'

# trigger|remove: when a service matching "trigger" exists, hide services
# matching "remove" (aliases or alternatives of the same thing).
SVC_OMIT_RULES='
xrdp|xrdp-
iptables|ip6tables|firewalld
nftables|iptables|firewalld
qemu-guest-agent|open-vm-tools|vmtoolsd
open-vm-tools|vmtoolsd
keepalived|ipvsadm
mariadb|mysql
mysql|mysqld
glusterd|glustereventsd|glusterfs|gluster-|nfs-blkmap|portmap|rpcbind
'

# trigger|promote: when "trigger" exists, list "promote" services first.
SVC_PROMOTE_RULES='
arkime|arkimeviewer|arkimecapture
'

# svc_filter: "name state" lines on stdin, minus hidden ones, plus forced
# ones from include_services.
svc_filter() {
  _in=$(cat)
  _ex=$BUILTIN_EXCLUDES
  [ -n "$exclude_services" ] && _ex="$exclude_services|$_ex"
  _kept=$(printf '%s\n' "$_in" | grep -viE "^($_ex)")
  if [ -n "$include_services" ]; then
    _forced=$(printf '%s\n' "$_in" | grep -iE "^($include_services)")
    printf '%s\n%s\n' "$_kept" "$_forced" | grep -v '^$' | sort -u
  else
    printf '%s\n' "$_kept" | grep -v '^$'
  fi
}

# In order: a rule only fires if its trigger survived the earlier rules
# (mariadb hides mysql, so the mysql rule then doesn't fire).
svc_omit() {
  _list=$(cat)
  while IFS='|' read -r _trigger _remove; do
    [ -n "$_trigger" ] || continue
    if printf '%s\n' "$_list" | grep -qiE "^($_trigger)"; then
      _list=$(printf '%s\n' "$_list" | grep -viE "^($_remove)")
    fi
  done <<RULES
$SVC_OMIT_RULES
RULES
  printf '%s\n' "$_list"
}

svc_order() {
  _list=$(cat)
  _pat=''
  while IFS='|' read -r _trigger _promote; do
    [ -n "$_trigger" ] || continue
    printf '%s\n' "$_list" | grep -qiE "^($_trigger)" && _pat=${_pat:+$_pat|}$_promote
  done <<RULES
$SVC_PROMOTE_RULES
RULES
  if [ -z "$_pat" ]; then
    printf '%s\n' "$_list" | sort
  else
    printf '%s\n' "$_list" | grep -iE "^($_pat)" | sort
    printf '%s\n' "$_list" | grep -viE "^($_pat)" | sort
  fi
}

svc_systemd() {
  # One call for every loaded service and its state. "not-found" units
  # are only references from other units, not installed services.
  LC_ALL=C systemctl list-units --type=service --all --no-legend --no-pager --plain 2>/dev/null | awk '
    $1 ~ /\.service$/ && $2 == "loaded" { u = $1; sub(/\.service$/, "", u); print u, $3 }'
}

svc_openrc() {
  LC_ALL=C rc-status --all --nocolor 2>/dev/null | awk '
    /^Runlevel:/ || /^Dynamic Runlevel:/ { next }
    /\[/ {
      l = $0; sub(/\[/, "", l); sub(/\]/, "", l)
      n = split(l, a, " "); if (n < 2) next
      print a[1], (a[n] == "started" ? "active" : "inactive")
    }'
}

svc_sysv() {
  LC_ALL=C service --status-all 2>&1 | awk '
    match($0, /\[[[:space:]]*[+?-][[:space:]]*\]/) {
      sym = substr($0, RSTART + 1, RLENGTH - 2); gsub(/[[:space:]]/, "", sym)
      name = substr($0, RSTART + RLENGTH); gsub(/^[[:space:]]+|[[:space:]]+$/, "", name)
      if (name != "") print name, (sym == "+" ? "active" : "inactive")
    }'
}

# FreeBSD/OPNsense: one "service NAME status" call per service, so filter
# the names first.
svc_bsd() {
  service -e 2>/dev/null | sed 's#.*/##' | grep -v '^$' | svc_filter | svc_omit | while IFS= read -r _n; do
    [ -n "$_n" ] || continue
    if service "$_n" status 2>/dev/null | grep -qiE 'is running|^running'; then
      printf '%s active\n' "$_n"
    else
      printf '%s inactive\n' "$_n"
    fi
  done
}

get_services() {
  if command -v systemctl >/dev/null 2>&1 && [ -d /run/systemd/system ]; then
    SERVICE_LIST=$(svc_systemd | svc_filter | svc_omit | svc_order)
  elif command -v rc-status >/dev/null 2>&1; then
    SERVICE_LIST=$(svc_openrc | svc_filter | svc_omit | svc_order)
  elif command -v service >/dev/null 2>&1 && [ -d /etc/init.d ]; then
    SERVICE_LIST=$(svc_sysv | svc_filter | svc_omit | svc_order)
  elif command -v service >/dev/null 2>&1; then
    SERVICE_LIST=$(svc_bsd | svc_order)
  else
    SERVICE_LIST=''
  fi
  SERVICE_LIST=$(printf '%s\n' "$SERVICE_LIST" | grep -v '^$')
}

print_services() {
  get_services
  [ -n "$SERVICE_LIST" ] || return 0
  printf '%sServices:%s\n' "$c_b" "$c_0"
  # Three columns, each as wide as its longest entry.
  printf '%s\n' "$SERVICE_LIST" | awk -v g="$c_g" -v r="$c_r" -v z="$c_0" '
    { n++; name[n] = $1; st[n] = $2; c = (n - 1) % 3
      if (length($1) + 1 > wn[c]) wn[c] = length($1) + 1
      if (length($2) > ws[c]) ws[c] = length($2) }
    END {
      for (i = 1; i <= n; i++) {
        c = (i - 1) % 3
        if (c == 0) line = "  "
        line = line sprintf("%-" (wn[c] + 2) "s", name[i] ":") \
          (st[i] == "active" ? g : r) sprintf("%-" (ws[c] + 2) "s", st[i]) z
        if (c == 2 || i == n) { sub(/[ ]+$/, "", line); print line }
      }
    }'
}

# Active Logins: parsed from `who`.
#
# `who` has no fixed columns. Seen in the wild (fixtures in the dev repo):
#   GNU, non-C locale   alice  pts/0        2026-11-04 10:41 (10.0.0.5)
#   GNU, C locale       alice  pts/0        Nov  4 10:41 (10.0.0.5)
#   systemd sessions    admin  sshd pts/0   2026-11-04 17:51 (100.100.31.46)
#                       rnd    sshd         2026-11-04 23:14 (...)
#                       sddm   seat0        2026-10-26 17:13 (:0)
#   who -H              NAME LINE TIME COMMENT header
#   busybox             USER TTY IDLE TIME HOST header (-H), then
#                       root  pts/0  00:05  Nov  4 10:41 10.0.0.5
# So: anchor on the time (HH:MM), take the date just before it (one token
# like 2026-11-04, or two like "Nov 4"), the terminal is everything
# between the user and the date (any number of tokens), and the host is
# "(...)" or, for busybox, whatever follows the time.

# parse_who: `who` output on stdin -> "user|terminal|start|from" lines.
parse_who() {
  awk '
    function isdate(s) { return s ~ /^[0-9]+[-\/.][0-9]+[-\/.][0-9]+$/ }
    function istime(s) { return s ~ /^[0-9][0-9]?:[0-9][0-9](:[0-9][0-9])?$/ }
    function isidle(s) { return s ~ /^([0-9][0-9]?:[0-9][0-9]|\.|old|\?)$/ }
    {
      line = $0
      sub(/[ \t\r]+$/, "", line)
      if (line == "") next
      n = split(line, t, /[ \t]+/)
      if (t[1] == "") { for (i = 1; i < n; i++) t[i] = t[i + 1]; n-- }
      # headers: GNU who -H, busybox who -H
      if ((t[1] == "NAME" && t[2] == "LINE") || (t[1] == "USER" && t[2] == "TTY")) next

      from = ""; paren = 0
      if (t[n] ~ /^\(.*\)$/) {
        paren = 1
        from = substr(t[n], 2, length(t[n]) - 2); n--
      } else if (match(line, /\([^()]*\)$/)) {   # a host with spaces
        paren = 1
        from = substr(line, RSTART + 1, RLENGTH - 2)
        n = split(substr(line, 1, RSTART - 1), t, /[ \t]+/)
        if (t[n] == "") n--
      }

      # the session time: the last HH:MM token
      ti = 0
      for (i = n; i >= 3; i--) if (istime(t[i])) { ti = i; break }
      if (!ti) { print t[1] "|" (n >= 2 ? t[2] : "-") "|-|" (from == "" ? "-" : from); next }
      ds = isdate(t[ti - 1]) ? ti - 1 : ti - 2
      if (ds < 3) ds = 3

      # busybox: host after the time, not in parentheses
      if (from == "" && ti < n) {
        for (i = ti + 1; i <= n; i++) from = from (from == "" ? "" : " ") t[i]
      }
      te = ds - 1
      # busybox IDLE column (00:05 . old ?) between terminal and date
      if (!paren && te >= 3 && isidle(t[te])) te--

      term = t[2]; for (i = 3; i <= te; i++) term = term " " t[i]
      start = t[ds]; for (i = ds + 1; i <= ti; i++) start = start " " t[i]
      print t[1] "|" term "|" start "|" (from == "" ? "-" : from)
    }'
}

print_logins() {
  command -v who >/dev/null 2>&1 || return 0
  _rows=$(who 2>/dev/null | parse_who)
  [ -n "$_rows" ] || return 0
  printf '%sActive Logins:%s\n' "$c_b" "$c_0"
  printf '%s\n' "$_rows" | awk -F'|' '
    { n++; for (i = 1; i <= 4; i++) { c[n, i] = $i; if (length($i) > w[i]) w[i] = length($i) } }
    END {
      split("User|Terminal|Session Start|From", h, "|")
      for (i = 1; i <= 4; i++) if (length(h[i]) > w[i]) w[i] = length(h[i])
      fmt = "  %-" w[1] "s | %-" w[2] "s | %-" w[3] "s | %s\n"
      printf fmt, h[1], h[2], h[3], h[4]
      for (r = 1; r <= n; r++) printf fmt, c[r, 1], c[r, 2], c[r, 3], c[r, 4]
    }'
}

# Reboot Required: shown only when one is pending.

get_reboot() {
  REBOOT_REASON=''
  # Debian/Ubuntu: apt writes this flag (kernel, libc6, ... upgraded).
  if [ -s /var/run/reboot-required ]; then
    REBOOT_REASON=$(head -n 1 /var/run/reboot-required 2>/dev/null)
    if [ -s /var/run/reboot-required.pkgs ]; then
      _pkgs=$(sort -u /var/run/reboot-required.pkgs | tr '\n' ',' | sed 's/,$//; s/,/, /g')
      REBOOT_REASON="${REBOOT_REASON:-System restart required} ($_pkgs)"
    fi
    REBOOT_REASON=${REBOOT_REASON:-System restart required}
    return 0
  fi
  # RHEL/Fedora: needs-restarting -r exits 1 when a reboot is needed.
  if command -v needs-restarting >/dev/null 2>&1; then
    needs-restarting -r >/dev/null 2>&1
    [ $? -eq 1 ] && REBOOT_REASON="Updated core packages (needs-restarting)" && return 0
  fi
  # FreeBSD/OPNsense: newer kernel installed than running.
  if command -v freebsd-version >/dev/null 2>&1; then
    _k=$(freebsd-version -k 2>/dev/null) _u=$(freebsd-version -u 2>/dev/null)
    if [ -n "$_k" ] && [ -n "$_u" ] && [ "$_k" != "$_u" ]; then
      REBOOT_REASON="Running kernel $_k, installed $_u"
      return 0
    fi
  fi
  # Other Linux (Arch, Alpine, openSUSE): the running kernel's modules are
  # removed when a new kernel is installed in its place. Not in a
  # container: its kernel is the host's, never the one in /lib/modules.
  in_container && return 0
  _r=$(uname -r 2>/dev/null)
  if [ -n "$_r" ] && { [ -d /lib/modules ] || [ -d /usr/lib/modules ]; } \
    && [ -n "$(ls -A /lib/modules /usr/lib/modules 2>/dev/null)" ] \
    && [ ! -d "/lib/modules/$_r" ] && [ ! -d "/usr/lib/modules/$_r" ]; then
    REBOOT_REASON="A newer kernel is installed (running $_r)"
  fi
  return 0
}

print_reboot() {
  get_reboot
  [ -n "$REBOOT_REASON" ] || return 0
  printf '%sReboot Required:%s %s%s%s\n' "$c_b" "$c_0" "$c_r" "$REBOOT_REASON" "$c_0"
}

in_container() {
  if command -v systemd-detect-virt >/dev/null 2>&1; then
    systemd-detect-virt -cq 2>/dev/null && return 0
  fi
  if [ -f /.dockerenv ] || [ -f /run/.containerenv ]; then return 0; fi
  grep -qaE '^container=|[[:cntrl:]]container=' /proc/1/environ 2>/dev/null && return 0
  grep -qE '/(docker|lxc|kubepods|libpod)' /proc/1/cgroup 2>/dev/null
}

# Once a day: say when a newer release is out.

print_update_notice() {
  [ "$update_check" = yes ] || return 0
  if ! _latest=$(cache_get latest-version); then
    can_cache || return 0
    _base=$(zn_asset_base)
    if [ -d "$_base" ]; then
      _latest=$(cat "$_base/VERSION" 2>/dev/null)
    else
      _latest=$(fetch_quick "$_base/VERSION")
    fi
    _latest=$(printf '%s' "$_latest" | tr -d ' \r\n')
    case $_latest in
      ''|*[!0-9.]*|.*|*.|*..*) _latest=- ;;
    esac
    cache_put latest-version "$_latest"
  fi
  [ "$_latest" != - ] || return 0
  zn_ver_gt "$_latest" "$TOOL_VERSION" || return 0
  _self=$(self_path)
  if [ -w "${_self%/*}" ]; then _cmd="$TOOL_NAME -U"; else _cmd="sudo $TOOL_NAME -U"; fi
  printf '%s%s v%s is available (this is v%s), update with: %s%s\n' "$c_y" "$TOOL_NAME" "$_latest" "$TOOL_VERSION" "$_cmd" "$c_0"
}

# Install and update steps: settings file, the login hook, cleanup of the
# previous zn-motd's files.

setup() {
  _self=$(self_path)
  _prefix=${_self%/bin/*}
  _cf=$_prefix/conf/$CONF_NAME

  if [ ! -f "$_cf" ]; then
    mkdir -p "$_prefix/conf" || die "Could not create $_prefix/conf"
    { write_default_conf >"$_cf.new" && mv -f "$_cf.new" "$_cf"; } || die "Could not write $_cf"
    log "Settings: $_cf"
  fi
  if is_root; then
    # Read by every user's login.
    { chmod 755 "$_prefix/conf" && chmod 644 "$_cf"; } || die "Could not set permissions on $_cf"
  fi

  # `motd` runs zn-motd too: for everyone, or in the user's own bin folder.
  if is_root; then
    link_motd /usr/local/bin/motd
  else
    link_motd "$_prefix/bin/motd"
  fi

  if ! is_root; then
    log_warn "Not installed as root, so zn-motd won't show at login. To show it at your own logins, run:"
    # shellcheck disable=SC2016
    printf '\n  echo '\''[ -x "%s" ] && "%s"'\'' >> ~/.profile\n\n' "$_self" "$_self" >&2
    return 0
  fi

  # Login hook. /etc/profile.d files are sourced into the login shell, so
  # this only starts zn-motd as a separate process (an error in it can't
  # end the login), and only for interactive logins on a terminal (not
  # scp, rsync, ssh host command, or a display manager's session script).
  if [ -d "${PROFILE_SHIM%/*}" ]; then
    cat >"$PROFILE_SHIM.new" <<SHIM || die "Could not write $PROFILE_SHIM"
# Managed by $TOOL_NAME: shows the message of the day at interactive logins.
# To stop it, delete this file.
case \$- in
  *i*) [ -t 1 ] && [ -x $_self ] && $_self ;;
esac
:
SHIM
    { chmod 644 "$PROFILE_SHIM.new" && mv -f "$PROFILE_SHIM.new" "$PROFILE_SHIM"; } || die "Could not write $PROFILE_SHIM"
    log "Shows at login: $PROFILE_SHIM"
  else
    log_warn "${PROFILE_SHIM%/*} not found, so zn-motd won't show at login"
  fi

  # The previous zn-motd (v3 and older) installed itself as
  # /etc/profile.d/.zn-motd.sh, with a `motd` link to it (now replaced by
  # link_motd above).
  if [ -e /etc/profile.d/.zn-motd.sh ]; then
    rm -f /etc/profile.d/.zn-motd.sh && log "Removed the previous version: /etc/profile.d/.zn-motd.sh"
  fi
  if [ -L /usr/bin/motd ] && [ "$(readlink /usr/bin/motd)" = /etc/profile.d/.zn-motd.sh ]; then
    rm -f /usr/bin/motd && log "Removed the previous version's command /usr/bin/motd"
  fi
}

# link_motd PATH: make PATH a `motd` command for zn-motd. Whatever is at
# PATH is replaced (user's choice: `motd` always means zn-motd).
link_motd() {
  if [ -L "$1" ] && [ "$(readlink "$1")" = "$_self" ]; then
    return 0
  fi
  if [ -d "$1" ] && [ ! -L "$1" ]; then
    log_warn "$1 is a directory, so the motd command was not added"
    return 0
  fi
  _had=
  { [ -e "$1" ] || [ -L "$1" ]; } && _had=1
  { rm -f "$1" && ln -s "$_self" "$1"; } || die "Could not link $1"
  if [ -n "$_had" ]; then
    log "Replaced $1 with a link to $_self"
  else
    log "Linked $1"
  fi
}

tool_post_install() {
  setup
}

tool_post_update() {
  setup
}

# The previous zn-motd cached lookups in ~/.zn-motd; now ~/.cache/zn-motd.
cleanup_old_cache() {
  _old=${HOME:-/nonexistent}/.zn-motd
  [ -d "$_old" ] || return 0
  for _f in "$_old"/* "$_old"/.[!.]*; do
    [ -e "$_f" ] || continue
    case ${_f##*/} in
      remote-ver_*|pub-ip_*|asn-org_*|install.sh|zn-motd.sh|zn-motd.sh.sha256) rm -f "$_f" ;;
      *) return 0 ;;   # something else in there: leave the folder alone
    esac
  done
  rmdir "$_old" 2>/dev/null
  return 0
}


show_help() {
  cat <<EOF2
Usage: $TOOL_NAME [-i] [-r] [-s] [-l] [-b]

Message of the day: system info, resource usage, services, logins and
pending reboots. Without options it shows the sections set in
$(conf_file).
Installed as root it also shows at every interactive login.

Sections:
  -i            System info: OS, kernel, uptime, IPs
  -r            Resource usage: CPU, memory, disks
  -s            Services and their state
  -l            Active logins
  -b            Pending reboot (shows nothing if none)

Options:
$(zn_help_common)
EOF2
}

show_section() {
  case $1 in
    info) print_sysinfo ;;
    resources) print_resources ;;
    services) print_services ;;
    logins) print_logins ;;
    reboot) print_reboot ;;
    *) return 1 ;;
  esac
}

# show SECTION...: each non-empty section, separated by a blank line.
show() {
  _sep=''
  for _s do
    _out=$(show_section "$_s") || continue
    [ -n "$_out" ] || continue
    printf '%s%s\n' "$_sep" "$_out"
    _sep='
'
  done
}

main() {
  zn_common_opt "$@"
  require_cmd_list awk sed grep
  load_conf
  cleanup_old_cache

  if [ $# -eq 0 ]; then
    # shellcheck disable=SC2086  # space-separated list
    show $sections
    _n=$(print_update_notice)
    [ -z "$_n" ] || printf '\n%s\n' "$_n"
    exit 0
  fi

  _want=''
  for _a do
    case $_a in
      -i) _want="$_want info" ;;
      -r) _want="$_want resources" ;;
      -s) _want="$_want services" ;;
      -l) _want="$_want logins" ;;
      -b) _want="$_want reboot" ;;
      *) die "Unknown option: $_a (see $TOOL_NAME -h)" ;;
    esac
  done
  # shellcheck disable=SC2086
  show $_want
}

main "$@"
