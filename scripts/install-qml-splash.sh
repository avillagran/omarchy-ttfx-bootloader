#!/bin/bash
# Installs Omarchy.Ttfx onto an Omarchy 4.6 machine using omarchy-splash.
# Sourced or invoked from scripts/install.sh with root privileges and installer lock held.
set -eEuo pipefail

[[ $EUID == 0 ]] || { echo "Run this script through sudo." >&2; exit 1; }
export PATH=/usr/share/omarchy/bin:/usr/local/bin:/usr/bin:/usr/sbin

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/common.sh
source "$root/scripts/common.sh"

arch=$(uname -m)
invoking_user=${SUDO_USER:-}
[[ -n $invoking_user && $invoking_user != root ]] || { echo "Run with: curl ... | bash (it enters sudo itself)" >&2; exit 1; }
user_home=$(getent passwd "$invoking_user" | cut -d: -f6)
[[ -n $user_home && -d $user_home ]] || { echo "Could not resolve the invoking user's home." >&2; exit 1; }
user_group=$(id -gn "$invoking_user")
menu_extension="$user_home/.config/omarchy/extensions/omarchy-menu.jsonc"

[[ -f /usr/share/omarchy/default/splash/ui/Logo.qml && -f /etc/initcpio/install/omarchy-splash ]] || {
  echo "Omarchy's omarchy-splash files are missing; nothing was changed." >&2
  exit 1
}

new_install=false
boot_changed=false
committed=false

restore_initial_state() {
  if ! $committed; then
    rollback_splash_install_transaction
  fi
}

on_failure() {
  local status=$?
  (( BASHPID == $$ )) || exit "$status"
  trap - ERR HUP INT TERM EXIT
  if ! restore_initial_state; then
    printf 'TTFX rollback was incomplete; inspect %s before rebooting.\n' "$transaction_dir" >&2
  fi
  exit "$status"
}
trap on_failure ERR HUP INT TERM EXIT

# Resolve cargo (prefer root's cargo, else the invoking user's rustup cargo).
# Keep system $PATH ahead of mise shims so /usr/bin/cmake is never shadowed.
user_path="$user_home/.cargo/bin:$PATH:$user_home/.local/share/mise/shims"
user_cargo() {
  runuser -u "$invoking_user" -- env HOME="$user_home" PATH="$user_path" cargo "$@"
}
missing=()
required=(qt6-declarative cmake base-devel python)
for package in "${required[@]}"; do
  pacman -Q "$package" >/dev/null 2>&1 || missing+=("$package")
done
if ! cargo --version >/dev/null 2>&1 && ! user_cargo --version >/dev/null 2>&1; then
  missing+=(rust)
fi
if (( ${#missing[@]} )); then
  if ! pacman -S --needed --noconfirm "${missing[@]}"; then
    printf 'Could not install prerequisites: %s\nRun `omarchy update` and retry.\n' "${missing[*]}" >&2
    exit 1
  fi
fi

# Build Omarchy.Ttfx (native/ttfx-qml + offline vendored Rust engine) cleanly
# under /var/tmp so no build artifacts touch the user's home or repo.
build_dir=$(mktemp -d "${TMPDIR:-/var/tmp}/omarchy-ttfx-qml-install.XXXXXXXX")
build_as_user=false
if ! cargo --version >/dev/null 2>&1 && user_cargo --version >/dev/null 2>&1; then
  build_as_user=true
fi

install -d -m 0755 "$build_dir/src/native" "$build_dir/build"
cp -a -- "$root/native/plymouth-ttfx-engine" "$build_dir/src/native/"
cp -a -- "$root/native/ttfx-qml" "$build_dir/src/native/"

if $build_as_user; then
  chown -hR "$invoking_user:$user_group" "$build_dir"
  runuser -u "$invoking_user" -- env HOME="$user_home" PATH="$user_path" \
    cmake -S "$build_dir/src/native/ttfx-qml" -B "$build_dir/build" -DCMAKE_BUILD_TYPE=Release >/dev/null
  runuser -u "$invoking_user" -- env HOME="$user_home" PATH="$user_path" \
    cmake --build "$build_dir/build" -j"$(nproc)"
else
  cmake -S "$build_dir/src/native/ttfx-qml" -B "$build_dir/build" -DCMAKE_BUILD_TYPE=Release >/dev/null
  cmake --build "$build_dir/build" -j"$(nproc)"
fi

built_so="$build_dir/build/qml/Omarchy/Ttfx/libttfxqml.so"
built_qmldir="$build_dir/build/qml/Omarchy/Ttfx/qmldir"
[[ -f $built_so && -f $built_qmldir ]] || {
  echo "Omarchy.Ttfx build did not produce libttfxqml.so and qmldir." >&2
  exit 1
}
if ldd "$built_so" 2>&1 | grep -q 'not found'; then
  echo "Built libttfxqml.so has unresolved shared library dependencies:" >&2
  ldd "$built_so" >&2
  exit 1
fi

install -d -m 0700 "$state_dir"
begin_splash_install_transaction

if [[ ! -f $state_dir/.installed ]]; then
  new_install=true
fi
[[ -f $state_dir/invoking-user ]] || printf '%s\n' "$invoking_user" >"$state_dir/invoking-user"
[[ -f $state_dir/user-home ]] || printf '%s\n' "$user_home" >"$state_dir/user-home"

while IFS= read -r path; do
  if ! has_backup "$path"; then
    backup_file "$path"
  elif $new_install; then
    :
  elif ! still_ours "$path"; then
    backup_file "$path"
  fi
done < <(splash_managed_files)

install -d -m 0755 "$qml_module_dir" /etc/omarchy /usr/share/omarchy/default/plymouth
install -o root -g root -m 0755 "$built_so" "$qml_module_dir/libttfxqml.so"
install -o root -g root -m 0644 "$built_qmldir" "$qml_module_dir/qmldir"
install -m 0644 "$root/default/splash-ttfx/ui/Logo.qml" /usr/share/omarchy/default/splash/ui/Logo.qml
install -m 0644 "$root/default/splash-ttfx/ui/AnimatedLogo.qml" /usr/share/omarchy/default/splash/ui/AnimatedLogo.qml
install -m 0644 "$root/default/splash-ttfx/ui/Splash.qml" /usr/share/omarchy/default/splash/ui/Splash.qml
install -m 0644 "$root/default/splash-ttfx/shell/startup-cover.qml" /usr/share/omarchy/shell/startup-cover.qml
if [[ -f /usr/share/omarchy/shell/services/ShutdownCover.qml ]]; then
  install -m 0644 "$root/default/splash-ttfx/shell/services/ShutdownCover.qml" /usr/share/omarchy/shell/services/ShutdownCover.qml
fi
install -m 0644 "$root/default/splash-ttfx/initcpio/omarchy-splash" /etc/initcpio/install/omarchy-splash
install -m 0644 "$root/default/splash-ttfx/hooks/omarchy-splash" /etc/initcpio/hooks/omarchy-splash
install -m 0644 "$root/default/plymouth/ttfx-effects.txt" /usr/share/omarchy/default/plymouth/ttfx-effects.txt

# On non-UKI boots (classic Limine / GRUB on x86_64 or aarch64), systemd-stub
# does not inject /boot/loader/credentials/omarchy-splash.cred live, so watch
# /var/lib/omarchy/login/colors to keep boot splash colors synced on theme changes.
has_uki=false
if compgen -G '/boot/EFI/Linux/*.efi' >/dev/null || compgen -G '/efi/EFI/Linux/*.efi' >/dev/null; then
  has_uki=true
fi
if ! $has_uki; then
  install -d -m 0755 /usr/local/lib /etc/systemd/system
  install -o root -g root -m 0755 "$root/default/splash-ttfx/systemd/omarchy-ttfx-splash-colors-sync" \
    /usr/local/lib/omarchy-ttfx-splash-colors-sync
  install -o root -g root -m 0644 "$root/default/splash-ttfx/systemd/omarchy-ttfx-splash-colors.path" \
    /etc/systemd/system/omarchy-ttfx-splash-colors.path
  install -o root -g root -m 0644 "$root/default/splash-ttfx/systemd/omarchy-ttfx-splash-colors.service" \
    /etc/systemd/system/omarchy-ttfx-splash-colors.service
  systemctl daemon-reload
  systemctl enable --now omarchy-ttfx-splash-colors.path
else
  systemctl disable --now omarchy-ttfx-splash-colors.path 2>/dev/null || true
fi

# Preserve an existing effect selection across reinstalls; default to Decrypt.
if [[ ! -f $splash_ttfx_conf ]]; then
  printf 'mode=fixed\neffect=decrypt\n' >"$splash_ttfx_conf"
  chmod 0644 "$splash_ttfx_conf"
fi

for directory in "${runtime_dirs[@]}"; do
  install -d -m 0755 "$directory"
  for command in "${splash_runtime_commands[@]}"; do
    install -m 0755 "$root/bin/$command" "$directory/$command"
  done
done

printf 'omarchy-splash\n' >"$state_dir/install-mode"

boot_changed=true
if command -v omarchy-update-boot-splash >/dev/null; then
  omarchy-update-boot-splash
else
  rebuild_boot_images
fi

current=$(runuser -u "$invoking_user" -- env PATH=/usr/share/omarchy/bin:/usr/local/bin:/usr/bin omarchy-plymouth-effect-set current)
[[ -n $current && $current != off ]] || { echo "Installed effect getter resolved unexpectedly: $current" >&2; exit 1; }

record_splash_installed_hashes
: >"$state_dir/.installed"
committed=true
trap - ERR HUP INT TERM EXIT

# Remove any leftover Plymouth continuity handoff block from an Omarchy 4.5 upgrade.
runuser -u "$invoking_user" -- python3 "$root/scripts/hypr-block.py" remove \
  "$user_home/.config/hypr/autostart.lua" 2>/dev/null || true

menu_status="added to Menu > Appearance > Bootloader"
if ! runuser -u "$invoking_user" -- python3 "$root/scripts/menu-extension.py" add \
  "$menu_extension" "$root/default/omarchy/ttfx-splash-menu.jsonc"; then
  menu_status="not added to the menu (see the message above); the boot animation is installed"
fi

printf 'Build output retained at %s\n' "$build_dir"
printf 'Pre-attempt backup retained at %s\n' "$transaction_dir"
printf 'Installed Omarchy.Ttfx for omarchy-splash on %s (effect=%s), %s. Reboot to test it.\n' \
  "$arch" "$current" "$menu_status"
