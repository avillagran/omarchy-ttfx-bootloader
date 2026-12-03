# AGENTS.md

Omarchy TTFX Bootloader: native TTFX animation for Omarchy's Plymouth boot and
LUKS unlock screen, installed on Omarchy 4.5 (x86_64 and aarch64) by a one-liner.

## Layout

- `native/plymouth-ttfx-engine/` — Rust staticlib TTFX engine with C FFI
  (`include/ttfx_plymouth.h`) and determinism tests (`tests/engine.rs`, `tests/ffi.rs`).
  Vendors TTFX 0.5.1 plus a downstream patch in `vendor/`; `UPSTREAM.md` and
  `tests/vendor-provenance.py` record and check the import.
- `native/plymouth-ttfx-plugin/` — Plymouth C plugin (`plugin.c`) plus contract
  and lifecycle tests under `tests/` (run via `tests/run.sh`).
- `bridge/` — the 2026-09 desktop bridge (`ttfx-bg-rs`) for omarchy-audio-background,
  with its own older engine copy in `bridge/ttfx-src/`. The installer no longer
  builds or installs it: that plugin ships its own renderer.
- `bin/` — runtime helpers installed under `/usr/share/omarchy/bin` (Omarchy Menu
  invokes that copy directly), including the boot handoff's
  `omarchy-plymouth-handoff` and `omarchy-plymouth-reap`.
- `native/plymouth-ttfx-continuity/` — Wayland client that keeps the splash's
  last frame on screen until the desktop is ready; installed with its launcher
  under `/usr/lib/omarchy/plymouth/`.
- `scripts/` — real installer/uninstaller used by the one-liner bootstrap;
  `common.sh` holds the managed-file list and hash-guarded restore,
  `menu-extension.py` edits the user's menu extension inside its markers, and
  `hypr-block.py` the handoff block in `~/.config/hypr/autostart.lua`.
- `default/` — pristine copies of system files the installer overrides.
- `tests/` — rootless verification of the installer and Omarchy shell integration.
- `patches/` — candidate patches for upstream review; never applied by the installer.

## Build and install

- `bin/omarchy-plymouth-ttfx-build` builds the engine (cargo, offline,
  `--profile plymouth`) and compiles the plugin with gcc.
- `scripts/install.sh` installs packages, builds the module, activates the
  `omarchy` Plymouth theme, rebuilds UKI/initramfs, verifies the boot image, and
  records the hash of every file it wrote for `scripts/uninstall.sh`.
- One-liner: `curl -fsSL .../main/install.sh | bash`; the root bootstrap pins an
  immutable commit archive and verifies its sha256 before installing. By default
  it installs the prebuilt module pinned in `prebuilt/manifest` (GitHub release
  asset plus sha256); `bash -s -- --build` compiles on the machine instead.
- `scripts/build-prebuilt.sh` builds the release modules for both architectures
  in rootless Arch containers (aarch64 through qemu-user) from a clean commit.

## Test

Run `bash tests/verify.sh` on the target architecture before committing native
changes. The individual checks include:

    bash tests/installer-static.sh
    bash tests/kbd-order-test.sh
    bash tests/menu-extension-test.sh
    bash tests/shell.d/plymouth-effect-switcher-test.sh
    bash tests/shell.d/plymouth-native-install-test.sh
    bash tests/shell.d/plymouth-native-package-test.sh
    native/plymouth-ttfx-plugin/tests/run.sh
    (cd native/plymouth-ttfx-engine && cargo test --locked --offline)
    python3 native/plymouth-ttfx-engine/tests/vendor-provenance.py

## Conventions

- Conventional commit messages; keep build output (`bridge/target/`,
  `native/*/target/`) out of commits.
- The boot contract is deterministic: fps=240, 2x speed,
  `TTFX_PLAYBACK_STEPS_PER_TICK=2U`; all logo drawing goes through
  `ttfx_engine_draw_logo` with loop/one_time modes.
- Menu entries keep `Decrypt` as initial/fallback effect, never expose `Off`,
  and never remove `Random`.

## Never touch

- The archive URL and sha256 pin in root `install.sh`, except when re-pinning to
  a newly pushed, tested commit (download the GitHub archive and verify its
  sha256 first).
- The sha256 values in `prebuilt/manifest`, except when publishing modules built
  by `scripts/build-prebuilt.sh`: download each release asset and verify it
  matches before committing. Never commit the `.so` files themselves.
- `native/plymouth-ttfx-plugin/tests/contract.sh` invariants: no simulation
  advance from `on_draw`; required FFI symbols stay literal.
- `native/` and the runtime helpers in `bin/` are synced from the Omarchy branch
  `feature/ttfx-plymouth-quattro`; change them there first. The deliberate
  difference: `bin/omarchy-plymouth-ttfx-install` here turns Off and corrupt
  selections into Decrypt, and the effect switcher keeps a literal prompt
  because stock Omarchy has no translation key for it, and
  `bin/omarchy-plymouth-effect-list` falls back to `/usr/share/omarchy` when
  `OMARCHY_PATH` is unset (the installer runs it outside a session). Also kept
  here: `bin/omarchy-plymouth-set` and `bin/omarchy-plymouth-playback-set` stay
  at the versions that run on Omarchy 4.5, and the handoff reaches Hyprland
  through a block in the user's autostart and `default/uwsm/env.d/20-omarchy-ttfx-adopt`
  instead of Omarchy's own `autostart.lua` and `10-omarchy`.
- Never write into the user's home as root: menu edits run through `runuser`.
- No credentials, build artifacts, or machine-specific lab files in commits.

## Test safety

- Keep build output and retained fixtures on disk under `${TMPDIR:-/var/tmp}`.
- Do not add recursive fixture cleanup; retain directories for inspection.
- Symlink fixtures must use targets inside their own temporary directory.
- Rootless staging verifies the module without activating it on the host.

## Release and verification workflow

1. **Iterate off `main`:** Never push work-in-progress commits or re-pin root
   `install.sh` / `uninstall.sh` on `main` while still debugging. Develop on a
   feature branch (or local working tree) and sync to test hardware via `rsync`.
2. **Verify locally and on real hardware first:** Run `bash tests/verify.sh`
   (or the installer + plugin tests on target arch) and confirm a real reboot
   (boot + LUKS + handoff to desktop + shutdown/reboot) visually on both
   `aarch64` and `x86_64` before touching `main`.
3. **Keep `prebuilt/manifest` in sync with `native/`:** Whenever `native/`
   changes, build both architectures with `scripts/build-prebuilt.sh`, publish
   the GitHub release assets, download each asset and verify its sha256 in
   `prebuilt/manifest` **before** re-pinning `install.sh` / `uninstall.sh` on
   `main`, so the default `--prebuilt` one-liner never lags behind `scripts/`.
4. **Single final pin on `main`:** Only after steps 1–3 pass, merge/push to
   `main`, download the GitHub archive tarball for that exact commit, verify
   its sha256, and update root `install.sh` and `uninstall.sh` in one commit.
5. **Plymouth ↔ Omarchy 4.6 QML handoff invariants:**
   - `ttfx-plymouth.so` draws `162×20` cells at `cell_height = 10` logical px
     (`826×200` logical px, `y = floor((H - h) * 9 / 20)`). `TtfxLogo` computes
     `cellHeight = floor(width * dpr * 100 / (162 * 51))`; use an `827` logical
     px container (not `826`, which truncates `19.995` to `19` at 2x) in
     `ShutdownCover.qml` and in `startup-cover.qml` whenever
     `/run/omarchy-plymouth-handoff.state` is present.
   - Always import `qs.Commons as Commons` and reference `Commons.Color.*` in
     QML under Qt 6.10+ (`QtQuick` shadows unqualified `Color`).
   - On Omarchy 4.6 (`startup-cover.qml` present), configure `Outro=desktop` so
     Plymouth keeps the drawn progress bar in its retained handoff frame on
     boot and writes its exact drawn fraction to `/run/omarchy-splash-progress`,
     while Plymouth still plays the reverse outro on shutdown/reboot, and do
     not add the Omarchy 4.5 `autostart.lua` handoff.
   - In `startup-cover.qml`, when handing off from Plymouth (`plymouthHandoff`),
     render Plymouth's exact `progress_box.png` / `progress_bar.png` at
     `y = logo.y + logo.height + 43 * u` (`24 + (48 - 10) / 2`). On reveal,
     glide smoothly to `90%` (`barTo90`, `InOutSine`), then finish `90% -> 100%`
     (`160 ms`, `OutQuad`), and hide the bar immediately (`barOpacity = 0`,
     `visible: barShown && barOpacity > 0`) as the reverse TTFX dissolve starts
     over the emerging desktop.
   - **Canonical animation chronology (never regress):**
     - **Boot (Plymouth → Omarchy 4.6 desktop):**
       1. LUKS unlock: TTFX animation (`Decrypt` default, active theme accent/bg
          from `/var/lib/omarchy/login/colors` bundled via `zz-ttfx-kbd-order.conf`).
       2. Password submit: wordmark settles; Plymouth progress bar (`progress_box.png`
          / `progress_bar.png` at `y = logo.y + logo.h + 43`) advances smoothly
          `0% -> ~50%` (capped at `70%`; `on_boot_progress` ignored under
          `Outro=desktop` so systemd never teleports it to `100%`).
       3. Plymouth deactivate (`Outro=desktop`): Plymouth does **not** reverse;
          keeps the settled wordmark + drawn progress bar in the retained frame
          and writes `progress_drawn_fraction` to `/run/omarchy-splash-progress`.
       4. `startup-cover.qml` maps at identical geometry (`827` logical px,
          `y = floor((H - h) * 9 / 20)`) and identical Plymouth progress PNGs;
          eases bar smoothly from Plymouth's fraction toward `90%`.
       5. Desktop ready (`reveal`): bar glides smoothly to `90%`, finishes
          `90% -> 100%` (`160 ms`), hides immediately (`barOpacity = 0`), then
          TTFX plays a single reverse dissolve (`logoPhase = "reverse"`) over
          the emerging desktop wallpaper (`ttfxBackdropFade` `250 ms`).
     - **Shutdown / Reboot (Omarchy 4.6 desktop → Plymouth):**
       1. `ShutdownCover.qml` fades in (`250 ms`) straight to the settled TTFX
          wordmark (`phase: "settled"`, `Commons.Color.*`, `827` logical px at
          `y = floor((H - h) * 9 / 20)` — never flashes stock `"O"` `shutdown.png`
          while `ttfxLoader` is `Null` or `Loading`).
       2. `plymouth-{reboot,poweroff}.service` takes DRM master; `ttfx-plymouth.so`
          holds the identical settled wordmark (`prepare_shutdown_settled`, same
          position/size/theme colors, zero jump).
       3. `become_idle` before poweroff/reboot: Plymouth plays a single reverse
          TTFX dissolve to the plain theme background and powers off/reboots.
