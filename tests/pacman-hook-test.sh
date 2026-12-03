#!/bin/bash
# Rootless tests for the pacman ALPM hook helper (scripts/pacman-hook.sh).
set -euo pipefail

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
hook="$root/scripts/pacman-hook.sh"
fixture=$(mktemp -d "${TMPDIR:-/var/tmp}/ttfx-pacman-hook-test.XXXXXXXX")
printf 'Test fixtures: %s\n' "$fixture"

fail() { printf 'not ok - %s\n' "$1" >&2; exit 1; }
pass() { printf 'ok - %s\n' "$1"; }

setup_sysroot() {
  local sr=$1
  mkdir -p \
    "$sr/var/lib/omarchy-ttfx-bootloader/assets/usr/share/omarchy/default/plymouth" \
    "$sr/var/lib/omarchy-ttfx-bootloader/assets/usr/share/plymouth/themes/omarchy" \
    "$sr/usr/share/plymouth/themes/omarchy" \
    "$sr/usr/share/omarchy/default/plymouth" \
    "$sr/usr/lib/plymouth" \
    "$sr/usr/local/lib" \
    "$sr/etc/mkinitcpio.conf.d" \
    "$sr/etc/mkinitcpio.d" \
    "$sr/boot"

  : >"$sr/var/lib/omarchy-ttfx-bootloader/.installed"
  printf 'plymouth\n' >"$sr/var/lib/omarchy-ttfx-bootloader/install-mode"
  printf 'FAKE_SO\n' >"$sr/var/lib/omarchy-ttfx-bootloader/ttfx-plymouth-aarch64.so"
  cp "$sr/var/lib/omarchy-ttfx-bootloader/ttfx-plymouth-aarch64.so" "$sr/usr/lib/plymouth/ttfx-plymouth.so"
  printf 'readonly supported_abi=26.134.222\n' >"$sr/usr/local/lib/omarchy-plymouth-ttfx-install"
  chmod 0755 "$sr/usr/local/lib/omarchy-plymouth-ttfx-install"

  # Cached installer assets.
  cp "$root/default/plymouth/omarchy.plymouth" "$sr/var/lib/omarchy-ttfx-bootloader/assets/usr/share/omarchy/default/plymouth/omarchy.plymouth"
  printf 'OUR_SCRIPT\n' >"$sr/var/lib/omarchy-ttfx-bootloader/assets/usr/share/plymouth/themes/omarchy/omarchy.script"
  cp "$root/default/plymouth/omarchy.plymouth" "$sr/usr/share/omarchy/default/plymouth/omarchy.plymouth"
  printf 'OUR_SCRIPT\n' >"$sr/usr/share/plymouth/themes/omarchy/omarchy.script"

  # Live native descriptor with customized Effect, PlaybackMode, and AccentColor.
  cat >"$sr/usr/share/plymouth/themes/omarchy/omarchy.plymouth" <<'EOF'
[Plymouth Theme]
Name=Omarchy
Description=Omarchy splash screen.
ModuleName=ttfx-plymouth

[ttfx]
ImageDir=/usr/share/plymouth/themes/omarchy
Enabled=true
Mode=fixed
Effect=rain
Seed=999999
PlaybackMode=loop
BackgroundColor=1a1b26
TextColor=ffffff
MessageColor=b8bec9
AccentColor=7aa2f7

[script]
ImageDir=/usr/share/plymouth/themes/omarchy
ScriptFile=/usr/share/plymouth/themes/omarchy/omarchy.script
EOF

  # Initial uninstall backups (from older omarchy-settings) and hashes.
  printf 'OLD_STOCK_DESC\n' >"$sr/var/lib/omarchy-ttfx-bootloader/_usr_share_plymouth_themes_omarchy_omarchy.plymouth"
  printf 'OLD_STOCK_SCRIPT\n' >"$sr/var/lib/omarchy-ttfx-bootloader/_usr_share_plymouth_themes_omarchy_omarchy.script"
  {
    printf '%s  %s\n' "$(sha256sum "$sr/usr/share/plymouth/themes/omarchy/omarchy.plymouth" | cut -d' ' -f1)" /usr/share/plymouth/themes/omarchy/omarchy.plymouth
    printf '%s  %s\n' "$(sha256sum "$sr/usr/share/plymouth/themes/omarchy/omarchy.script" | cut -d' ' -f1)" /usr/share/plymouth/themes/omarchy/omarchy.script
    printf '%s  %s\n' "$(sha256sum "$sr/usr/share/omarchy/default/plymouth/omarchy.plymouth" | cut -d' ' -f1)" /usr/share/omarchy/default/plymouth/omarchy.plymouth
  } >"$sr/var/lib/omarchy-ttfx-bootloader/installed.sha256"

  # Platform-owned Apple Silicon hooks + zz-ttfx-kbd-order.conf.
  printf 'HOOKS=(base asahi udev autodetect kms keyboard block encrypt filesystems fsck)\n' >"$sr/etc/mkinitcpio.conf"
  cp "$root/default/mkinitcpio/zz-ttfx-kbd-order.conf" "$sr/etc/mkinitcpio.conf.d/zz-ttfx-kbd-order.conf"

  # Preset pointing to /boot/initramfs-linux-aurora.img.
  cat >"$sr/etc/mkinitcpio.d/linux-aurora.preset" <<'EOF'
PRESETS=('default')
default_image="/boot/initramfs-linux-aurora.img"
EOF
  printf 'INITRAMFS\n' >"$sr/boot/initramfs-linux-aurora.img"
}

# Fake lsinitcpio and fake native installer.
fake_bin="$fixture/bin"
mkdir -p "$fake_bin"
cat >"$fake_bin/lsinitcpio-present" <<'EOF'
#!/bin/bash
printf 'usr/lib/modules/7.3.0-4-1-ARCH/kernel/drivers/hid/hid-apple.ko\n'
printf 'usr/lib/plymouth/ttfx-plymouth.so\n'
EOF
cat >"$fake_bin/lsinitcpio-missing" <<'EOF'
#!/bin/bash
printf 'usr/lib/modules/7.3.0-4-1-ARCH/kernel/drivers/hid/hid-apple.ko\n'
printf 'usr/lib/plymouth/script.so\n'
EOF
cat >"$fake_bin/fake-install" <<'EOF'
#!/bin/bash
printf '%s\n' "$*" >"${FAKE_INSTALL_LOG:?}"
EOF
chmod 0755 "$fake_bin/lsinitcpio-present" "$fake_bin/lsinitcpio-missing" "$fake_bin/fake-install"

# 1. Full upgrade cycle: save -> omarchy-settings overwrites files -> reapply -> verify.
sr1="$fixture/case1-upgrade"
setup_sysroot "$sr1"
OMARCHY_TTFX_HOOK_ROOT="$sr1" OMARCHY_TTFX_HOOK_ARCH=aarch64 \
  bash "$hook" save
grep -Fxq 'Effect=rain' "$sr1/var/lib/omarchy-ttfx-bootloader/saved-ttfx.section" || fail "save did not record Effect=rain"
grep -Fxq 'AccentColor=7aa2f7' "$sr1/var/lib/omarchy-ttfx-bootloader/saved-ttfx.section" || fail "save did not record AccentColor"

# Simulate omarchy-settings 4.6.0rc3 overwriting live theme files with stock script.
printf '[Plymouth Theme]\nName=Omarchy\nModuleName=script\n# NEW STOCK 4.6.0rc3\n' >"$sr1/usr/share/plymouth/themes/omarchy/omarchy.plymouth"
printf 'NEW_STOCK_SCRIPT_460RC3\n' >"$sr1/usr/share/plymouth/themes/omarchy/omarchy.script"

OMARCHY_TTFX_HOOK_ROOT="$sr1" OMARCHY_TTFX_HOOK_ARCH=aarch64 \
  OMARCHY_TTFX_HOOK_PLYMOUTH_VERSION=26.134.222-3 \
  bash "$hook" reapply

grep -Fxq 'ModuleName=ttfx-plymouth' "$sr1/usr/share/plymouth/themes/omarchy/omarchy.plymouth" || fail "reapply did not restore ModuleName=ttfx-plymouth"
grep -Fxq 'Effect=rain' "$sr1/usr/share/plymouth/themes/omarchy/omarchy.plymouth" || fail "reapply did not preserve Effect=rain"
grep -Fxq 'PlaybackMode=loop' "$sr1/usr/share/plymouth/themes/omarchy/omarchy.plymouth" || fail "reapply did not preserve PlaybackMode=loop"
grep -Fxq 'AccentColor=7aa2f7' "$sr1/usr/share/plymouth/themes/omarchy/omarchy.plymouth" || fail "reapply did not preserve AccentColor"
grep -Fxq 'OUR_SCRIPT' "$sr1/usr/share/plymouth/themes/omarchy/omarchy.script" || fail "reapply did not restore cached omarchy.script"
grep -Fq 'NEW STOCK 4.6.0rc3' "$sr1/var/lib/omarchy-ttfx-bootloader/_usr_share_plymouth_themes_omarchy_omarchy.plymouth" ||
  fail "reapply did not refresh uninstall backup with newer stock descriptor"
grep -Fxq 'NEW_STOCK_SCRIPT_460RC3' "$sr1/var/lib/omarchy-ttfx-bootloader/_usr_share_plymouth_themes_omarchy_omarchy.script" ||
  fail "reapply did not refresh uninstall backup with newer stock script"
recorded_script_hash=$(awk '$2 == "/usr/share/plymouth/themes/omarchy/omarchy.script" { print $1 }' "$sr1/var/lib/omarchy-ttfx-bootloader/installed.sha256")
actual_script_hash=$(sha256sum "$sr1/usr/share/plymouth/themes/omarchy/omarchy.script" | cut -d' ' -f1)
[[ $recorded_script_hash == "$actual_script_hash" ]] || fail "reapply did not refresh installed.sha256"
pass "save + reapply preserves selection, restores assets, and refreshes uninstall backups"

# 2. Verify skips rebuild when 90-mkinitcpio-install already bundled ttfx-plymouth.so.
rm -f "$fixture/install.log"
FAKE_INSTALL_LOG="$fixture/install.log" \
  OMARCHY_TTFX_HOOK_ROOT="$sr1" OMARCHY_TTFX_HOOK_ARCH=aarch64 \
  OMARCHY_TTFX_HOOK_LSINITCPIO="$fake_bin/lsinitcpio-present" \
  OMARCHY_TTFX_HOOK_INSTALL_CMD="$fake_bin/fake-install" \
  bash "$hook" verify
[[ ! -e $fixture/install.log ]] || fail "verify rebuilt unnecessarily when ttfx-plymouth.so was already in initramfs"
pass "verify skips duplicate rebuild when initramfs already has ttfx-plymouth.so"

# 3. Verify rebuilds when omarchy-settings upgraded alone and ttfx-plymouth.so is absent.
FAKE_INSTALL_LOG="$fixture/install.log" \
  OMARCHY_TTFX_HOOK_ROOT="$sr1" OMARCHY_TTFX_HOOK_ARCH=aarch64 \
  OMARCHY_TTFX_HOOK_LSINITCPIO="$fake_bin/lsinitcpio-missing" \
  OMARCHY_TTFX_HOOK_INSTALL_CMD="$fake_bin/fake-install" \
  bash "$hook" verify
grep -Fq -- "--module $sr1/var/lib/omarchy-ttfx-bootloader/ttfx-plymouth-aarch64.so" "$fixture/install.log" ||
  fail "verify did not invoke installer when ttfx-plymouth.so was missing from initramfs"
pass "verify rebuilds initramfs when ttfx-plymouth.so is missing"

# 4. Plymouth ABI bump falls back safely to stock ModuleName=script and does not fail boot.
sr2="$fixture/case2-abi-mismatch"
setup_sysroot "$sr2"
rm -f "$fixture/abi-install.log"
warn_out=$(OMARCHY_TTFX_HOOK_ROOT="$sr2" OMARCHY_TTFX_HOOK_ARCH=aarch64 \
  OMARCHY_TTFX_HOOK_PLYMOUTH_VERSION=27.0.0-1 \
  bash "$hook" reapply 2>&1)
grep -Fq 'keeping stock theme so boot stays safe' <<<"$warn_out" || fail "ABI mismatch did not emit warning"
grep -Fxq 'ModuleName=script' "$sr2/usr/share/plymouth/themes/omarchy/omarchy.plymouth" ||
  fail "ABI mismatch did not switch live descriptor safely back to script"
FAKE_INSTALL_LOG="$fixture/abi-install.log" \
  OMARCHY_TTFX_HOOK_ROOT="$sr2" OMARCHY_TTFX_HOOK_ARCH=aarch64 \
  OMARCHY_TTFX_HOOK_LSINITCPIO="$fake_bin/lsinitcpio-missing" \
  OMARCHY_TTFX_HOOK_INSTALL_CMD="$fake_bin/fake-install" \
  bash "$hook" verify
[[ ! -e $fixture/abi-install.log ]] || fail "verify attempted rebuild after ABI fallback"
pass "Plymouth ABI mismatch falls back safely to stock script without failing"

# 5. Host switched to omarchy-splash without plymouth: reapply and verify are no-ops.
sr3="$fixture/case3-omarchy-splash"
setup_sysroot "$sr3"
printf 'HOOKS=(base udev omarchy-splash keyboard block encrypt filesystems fsck)\n' >"$sr3/etc/mkinitcpio.conf"
printf '[Plymouth Theme]\nModuleName=script\n' >"$sr3/usr/share/plymouth/themes/omarchy/omarchy.plymouth"
rm -f "$fixture/splash-install.log"
OMARCHY_TTFX_HOOK_ROOT="$sr3" OMARCHY_TTFX_HOOK_ARCH=aarch64 \
  OMARCHY_TTFX_HOOK_PLYMOUTH_VERSION=26.134.222-3 \
  bash "$hook" reapply
grep -Fxq 'ModuleName=script' "$sr3/usr/share/plymouth/themes/omarchy/omarchy.plymouth" ||
  fail "reapply touched omarchy.plymouth on an omarchy-splash host"
FAKE_INSTALL_LOG="$fixture/splash-install.log" \
  OMARCHY_TTFX_HOOK_ROOT="$sr3" OMARCHY_TTFX_HOOK_ARCH=aarch64 \
  OMARCHY_TTFX_HOOK_LSINITCPIO="$fake_bin/lsinitcpio-missing" \
  OMARCHY_TTFX_HOOK_INSTALL_CMD="$fake_bin/fake-install" \
  bash "$hook" verify
[[ ! -e $fixture/splash-install.log ]] || fail "verify ran on an omarchy-splash host"
pass "omarchy-splash hosts without plymouth are left untouched"

# 6. Plymouth theme color sync rebuilds only when /var/lib/omarchy/login/colors changes.
colors_sync="$root/scripts/plymouth-colors-sync.sh"
sr4="$fixture/case4-colors-sync"
setup_sysroot "$sr4"
mkdir -p "$sr4/var/lib/omarchy/login"
printf 'background=#1c1c1e\nforeground=#f5f5f7\naccent=#ff9f0a\n' >"$sr4/var/lib/omarchy/login/colors"
cat >"$fake_bin/fake-rebuild" <<'EOF'
#!/bin/bash
printf 'rebuilt\n' >>"${FAKE_REBUILD_LOG:?}"
EOF
chmod 0755 "$fake_bin/fake-rebuild"
rm -f "$fixture/rebuild.log"
FAKE_REBUILD_LOG="$fixture/rebuild.log" \
  OMARCHY_TTFX_COLORS_ROOT="$sr4" \
  OMARCHY_TTFX_COLORS_REBUILD_CMD="$fake_bin/fake-rebuild" \
  bash "$colors_sync"
[[ $(wc -l <"$fixture/rebuild.log") -eq 1 ]] || fail "colors sync did not rebuild on first theme color change"
# Second run with same colors must be a no-op.
FAKE_REBUILD_LOG="$fixture/rebuild.log" \
  OMARCHY_TTFX_COLORS_ROOT="$sr4" \
  OMARCHY_TTFX_COLORS_REBUILD_CMD="$fake_bin/fake-rebuild" \
  bash "$colors_sync"
[[ $(wc -l <"$fixture/rebuild.log") -eq 1 ]] || fail "colors sync rebuilt redundantly when colors were unchanged"
# Changing colors triggers exactly one more rebuild.
printf 'background=#0b0d10\nforeground=#ffffff\naccent=#7aa2f7\n' >"$sr4/var/lib/omarchy/login/colors"
FAKE_REBUILD_LOG="$fixture/rebuild.log" \
  OMARCHY_TTFX_COLORS_ROOT="$sr4" \
  OMARCHY_TTFX_COLORS_REBUILD_CMD="$fake_bin/fake-rebuild" \
  bash "$colors_sync"
[[ $(wc -l <"$fixture/rebuild.log") -eq 2 ]] || fail "colors sync did not rebuild when colors changed"
pass "theme color sync rebuilds once per palette change and skips duplicates"
