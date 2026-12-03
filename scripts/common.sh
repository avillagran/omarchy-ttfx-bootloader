# Shared by scripts/install.sh and scripts/uninstall.sh; sourced, never run.

state_dir=/var/lib/omarchy-ttfx-bootloader
helper=/usr/local/lib/omarchy-plymouth-ttfx-install
pacman_hook_helper=/usr/local/lib/omarchy-plymouth-ttfx-pacman-hook
colors_sync_helper=/usr/local/lib/omarchy-plymouth-ttfx-colors-sync
installed_hashes=$state_dir/installed.sha256
recovery_theme_dir=/usr/share/plymouth/themes/omarchy-static
# The bootloader theme (Limine or GRUB): renderer and apply script. What the
# apply script writes to the bootloader is its own business: it backs up every
# file first under /var/lib/omarchy-boot-theme and --remove restores them.
boot_theme_share=/usr/share/omarchy/boot-theme
boot_theme_apply=$boot_theme_share/omarchy-boot-theme-apply
# The desktop side of the boot handoff: the continuity client and its
# launcher, where omarchy-plymouth-handoff looks for them.
continuity_dir=/usr/lib/omarchy/plymouth
# The Qt Quick module for Omarchy 4.6's omarchy-splash initramfs splash.
qml_module_dir=/usr/lib/qt6/qml/Omarchy/Ttfx
splash_ttfx_conf=/etc/omarchy/boot-splash-ttfx.conf
transaction_dir=
transaction_ready=false
runtime_commands=(
  omarchy-plymouth-effect-list
  omarchy-plymouth-effect-set
  omarchy-plymouth-effect-switcher
  omarchy-plymouth-playback-set
  omarchy-plymouth-set
)
splash_runtime_commands=(
  omarchy-plymouth-effect-list
  omarchy-plymouth-effect-set
  omarchy-plymouth-effect-switcher
)
runtime_dirs=(/usr/share/omarchy/bin /usr/local/bin /usr/bin)

# Every system path written when installing onto Omarchy 4.6's omarchy-splash.
splash_managed_files() {
  printf '%s\n' \
    "$qml_module_dir/libttfxqml.so" \
    "$qml_module_dir/qmldir" \
    /usr/share/omarchy/default/splash/ui/Logo.qml \
    /usr/share/omarchy/default/splash/ui/AnimatedLogo.qml \
    /usr/share/omarchy/default/splash/ui/Splash.qml \
    /usr/share/omarchy/shell/startup-cover.qml \
    /usr/share/omarchy/shell/services/ShutdownCover.qml \
    /etc/initcpio/install/omarchy-splash \
    /etc/initcpio/hooks/omarchy-splash \
    /usr/local/lib/omarchy-ttfx-splash-colors-sync \
    /etc/systemd/system/omarchy-ttfx-splash-colors.path \
    /etc/systemd/system/omarchy-ttfx-splash-colors.service \
    "$splash_ttfx_conf" \
    /usr/share/omarchy/default/plymouth/ttfx-effects.txt
  local directory command
  for directory in "${runtime_dirs[@]}"; do
    for command in "${splash_runtime_commands[@]}"; do
      printf '%s/%s\n' "$directory" "$command"
    done
  done
}

# Every system path the installer writes. Paths an earlier installer wrote and
# this one removes stay listed, so their original state is restored too.
managed_files() {
  printf '%s\n' \
    /usr/lib/plymouth/ttfx-plymouth.so \
    /usr/share/plymouth/themes/omarchy/omarchy.plymouth \
    /usr/share/plymouth/themes/omarchy/omarchy.script \
    /usr/share/plymouth/themes/omarchy/ttfx-effects.txt \
    /usr/share/plymouth/themes/omarchy/boot-mark.png \
    /usr/share/omarchy/default/plymouth/omarchy.plymouth \
    /usr/share/omarchy/default/plymouth/omarchy.script \
    /usr/share/omarchy/default/plymouth/ttfx-effects.txt \
    /usr/share/omarchy/default/plymouth/boot-mark.png \
    /etc/plymouth/plymouthd.conf \
    /etc/mkinitcpio.conf.d/zz-ttfx-kbd-order.conf \
    /etc/systemd/system/plymouth-quit.service.d/10-omarchy-retain-splash.conf \
    /etc/systemd/system/plymouth-quit.service.d/20-ttfx-deactivate.conf \
    /etc/systemd/system/plymouth-quit-wait.service.d/10-omarchy-ttfx-deactivated.conf \
    /etc/systemd/system/omarchy-plymouth-reap.service \
    /etc/systemd/system/omarchy-plymouth-reap.timer \
    /etc/systemd/system/omarchy-plymouth-ttfx-colors.path \
    /etc/systemd/system/omarchy-plymouth-ttfx-colors.service \
    "$colors_sync_helper" \
    /usr/share/omarchy/bin/omarchy-plymouth-handoff \
    /usr/share/omarchy/bin/omarchy-plymouth-reap \
    /usr/share/omarchy/default/hypr/plymouth-handoff.lua \
    /usr/share/omarchy/default/splash/ui/AnimatedLogo.qml \
    /usr/share/omarchy/default/splash/ui/Logo.qml \
    /usr/share/omarchy/default/splash/ui/Splash.qml \
    /usr/share/omarchy/shell/startup-cover.qml \
    /usr/share/omarchy/shell/services/ShutdownCover.qml \
    /usr/share/uwsm/env.d/20-omarchy-ttfx-adopt \
    "$continuity_dir/omarchy-plymouth-continuity" \
    "$continuity_dir/omarchy-plymouth-continuity-run" \
    "$boot_theme_share/omarchy-boot-theme" \
    "$boot_theme_share/omarchy-boot-theme-apply" \
    "$boot_theme_share/logo-finals.txt" \
    "$boot_theme_share/grub.d/09_omarchy-boot-theme" \
    "$boot_theme_share/grub.d/10_omarchy-boot-theme-end" \
    /etc/pacman.d/hooks/15-omarchy-plymouth-ttfx-save.hook \
    /etc/pacman.d/hooks/85-omarchy-plymouth-ttfx-reapply.hook \
    /etc/pacman.d/hooks/92-omarchy-plymouth-ttfx-verify.hook \
    "$pacman_hook_helper" \
    "$helper"
  local directory command
  for directory in "${runtime_dirs[@]}"; do
    for command in "${runtime_commands[@]}"; do
      printf '%s/%s\n' "$directory" "$command"
    done
  done
}

backup_name() {
  printf '%s' "${1//\//_}"
}

has_backup() {
  local name
  name=$(backup_name "$1")
  [[ -e $state_dir/$name || -L $state_dir/$name || -e $state_dir/$name.absent ]]
}

backup_file() {
  local path=$1 name
  name=$(backup_name "$path")
  rm -f -- "$state_dir/$name" "$state_dir/$name.absent"
  if [[ -e $path || -L $path ]]; then
    cp -a --no-dereference "$path" "$state_dir/$name"
  else
    : >"$state_dir/$name.absent"
  fi
}

restore_file() {
  local path=$1 name
  name=$(backup_name "$path")
  if [[ -f $state_dir/$name.absent ]]; then
    rm -f -- "$path"
  elif [[ -e $state_dir/$name || -L $state_dir/$name ]]; then
    install -d -m 0755 "${path%/*}"
    cp -a --remove-destination "$state_dir/$name" "$path"
  fi
}

recorded_hash() {
  local wanted=$1 hash path
  [[ -f $installed_hashes ]] || return 1
  while read -r hash path; do
    if [[ $path == "$wanted" ]]; then
      printf '%s\n' "$hash"
      return 0
    fi
  done <"$installed_hashes"
  return 1
}

# True when the path still holds exactly what the last install wrote. Anything
# else, such as a package update that replaced the file, is no longer ours.
still_ours() {
  local recorded current
  recorded=$(recorded_hash "$1") || return 1
  [[ -f $1 && ! -L $1 ]] || return 1
  current=$(sha256sum -- "$1" | cut -d' ' -f1)
  [[ $current == "$recorded" ]]
}

# Runtime settings and branding edit only the live native descriptor. The
# packaged default template stays ours only while its exact installed hash
# matches; quattro's stock script fallback also contains a [ttfx] section.
is_descriptor() {
  [[ $1 == /usr/share/plymouth/themes/omarchy/omarchy.plymouth || $1 == /usr/share/omarchy/default/plymouth/omarchy.plymouth ]]
}

is_live_descriptor() {
  [[ $1 == /usr/share/plymouth/themes/omarchy/omarchy.plymouth ]]
}

ours_now() {
  still_ours "$1" && return 0
  is_live_descriptor "$1" && [[ -f $1 && ! -L $1 ]] &&
    grep -Fxq '[ttfx]' "$1" && grep -Fxq 'ModuleName=ttfx-plymouth' "$1"
}

record_installed_hashes() {
  local path
  while IFS= read -r path; do
    if [[ -f $path && ! -L $path ]]; then
      sha256sum -- "$path"
    fi
  done < <(managed_files) >"$installed_hashes.new"
  mv -f -- "$installed_hashes.new" "$installed_hashes"
}

record_splash_installed_hashes() {
  local path
  while IFS= read -r path; do
    if [[ -f $path && ! -L $path ]]; then
      sha256sum -- "$path"
    fi
  done < <(splash_managed_files) >"$installed_hashes.new"
  mv -f -- "$installed_hashes.new" "$installed_hashes"
}

begin_splash_install_transaction() {
  transaction_ready=false
  transaction_dir=$(mktemp -d "${TMPDIR:-/var/tmp}/omarchy-ttfx-transaction.XXXXXXXX") || return 1
  chmod 0700 "$transaction_dir" || return 1
  local state_dir=$transaction_dir/files path
  install -d -m 0700 "$state_dir" || return 1
  while IFS= read -r path; do
    backup_file "$path" || return 1
  done < <(splash_managed_files)
  transaction_ready=true
}

rollback_splash_install_transaction() {
  $transaction_ready || return 0
  [[ -n $transaction_dir && -d $transaction_dir/files ]] || return 1
  local state_dir=$transaction_dir/files path failed=0
  while IFS= read -r path; do
    restore_file "$path" || failed=1
  done < <(splash_managed_files)
  rmdir --ignore-fail-on-non-empty "$qml_module_dir" "${qml_module_dir%/*}" 2>/dev/null || true
  systemctl disable --now omarchy-ttfx-splash-colors.path 2>/dev/null || true
  systemctl daemon-reload 2>/dev/null || true
  if $boot_changed; then
    if command -v omarchy-update-boot-splash >/dev/null; then
      omarchy-update-boot-splash || failed=1
    else
      rebuild_boot_images || failed=1
    fi
  fi
  printf 'Pre-attempt backup retained at %s\n' "$transaction_dir" >&2
  return "$failed"
}

# Omarchy 4.6 rebuilds for Limine and systemd-boot through omarchy-boot-rebuild;
# earlier releases and machines with neither loader rebuild directly.
rebuild_boot_images() {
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
}

# Serialize install and uninstall so transaction snapshots cannot race.
acquire_installer_lock() {
  local lock=${1:-/run/lock/omarchy-ttfx-bootloader.lock}
  exec {installer_lock_fd}>"$lock"
  flock -n "$installer_lock_fd" || {
    echo "Another TTFX install or uninstall is running." >&2
    return 1
  }
}

acquire_plymouth_lock() {
  local lock=${1:-/run/lock/omarchy-plymouth.lock}
  exec {OMARCHY_PLYMOUTH_LOCK_FD}>"$lock"
  flock -n "$OMARCHY_PLYMOUTH_LOCK_FD" || {
    echo "Plymouth settings are being changed by another command." >&2
    return 1
  }
  export OMARCHY_PLYMOUTH_LOCK_FD
}

# Keep a separate pre-attempt snapshot for upgrades as well as first installs.
# The long-lived state_dir backups still describe what uninstall must restore.
begin_install_transaction() {
  transaction_ready=false
  transaction_dir=$(mktemp -d "${TMPDIR:-/var/tmp}/omarchy-ttfx-transaction.XXXXXXXX") || return 1
  chmod 0700 "$transaction_dir" || return 1
  local state_dir=$transaction_dir/files path
  install -d -m 0700 "$state_dir" || return 1
  while IFS= read -r path; do
    backup_file "$path" || return 1
  done < <(managed_files)
  if [[ -e $recovery_theme_dir || -L $recovery_theme_dir ]]; then
    cp -a --no-dereference "$recovery_theme_dir" "$transaction_dir/recovery" || return 1
  else
    : >"$transaction_dir/recovery.absent" || return 1
  fi
  plymouth-set-default-theme >"$transaction_dir/theme" || return 1
  [[ -s $transaction_dir/theme ]] || return 1
  transaction_ready=true
}

rollback_install_transaction() {
  $transaction_ready || return 0
  [[ -n $transaction_dir && -d $transaction_dir/files ]] || return 1
  local state_dir=$transaction_dir/files path failed=0 retired recovery_clear=true
  while IFS= read -r path; do
    restore_file "$path" || failed=1
  done < <(managed_files)
  if [[ -e $recovery_theme_dir || -L $recovery_theme_dir ]]; then
    # Retire the replacement beside itself, without traversing or deleting it.
    retired=$recovery_theme_dir.failed-${transaction_dir##*.}
    if ! mv -T -- "$recovery_theme_dir" "$retired"; then
      failed=1
      recovery_clear=false
    fi
  fi
  if $recovery_clear && [[ -e $transaction_dir/recovery || -L $transaction_dir/recovery ]]; then
    cp -a --no-dereference "$transaction_dir/recovery" "$recovery_theme_dir" || failed=1
  fi
  systemctl daemon-reload || failed=1
  if $boot_changed; then
    plymouth-set-default-theme "$(<"$transaction_dir/theme")" || failed=1
    rebuild_boot_images || failed=1
  fi
  printf 'Pre-attempt backup retained at %s\n' "$transaction_dir" >&2
  return "$failed"
}

# prebuilt/manifest pins the release modules. It is parsed as data, never
# sourced: abi=, release=, source_commit= and one sha256 per architecture.
read_prebuilt_manifest() {
  local manifest=$1 key value
  declare -gA prebuilt_sha256=()
  prebuilt_abi= prebuilt_release= prebuilt_commit=
  [[ -f $manifest ]] || { echo "Missing prebuilt manifest: $manifest" >&2; return 1; }
  while IFS='=' read -r key value; do
    [[ -z $key || $key == \#* ]] && continue
    case "$key" in
      abi) [[ $value =~ ^[0-9]+(\.[0-9]+)+$ ]] && prebuilt_abi=$value ;;
      release) [[ $value == https://github.com/* ]] && prebuilt_release=$value ;;
      source_commit) [[ $value =~ ^[0-9a-f]{40}$ ]] && prebuilt_commit=$value ;;
      x86_64|aarch64|continuity_x86_64|continuity_aarch64) [[ $value =~ ^[0-9a-f]{64}$ ]] && prebuilt_sha256[$key]=$value ;;
    esac
  done <"$manifest"
  [[ -n $prebuilt_abi && -n $prebuilt_release && -n $prebuilt_commit ]] ||
    { echo "Invalid prebuilt manifest: $manifest" >&2; return 1; }
}
