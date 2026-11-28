#!/bin/bash
# The handoff block in the user's Hyprland autostart: only the lines between
# our markers ever change, adding twice keeps one block, and removing gives
# back the file byte for byte.
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
editor=(python3 "$root/scripts/hypr-block.py")
block=$root/default/hypr/ttfx-hypr-block.lua
fixture=$(mktemp -d "${TMPDIR:-/var/tmp}/ttfx-hypr-block-test.XXXXXXXX")
printf 'Test fixtures: %s\n' "$fixture"
fail() { printf 'FAIL: %s\n' "$1" >&2; exit 1; }

autostart=$fixture/autostart.lua
printf -- '-- Extra autostart processes.\n-- o.launch_on_start("my-service")\n' >"$autostart"
chmod 0640 "$autostart"
cp "$autostart" "$fixture/original"

"${editor[@]}" add "$autostart" "$block"
grep -Fxq -- '-- omarchy-ttfx-bootloader:start' "$autostart" || fail "add writes the start marker"
grep -Fq 'omarchy-plymouth-handoff' "$autostart" || fail "add writes the block"
head -2 "$autostart" | cmp -s - "$fixture/original" || fail "add keeps the user's lines as they were"
[[ $(stat -c %a "$autostart") == 640 ]] || fail "add keeps the file's mode"
cp "$autostart" "$fixture/added"
"${editor[@]}" add "$autostart" "$block"
cmp -s "$autostart" "$fixture/added" || fail "adding again keeps a single, identical block"
printf 'add writes one block and keeps the rest: PASS\n'

"${editor[@]}" remove "$autostart"
cmp -s "$autostart" "$fixture/original" || fail "remove gives the file back byte for byte"
"${editor[@]}" remove "$autostart"
cmp -s "$autostart" "$fixture/original" || fail "removing again changes nothing"
printf 'remove gives the file back byte for byte: PASS\n'

if "${editor[@]}" add "$fixture/missing.lua" "$block" 2>/dev/null; then
  fail "add refuses a missing autostart"
fi
[[ ! -e $fixture/missing.lua ]] || fail "add creates no autostart"
"${editor[@]}" remove "$fixture/missing.lua" || fail "remove accepts a missing autostart"
ln -s "$autostart" "$fixture/linked.lua"
if "${editor[@]}" add "$fixture/linked.lua" "$block" 2>/dev/null; then
  fail "add refuses a symlinked autostart"
fi
printf -- '-- omarchy-ttfx-bootloader:start\nbroken\n' >"$fixture/broken.lua"
cp "$fixture/broken.lua" "$fixture/broken.before"
if "${editor[@]}" add "$fixture/broken.lua" "$block" 2>/dev/null; then
  fail "add refuses an unterminated block"
fi
cmp -s "$fixture/broken.lua" "$fixture/broken.before" || fail "a refused edit leaves the file as it was"
printf 'missing, symlinked and broken files are left alone: PASS\n'

# The block loads in Hyprland's Lua: with the handoff config present it loads
# it and starts the helper on hyprland.start; without it, it does nothing.
if command -v lua >/dev/null; then
  for present in true false; do
    TTFX_PRESENT=$present TTFX_BLOCK="$block" TTFX_FIXTURE="$fixture" lua - <<'LUA' || fail "the block runs in Lua ($present)"
local present = os.getenv("TTFX_PRESENT") == "true"
local loaded, started, handlers = false, nil, {}
local real_open = io.open
io.open = function(path, mode)
  if path == "/usr/share/omarchy/default/hypr/plymouth-handoff.lua" then
    if present then return { close = function() end } end
    return nil
  end
  return real_open(path, mode)
end
dofile = function(path) loaded = path end
hl = {
  on = function(event, handler) handlers[#handlers + 1] = { event, handler } end,
  exec_cmd = function(command) started = command end,
}
local chunk = assert(loadfile(os.getenv("TTFX_BLOCK")))
chunk()
if present then
  assert(loaded == "/usr/share/omarchy/default/hypr/plymouth-handoff.lua")
  assert(#handlers == 1 and handlers[1][1] == "hyprland.start")
  handlers[1][2]()
  assert(started == "/usr/share/omarchy/bin/omarchy-plymouth-handoff")
else
  assert(not loaded and #handlers == 0)
end
LUA
  done
  printf 'the block loads the handoff only when it is installed: PASS\n'
fi
