#!/bin/bash
set -euo pipefail

[[ $EUID == 0 ]] || { echo "Run this script through sudo." >&2; exit 1; }
export PATH=/usr/share/omarchy/bin:/usr/local/bin:/usr/bin:/usr/sbin

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/common.sh
source "$root/scripts/common.sh"
acquire_installer_lock
acquire_plymouth_lock

[[ -f $state_dir/.installed ]] || { echo "No TTFX installer state found." >&2; exit 1; }
if [[ ! -f $installed_hashes ]]; then
  echo "This TTFX install comes from the 2026-09 installer, whose backups may predate package updates." >&2
  echo "Run the current installer once, then uninstall." >&2
  exit 1
fi
invoking_user=$(<"$state_dir/invoking-user")
user_home=$(<"$state_dir/user-home")
menu_extension="$user_home/.config/omarchy/extensions/omarchy-menu.jsonc"
hypr_autostart="$user_home/.config/hypr/autostart.lua"
install_mode=plymouth
[[ -f $state_dir/install-mode ]] && install_mode=$(<"$state_dir/install-mode")

if [[ $install_mode == omarchy-splash ]]; then
  systemctl disable --now omarchy-ttfx-splash-colors.path 2>/dev/null || true
  left=()
  while IFS= read -r path; do
    if still_ours "$path"; then
      restore_file "$path"
    elif recorded_hash "$path" >/dev/null && [[ -e $path ]]; then
      left+=("$path")
    fi
  done < <(splash_managed_files)
  rmdir --ignore-fail-on-non-empty "$qml_module_dir" "${qml_module_dir%/*}" 2>/dev/null || true
  systemctl daemon-reload 2>/dev/null || true
  if command -v omarchy-update-boot-splash >/dev/null; then
    omarchy-update-boot-splash
  else
    rebuild_boot_images
  fi
  if [[ -n $invoking_user && -d $user_home ]]; then
    runuser -u "$invoking_user" -- python3 "$root/scripts/menu-extension.py" remove "$menu_extension" ||
      echo "The Bootloader entries stay in $menu_extension; remove them by hand." >&2
  fi
  rm -rf -- "$state_dir"
  for path in "${left[@]}"; do
    printf 'Left as it is (changed since the install): %s\n' "$path"
  done
  echo "Uninstalled Omarchy.Ttfx for omarchy-splash. Reboot to test the restored boot splash."
  exit 0
fi

# Give back only what is still exactly as the install left it. A file changed
# since, for example by an omarchy-settings update, already is someone
# else's and stays as it is.
# The bootloader theme goes first, while its apply script is still there.
if [[ -x $boot_theme_apply ]] && ! "$boot_theme_apply" --remove; then
  echo "The bootloader theme could not be removed; see /var/lib/omarchy-boot-theme." >&2
fi
systemctl disable --now omarchy-plymouth-ttfx-colors.path omarchy-plymouth-ttfx-colors.service 2>/dev/null || true

left=()
while IFS= read -r path; do
  if ours_now "$path"; then
    restore_file "$path"
  elif recorded_hash "$path" >/dev/null && [[ -e $path ]]; then
    left+=("$path")
  fi
done < <(managed_files)

if [[ -f $state_dir/omarchy-static.absent ]]; then
  rm -rf -- /usr/share/plymouth/themes/omarchy-static
elif [[ -d $state_dir/omarchy-static ]]; then
  rm -rf -- /usr/share/plymouth/themes/omarchy-static
  cp -a --no-dereference "$state_dir/omarchy-static" /usr/share/plymouth/themes/omarchy-static
fi

previous_theme=$(<"$state_dir/previous-theme")
[[ -n $previous_theme ]] || { echo "Missing previous Plymouth theme." >&2; exit 1; }
if [[ $(plymouth-set-default-theme) != "$previous_theme" ]]; then
  install -d -m 0755 /etc/plymouth
  # Plymouth's setter only replaces an existing Theme= line under [Daemon].
  if ! grep -Eq '^[[:space:]]*Theme[[:space:]]*=' /etc/plymouth/plymouthd.conf 2>/dev/null; then
    { printf '[Daemon]\nTheme=%s\n' "$previous_theme"; grep -Fvx '[Daemon]' /etc/plymouth/plymouthd.conf 2>/dev/null || true; } >/etc/plymouth/plymouthd.conf.new
    mv -fT /etc/plymouth/plymouthd.conf.new /etc/plymouth/plymouthd.conf
    chmod 0644 /etc/plymouth/plymouthd.conf
  fi
  plymouth-set-default-theme "$previous_theme"
fi
rmdir --ignore-fail-on-non-empty /etc/systemd/system/plymouth-quit.service.d /etc/systemd/system/plymouth-quit-wait.service.d 2>/dev/null || true
rmdir --ignore-fail-on-non-empty /etc/pacman.d/hooks 2>/dev/null || true
rmdir --ignore-fail-on-non-empty "$continuity_dir" 2>/dev/null || true
rmdir --ignore-fail-on-non-empty "$boot_theme_share/grub.d" "$boot_theme_share" 2>/dev/null || true
systemctl daemon-reload
rebuild_boot_images

if [[ -n $invoking_user && -d $user_home ]]; then
  runuser -u "$invoking_user" -- python3 "$root/scripts/menu-extension.py" remove "$menu_extension" ||
    echo "The Bootloader entries stay in $menu_extension; remove them by hand." >&2
  runuser -u "$invoking_user" -- python3 "$root/scripts/hypr-block.py" remove "$hypr_autostart" ||
    echo "The boot handoff block stays in $hypr_autostart; remove it by hand." >&2
fi

rm -rf -- "$state_dir"
for path in "${left[@]}"; do
  printf 'Left as it is (changed since the install): %s\n' "$path"
done
echo "Uninstalled TTFX Plymouth. Reboot to test the restored boot theme."
