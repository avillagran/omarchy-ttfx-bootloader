#!/bin/bash
# The keyboard-order drop-in must place the keyboard hook immediately before
# plymouth, dedupe an existing keyboard entry, stay idempotent when sourced
# twice, add plymouth after udev on a legacy line without it (Omarchy 4.6 on
# older Apple Silicon installs), and never add it next to omarchy-splash.
set -euo pipefail

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
conf=$root/default/mkinitcpio/zz-ttfx-kbd-order.conf

fail() {
  printf 'not ok - %s\n' "$1" >&2
  exit 1
}

hooks_string() {
  local IFS=' '
  printf '%s' "${HOOKS[*]}"
}

HOOKS=(base udev plymouth keyboard autodetect microcode modconf kms keymap consolefont block encrypt filesystems fsck btrfs-overlayfs resume)
# shellcheck disable=SC1090
source "$conf"
[[ $(hooks_string) == "base udev keyboard plymouth autodetect microcode modconf kms keymap consolefont block encrypt filesystems fsck btrfs-overlayfs resume" ]] ||
  fail "keyboard is not immediately before plymouth: $(hooks_string)"

# shellcheck disable=SC1090
source "$conf"
[[ $(hooks_string) == "base udev keyboard plymouth autodetect microcode modconf kms keymap consolefont block encrypt filesystems fsck btrfs-overlayfs resume" ]] ||
  fail "drop-in is not idempotent: $(hooks_string)"

HOOKS=(base keyboard udev plymouth encrypt filesystems)
# shellcheck disable=SC1090
source "$conf"
[[ $(hooks_string) == "base udev keyboard plymouth encrypt filesystems" ]] ||
  fail "pre-existing keyboard entry is not deduped: $(hooks_string)"

# Omarchy 4.6 on a legacy Apple Silicon install: the platform's line, no plymouth.
HOOKS=(base asahi udev autodetect microcode modconf kms keyboard keymap consolefont block encrypt filesystems fsck)
# shellcheck disable=SC1090
source "$conf"
[[ $(hooks_string) == "base asahi udev keyboard plymouth autodetect microcode modconf kms keymap consolefont block encrypt filesystems fsck" ]] ||
  fail "a legacy line without plymouth does not get keyboard plymouth after udev: $(hooks_string)"
# shellcheck disable=SC1090
source "$conf"
[[ $(hooks_string) == "base asahi udev keyboard plymouth autodetect microcode modconf kms keymap consolefont block encrypt filesystems fsck" ]] ||
  fail "adding plymouth is not idempotent: $(hooks_string)"

# Omarchy 4.6's busybox line draws with omarchy-splash: no plymouth is added.
HOOKS=(base udev omarchy-splash keyboard autodetect block encrypt filesystems fsck)
# shellcheck disable=SC1090
source "$conf"
[[ $(hooks_string) == "base udev omarchy-splash autodetect block encrypt filesystems fsck keyboard" ]] ||
  fail "an omarchy-splash line must not get plymouth: $(hooks_string)"

# Without udev there is nowhere to start Plymouth from: only append keyboard.
HOOKS=(base encrypt filesystems)
# shellcheck disable=SC1090
source "$conf"
[[ $(hooks_string) == "base encrypt filesystems keyboard" ]] ||
  fail "missing udev must still append keyboard: $(hooks_string)"

grep -q '/etc/mkinitcpio.conf.d/zz-ttfx-kbd-order.conf \\$' "$root/scripts/common.sh" ||
  fail "the drop-in is not a managed file"
grep -q 'install -m 0644 "$root/default/mkinitcpio/zz-ttfx-kbd-order.conf" /etc/mkinitcpio.conf.d/zz-ttfx-kbd-order.conf' "$root/scripts/install.sh" ||
  fail "install.sh does not install the drop-in"
grep -q '/etc/systemd/system/plymouth-quit.service.d/20-ttfx-deactivate.conf \\$' "$root/scripts/common.sh" ||
  fail "the 2026-09 deactivate drop-in is no longer restored on uninstall"
grep -q "^ExecStart=/usr/bin/sh -c '/usr/bin/timeout -k 1s 3s /usr/bin/plymouth deactivate ||" \
  "$root/default/systemd/system/plymouth-quit.service.d/10-omarchy-retain-splash.conf" ||
  fail "the quit drop-in no longer releases DRM master first"

printf 'keyboard hook order: PASS\n'
