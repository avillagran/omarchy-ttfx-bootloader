#!/bin/bash
# Pacman ALPM hook helper for omarchy-ttfx-bootloader.
# Preserves the native TTFX Plymouth theme across omarchy / omarchy-settings /
# plymouth updates, falls back safely to stock Plymouth on ABI mismatch, and
# avoids duplicate initramfs rebuilds when 90-mkinitcpio-install already ran.
set -euo pipefail

sysroot=
arch=$(uname -m)
plymouth_version_override=
lsinitcpio_cmd=/usr/bin/lsinitcpio
install_cmd=/usr/local/lib/omarchy-plymouth-ttfx-install

if (( EUID == 0 )); then
  for override in \
    OMARCHY_TTFX_HOOK_ROOT \
    OMARCHY_TTFX_HOOK_ARCH \
    OMARCHY_TTFX_HOOK_PLYMOUTH_VERSION \
    OMARCHY_TTFX_HOOK_LSINITCPIO \
    OMARCHY_TTFX_HOOK_INSTALL_CMD; do
    if [[ -v $override ]]; then
      printf 'omarchy-ttfx-bootloader: refusing privileged override: %s\n' "$override" >&2
      exit 1
    fi
  done
  export PATH=/usr/bin:/usr/sbin
else
  sysroot=${OMARCHY_TTFX_HOOK_ROOT:-}
  [[ -n $sysroot ]] || { echo "omarchy-ttfx-bootloader: root is required" >&2; exit 1; }
  sysroot=${sysroot%/}
  arch=${OMARCHY_TTFX_HOOK_ARCH:-$arch}
  plymouth_version_override=${OMARCHY_TTFX_HOOK_PLYMOUTH_VERSION:-}
  lsinitcpio_cmd=${OMARCHY_TTFX_HOOK_LSINITCPIO:-$lsinitcpio_cmd}
  install_cmd=${OMARCHY_TTFX_HOOK_INSTALL_CMD:-$sysroot/usr/local/lib/omarchy-plymouth-ttfx-install}
fi

state_dir="$sysroot/var/lib/omarchy-ttfx-bootloader"
assets_dir="$state_dir/assets"
installed_hashes="$state_dir/installed.sha256"
saved_section="$state_dir/saved-ttfx.section"
live_descriptor="$sysroot/usr/share/plymouth/themes/omarchy/omarchy.plymouth"
live_module="$sysroot/usr/lib/plymouth/ttfx-plymouth.so"
cached_module="$state_dir/ttfx-plymouth-$arch.so"

is_plymouth_install() {
  [[ -f $state_dir/.installed ]] || return 1
  if [[ -f $state_dir/install-mode ]] && [[ $(<"$state_dir/install-mode") == omarchy-splash ]]; then
    return 1
  fi
  return 0
}

uses_omarchy_splash_only() {
  local hooks
  hooks=$(bash -c '
    root=$1
    [[ -r $root/etc/mkinitcpio.conf ]] && source "$root/etc/mkinitcpio.conf"
    for conf in "$root"/etc/mkinitcpio.conf.d/*.conf; do
      [[ -r $conf ]] && source "$conf"
    done
    printf "%s\n" "${HOOKS[*]:-}"
  ' bash "$sysroot" 2>/dev/null) || hooks=
  [[ " $hooks " == *" omarchy-splash "* && " $hooks " != *" plymouth "* ]]
}

descriptor_is_native() {
  local path=$1
  [[ -f $path && ! -L $path ]] &&
    grep -Fxq '[ttfx]' "$path" &&
    grep -Fxq 'ModuleName=ttfx-plymouth' "$path"
}

backup_name() {
  printf '%s' "${1//\//_}"
}

backup_file() {
  local rel_path=$1 live_path=$2 name
  name=$(backup_name "$rel_path")
  rm -f -- "$state_dir/$name" "$state_dir/$name.absent"
  if [[ -e $live_path || -L $live_path ]]; then
    cp -a --no-dereference "$live_path" "$state_dir/$name"
  else
    : >"$state_dir/$name.absent"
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

still_ours() {
  local rel_path=$1 live_path=$2 recorded current
  recorded=$(recorded_hash "$rel_path") || return 1
  [[ -f $live_path && ! -L $live_path ]] || return 1
  current=$(sha256sum -- "$live_path" | cut -d' ' -f1)
  [[ $current == "$recorded" ]]
}

update_recorded_hash() {
  local rel_path=$1 live_path=$2 new_hash tmp hash path replaced=0
  [[ -f $installed_hashes && -f $live_path && ! -L $live_path ]] || return 0
  new_hash=$(sha256sum -- "$live_path" | cut -d' ' -f1)
  tmp=$(mktemp "$state_dir/.installed.sha256.XXXXXXXX")
  while read -r hash path; do
    if [[ $path == "$rel_path" ]]; then
      printf '%s  %s\n' "$new_hash" "$rel_path"
      replaced=1
    elif [[ -n $hash && -n $path ]]; then
      printf '%s  %s\n' "$hash" "$path"
    fi
  done <"$installed_hashes" >"$tmp"
  if (( ! replaced )); then
    printf '%s  %s\n' "$new_hash" "$rel_path" >>"$tmp"
  fi
  chmod 0644 "$tmp"
  mv -f -- "$tmp" "$installed_hashes"
}

supported_plymouth_abi() {
  local abi=
  if [[ -r $sysroot/usr/local/lib/omarchy-plymouth-ttfx-install ]]; then
    abi=$(sed -n 's/^readonly supported_abi=\([0-9.]*\)$/\1/p' \
      "$sysroot/usr/local/lib/omarchy-plymouth-ttfx-install" | head -n 1)
  fi
  printf '%s\n' "${abi:-26.134.222}"
}

installed_plymouth_version() {
  if [[ -n $plymouth_version_override ]]; then
    printf '%s\n' "$plymouth_version_override"
    return 0
  fi
  local ver
  if command -v pkgconf >/dev/null 2>&1; then
    ver=$(pkgconf --modversion ply-splash-core 2>/dev/null || true)
    if [[ -n $ver ]]; then
      printf '%s\n' "$ver"
      return 0
    fi
  fi
  if command -v pacman >/dev/null 2>&1; then
    ver=$(pacman -Q plymouth 2>/dev/null || true)
    ver=${ver#plymouth }
    if [[ -n $ver ]]; then
      printf '%s\n' "$ver"
      return 0
    fi
  fi
  return 1
}

extract_ttfx_section() {
  awk '
    /^\[ttfx\]$/ { in_section=1; print; next }
    /^\[/ && in_section { exit }
    in_section { print }
  ' "$1"
}

render_native_descriptor() {
  local template=$1 section_file=$2 output=$3
  if [[ -s $section_file ]]; then
    awk -v secfile="$section_file" '
      BEGIN {
        while ((getline line < secfile) > 0) {
          section = section line "\n"
        }
        close(secfile)
      }
      /^ModuleName=script$/ { print "ModuleName=ttfx-plymouth"; next }
      /^\[ttfx\]$/ {
        printf "%s", section
        in_ttfx = 1
        next
      }
      /^\[/ && in_ttfx {
        in_ttfx = 0
        print
        next
      }
      !in_ttfx { print }
    ' "$template" >"$output"
  else
    sed 's/^ModuleName=script$/ModuleName=ttfx-plymouth/' "$template" >"$output"
  fi
}

find_module_source() {
  if [[ -f $cached_module ]]; then
    printf '%s\n' "$cached_module"
    return 0
  fi
  if [[ -f $live_module ]]; then
    printf '%s\n' "$live_module"
    return 0
  fi
  return 1
}

collect_boot_images() {
  local link image preset name image_variable
  local -a found=() presets=()
  if [[ -d $sysroot/var/lib/omarchy/boot/current ]]; then
    for link in "$sysroot"/var/lib/omarchy/boot/current/*; do
      [[ -L $link ]] || continue
      image="$sysroot/var/lib/omarchy/boot/images/$(basename "$(readlink "$link")")/initramfs.img"
      [[ -f $image ]] && found+=("$image")
    done
  fi
  if [[ -d $sysroot/boot/EFI/Linux ]]; then
    while IFS= read -r -d '' image; do
      found+=("$image")
    done < <(find "$sysroot/boot/EFI/Linux" -maxdepth 1 -type f -name 'omarchy_linux*.efi' -print0 2>/dev/null | sort -z)
  fi
  if (( ${#found[@]} )); then
    printf '%s\0' "${found[@]}"
    return 0
  fi
  mapfile -d '' -t presets < <(find "$sysroot/etc/mkinitcpio.d" -maxdepth 1 -type f -name '*.preset' -print0 2>/dev/null | sort -z)
  if (( ${#presets[@]} )); then
    for preset in "${presets[@]}"; do
      (
        set +eu
        PRESETS=()
        # shellcheck disable=SC1090
        source "$preset" >/dev/null 2>&1
        for name in "${PRESETS[@]}"; do
          image_variable=${name}_image
          image=${!image_variable:-}
          if [[ $image == /* && -f $sysroot$image ]]; then
            printf '%s\0' "$sysroot$image"
          fi
        done
      )
    done | sort -zu
    return 0
  fi
  find "$sysroot/boot" -maxdepth 1 -type f -name 'initramfs-*.img' -print0 2>/dev/null | sort -z
}

do_save() {
  is_plymouth_install || exit 0
  if descriptor_is_native "$live_descriptor"; then
    local tmp
    tmp=$(mktemp "$state_dir/.saved-ttfx.XXXXXXXX")
    extract_ttfx_section "$live_descriptor" >"$tmp"
    if [[ -s $tmp ]]; then
      chmod 0600 "$tmp"
      mv -f -- "$tmp" "$saved_section"
    else
      rm -f -- "$tmp"
    fi
  fi
}

do_reapply() {
  is_plymouth_install || exit 0
  uses_omarchy_splash_only && exit 0

  local wanted_abi current_ver module_src
  wanted_abi=$(supported_plymouth_abi)
  current_ver=$(installed_plymouth_version || true)
  module_src=$(find_module_source || true)

  if [[ -z $current_ver || ( $current_ver != "$wanted_abi" && $current_ver != "$wanted_abi-"* ) || -z $module_src ]]; then
    printf 'omarchy-ttfx-bootloader: Plymouth is %s (native module targets %s); keeping stock theme so boot stays safe.\n' \
      "${current_ver:-unknown}" "$wanted_abi" >&2
    printf 'omarchy-ttfx-bootloader: Re-run the installer with --build to rebuild TTFX for this Plymouth version.\n' >&2
    if descriptor_is_native "$live_descriptor"; then
      local tmp
      tmp=$(mktemp "$state_dir/.fallback-omarchy.plymouth.XXXXXXXX")
      sed 's/^ModuleName=ttfx-plymouth$/ModuleName=script/' "$live_descriptor" >"$tmp"
      chmod 0644 "$tmp"
      mv -f -- "$tmp" "$live_descriptor"
    fi
    exit 0
  fi

  if [[ ! -f $live_module ]]; then
    install -d -m 0755 "${live_module%/*}"
    install -m 0755 "$module_src" "$live_module"
    update_recorded_hash /usr/lib/plymouth/ttfx-plymouth.so "$live_module"
  fi

  if [[ -d $assets_dir ]]; then
    local asset rel target mode
    while IFS= read -r -d '' asset; do
      rel="/${asset#"$assets_dir/"}"
      target="$sysroot$rel"
      if ! still_ours "$rel" "$target"; then
        backup_file "$rel" "$target"
        mode=0644
        [[ -x $asset ]] && mode=0755
        install -d -m 0755 "${target%/*}"
        install -m "$mode" "$asset" "$target"
        update_recorded_hash "$rel" "$target"
      fi
    done < <(find "$assets_dir" -type f -print0 | sort -z)
  fi

  local template="$assets_dir/usr/share/omarchy/default/plymouth/omarchy.plymouth"
  if [[ -f $template ]] && ! descriptor_is_native "$live_descriptor"; then
    backup_file /usr/share/plymouth/themes/omarchy/omarchy.plymouth "$live_descriptor"
    local tmp
    tmp=$(mktemp "$state_dir/.omarchy.plymouth.XXXXXXXX")
    render_native_descriptor "$template" "$saved_section" "$tmp"
    chmod 0644 "$tmp"
    install -d -m 0755 "${live_descriptor%/*}"
    mv -f -- "$tmp" "$live_descriptor"
    update_recorded_hash /usr/share/plymouth/themes/omarchy/omarchy.plymouth "$live_descriptor"
  fi
}

do_verify() {
  is_plymouth_install || exit 0
  uses_omarchy_splash_only && exit 0
  descriptor_is_native "$live_descriptor" || exit 0

  local -a images=()
  mapfile -d '' -t images < <(collect_boot_images)
  (( ${#images[@]} )) || exit 0

  local image missing=0
  for image in "${images[@]}"; do
    if ! "$lsinitcpio_cmd" "$image" 2>/dev/null | grep -Eq '(^|/)usr/lib/plymouth/ttfx-plymouth\.so$'; then
      missing=1
      break
    fi
  done
  (( missing )) || exit 0

  local module_src
  module_src=$(find_module_source) || {
    echo "omarchy-ttfx-bootloader: missing native Plymouth module; skipping rebuild." >&2
    exit 0
  }
  [[ -x $install_cmd ]] || {
    printf 'omarchy-ttfx-bootloader: missing helper %s; skipping rebuild.\n' "$install_cmd" >&2
    exit 0
  }
  "$install_cmd" --module "$module_src"
}

case ${1:-} in
  save) do_save ;;
  reapply) do_reapply ;;
  verify) do_verify ;;
  *)
    echo "Usage: omarchy-plymouth-ttfx-pacman-hook <save|reapply|verify>" >&2
    exit 2
    ;;
esac
