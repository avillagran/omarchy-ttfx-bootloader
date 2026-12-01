#!/bin/bash
# Rootless verification of Omarchy 4.6 omarchy-splash TTFX config and menu helpers.
set -euo pipefail

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
export TMPDIR=${TMPDIR:-/var/tmp}
workdir=$(mktemp -d "$TMPDIR/omarchy-splash-qml-test.XXXXXXXX")
conf="$workdir/boot-splash-ttfx.conf"
menu="$workdir/omarchy-menu.jsonc"

export PATH="$root/bin:$PATH"
export OMARCHY_PATH="$root"
export OMARCHY_SPLASH_TTFX_CONF="$conf"
export OMARCHY_SPLASH_SKIP_REBUILD=1

# 1. Missing conf defaults to decrypt.
[[ $(omarchy-plymouth-effect-set current) == "decrypt" ]]
resolved=$(omarchy-plymouth-effect-set resolved)
grep -qx 'mode=fixed' <<<"$resolved"
grep -qx 'effect=decrypt' <<<"$resolved"
grep -qx 'seed=22321466108495961' <<<"$resolved"

# 2. Setting a valid fixed effect updates conf and current.
omarchy-plymouth-effect-set rain >/dev/null
[[ $(omarchy-plymouth-effect-set current) == "rain" ]]
grep -qx 'mode=fixed' "$conf"
grep -qx 'effect=rain' "$conf"

# 3. Setting random selects a known effect and uint64 seed.
omarchy-plymouth-effect-set random >/dev/null
[[ $(omarchy-plymouth-effect-set current) == "random" ]]
resolved=$(omarchy-plymouth-effect-set resolved)
grep -qx 'mode=random' <<<"$resolved"
chosen_effect=$(awk -F= '$1 == "effect" { print $2 }' <<<"$resolved")
chosen_seed=$(awk -F= '$1 == "seed" { print $2 }' <<<"$resolved")
grep -qx "$chosen_effect" "$root/default/plymouth/ttfx-effects.txt"
[[ $chosen_seed =~ ^(0|[1-9][0-9]{0,19})$ ]]

# 4. Off and unknown effects are rejected without mutating conf.
before=$(cat "$conf")
if omarchy-plymouth-effect-set off >/dev/null 2>&1; then
  echo "Expected off to be rejected in omarchy-splash mode" >&2
  exit 1
fi
if omarchy-plymouth-effect-set no-such-effect >/dev/null 2>&1; then
  echo "Expected unknown effect to be rejected" >&2
  exit 1
fi
[[ $(cat "$conf") == "$before" ]]

# 5. Corrupt conf falls back safely to fixed/decrypt with default seed.
printf 'mode=bogus\neffect=off\nseed=99999999999999999999\n' >"$conf"
[[ $(omarchy-plymouth-effect-set current) == "decrypt" ]]
resolved=$(omarchy-plymouth-effect-set resolved)
grep -qx 'mode=fixed' <<<"$resolved"
grep -qx 'effect=decrypt' <<<"$resolved"
grep -qx 'seed=22321466108495961' <<<"$resolved"

# 6. Playback query reports input-only; playback mutation is rejected cleanly.
[[ $(omarchy-plymouth-effect-set playback current) == "input-only" ]]
if omarchy-plymouth-effect-set playback full-animated >/dev/null 2>&1; then
  echo "Expected playback full-animated to fail in omarchy-splash mode" >&2
  exit 1
fi

# 7. Splash menu extension adds and removes cleanly.
python3 "$root/scripts/menu-extension.py" add "$menu" "$root/default/omarchy/ttfx-splash-menu.jsonc"
grep -q '"appearance.bootloader"' "$menu"
grep -q '"appearance.bootloader.effect"' "$menu"
! grep -q '"appearance.bootloader.full-animated"' "$menu"
python3 "$root/scripts/menu-extension.py" remove "$menu"
! grep -q '"appearance.bootloader' "$menu"
node -e '
  const raw = require("fs").readFileSync(process.argv[1], "utf8")
  const stripped = raw.replace(/^\s*\/\/[^\n]*(\n|$)/gm, "").replace(/,(\s*[}\]])/g, "$1")
  const obj = stripped.trim() ? JSON.parse(stripped) : {}
  if (Object.keys(obj).length !== 0) process.exit(1)
' "$menu"

# 8. Bundled Omarchy 4.6 splash override files and non-UKI color sync are present.
for rel in \
  default/splash-ttfx/ui/Logo.qml \
  default/splash-ttfx/ui/AnimatedLogo.qml \
  default/splash-ttfx/ui/Splash.qml \
  default/splash-ttfx/shell/startup-cover.qml \
  default/splash-ttfx/initcpio/omarchy-splash \
  default/splash-ttfx/hooks/omarchy-splash \
  default/splash-ttfx/systemd/omarchy-ttfx-splash-colors-sync \
  default/splash-ttfx/systemd/omarchy-ttfx-splash-colors.path \
  default/splash-ttfx/systemd/omarchy-ttfx-splash-colors.service \
  native/ttfx-qml/CMakeLists.txt \
  native/ttfx-qml/ttfxlogo.h \
  native/ttfx-qml/ttfxlogo.cpp; do
  [[ -f $root/$rel ]] || { echo "Missing required splash-ttfx file: $rel" >&2; exit 1; }
done
bash -n "$root/default/splash-ttfx/initcpio/omarchy-splash"
bash -n "$root/default/splash-ttfx/systemd/omarchy-ttfx-splash-colors-sync"
sh -n "$root/default/splash-ttfx/hooks/omarchy-splash"
grep -q '/usr/lib/omarchy-splash/colors' "$root/default/splash-ttfx/initcpio/omarchy-splash"
grep -q '/usr/lib/omarchy-splash/colors' "$root/default/splash-ttfx/hooks/omarchy-splash"
grep -q '/etc/omarchy/boot-splash-ttfx.conf' "$root/bin/omarchy-plymouth-effect-set"

printf 'omarchy-splash QML test: PASS (%s)\n' "$workdir"
