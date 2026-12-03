#!/bin/bash
# Keeps /var/lib/omarchy/login/colors inside the initramfs in sync with theme
# changes on Plymouth hosts (where systemd-stub credentials are not used).
set -euo pipefail

sysroot=
rebuild_cmd=
if (( EUID == 0 )); then
  for override in OMARCHY_TTFX_COLORS_ROOT OMARCHY_TTFX_COLORS_REBUILD_CMD; do
    if [[ -v $override ]]; then
      printf 'omarchy-ttfx-bootloader: refusing privileged override: %s\n' "$override" >&2
      exit 1
    fi
  done
  export PATH=/usr/bin:/usr/sbin
else
  sysroot=${OMARCHY_TTFX_COLORS_ROOT:-}
  [[ -n $sysroot ]] || { echo "omarchy-ttfx-bootloader: root is required" >&2; exit 1; }
  sysroot=${sysroot%/}
  rebuild_cmd=${OMARCHY_TTFX_COLORS_REBUILD_CMD:-}
fi

state_dir="$sysroot/var/lib/omarchy-ttfx-bootloader"
colors_file="$sysroot/var/lib/omarchy/login/colors"
hash_file="$state_dir/bundled-colors.sha256"
live_descriptor="$sysroot/usr/share/plymouth/themes/omarchy/omarchy.plymouth"

[[ -f $state_dir/.installed && -f $colors_file ]] || exit 0
if [[ -f $state_dir/install-mode ]] && [[ $(<"$state_dir/install-mode") == omarchy-splash ]]; then
  exit 0
fi
[[ -f $live_descriptor && ! -L $live_descriptor ]] &&
  grep -Fxq '[ttfx]' "$live_descriptor" &&
  grep -Fxq 'ModuleName=ttfx-plymouth' "$live_descriptor" || exit 0

current_hash=$(sha256sum -- "$colors_file" | cut -d' ' -f1)
if [[ -f $hash_file && $(tr -d '[:space:]' <"$hash_file") == "$current_hash" ]]; then
  exit 0
fi

if [[ -n $rebuild_cmd ]]; then
  "$rebuild_cmd"
else
  exec 9>/run/lock/omarchy-plymouth.lock
  flock -x 9
  # Re-check under the lock in case install/uninstall or another sync ran first.
  [[ -f $state_dir/.installed && -f $colors_file ]] || exit 0
  current_hash=$(sha256sum -- "$colors_file" | cut -d' ' -f1)
  if [[ -f $hash_file && $(tr -d '[:space:]' <"$hash_file") == "$current_hash" ]]; then
    exit 0
  fi
  if [[ -x /usr/bin/omarchy-boot-backend ]]; then
    if [[ $(/usr/bin/omarchy-boot-backend) == none ]]; then
      /usr/bin/mkinitcpio -P
    else
      /usr/bin/omarchy-boot-rebuild
    fi
  elif [[ -x /usr/bin/limine-mkinitcpio ]]; then
    /usr/bin/limine-mkinitcpio
  else
    /usr/bin/mkinitcpio -P
  fi
fi

tmp=$(mktemp "$state_dir/.bundled-colors.XXXXXXXX")
printf '%s\n' "$current_hash" >"$tmp"
chmod 0644 "$tmp"
mv -f -- "$tmp" "$hash_file"
