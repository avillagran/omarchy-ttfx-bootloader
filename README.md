# Omarchy TTFX Bootloader

Native TTFX animation for Omarchy's boot and LUKS unlock screen, for Omarchy 4.6 (`omarchy-splash` via `Omarchy.Ttfx`) and Omarchy 4.5 / Apple Silicon (Plymouth) on x86_64 and aarch64, handed to the desktop without a blank frame.

The boot integration pairs Omarchy quattro with the vendored TTFX 0.5.1 engine, matching each Omarchy theme's background and five-band accent wordmark across dark and light themes.

### Omarchy 4.6 (`omarchy-splash`): themed boot to desktop

Each preview shows the themed `decrypt` unlock animation, a wrong-password red glitch + shake, the password unlock, and the transparent reverse outro dissolving directly into the desktop intro across four Omarchy themes (dark and light):

| Matte Black ([1080p video](https://github.com/avillagran/omarchy-ttfx-bootloader/releases/download/plymouth-ttfx-26.134.222-r3/omarchy-ttfx-splash-matte-black.mp4)) | Catppuccin ([1080p video](https://github.com/avillagran/omarchy-ttfx-bootloader/releases/download/plymouth-ttfx-26.134.222-r3/omarchy-ttfx-splash-catppuccin.mp4)) |
|---|---|
| ![Matte Black theme with TTFX decrypt unlock and desktop handoff](docs/screenshots/splash-matte-black.gif) | ![Catppuccin theme with TTFX decrypt unlock and desktop handoff](docs/screenshots/splash-catppuccin.gif) |
| **Ethereal** ([1080p video](https://github.com/avillagran/omarchy-ttfx-bootloader/releases/download/plymouth-ttfx-26.134.222-r3/omarchy-ttfx-splash-ethereal.mp4)) | **Rosé Pine** ([1080p video](https://github.com/avillagran/omarchy-ttfx-bootloader/releases/download/plymouth-ttfx-26.134.222-r3/omarchy-ttfx-splash-rose-pine.mp4)) |
| ![Ethereal theme with TTFX decrypt unlock and desktop handoff](docs/screenshots/splash-ethereal.gif) | ![Rosé Pine light theme with TTFX decrypt unlock and desktop handoff](docs/screenshots/splash-rose-pine.gif) |

#### Theme screenshots

| Matte Black | Catppuccin |
|---|---|
| ![Matte Black LUKS unlock screen with orange five-band TTFX wordmark](docs/screenshots/splash-matte-black.png) | ![Catppuccin LUKS unlock screen with blue five-band TTFX wordmark](docs/screenshots/splash-catppuccin.png) |
| **Ethereal** | **Rosé Pine** |
| ![Ethereal LUKS unlock screen with violet five-band TTFX wordmark](docs/screenshots/splash-ethereal.png) | ![Rosé Pine light LUKS unlock screen with teal five-band TTFX wordmark](docs/screenshots/splash-rose-pine.png) |

### Omarchy 4.5 / Plymouth preview

![Boot preview: Limine, the TTFX Decrypt unlock screen, a wrong password, the unlock and the reverse outro](docs/screenshots/boot.gif)

[Full boot video](https://github.com/avillagran/omarchy-ttfx-bootloader/releases/download/plymouth-ttfx-26.134.222-r2/omarchy-ttfx-boot-qemu.mp4) (Omarchy 4.5 in QEMU, wrong password included).

### On real hardware: from the firmware to the desktop

A MacBook Pro 16" M2 Pro on Omarchy 4.6, filmed with a phone: m1n1's mark, the Decrypt unlock screen, the password, the reverse outro and the desktop. [Full video](https://github.com/avillagran/omarchy-ttfx-bootloader/releases/download/plymouth-ttfx-26.134.222-r3/omarchy-ttfx-boot-m2.mp4).

![Encrypted boot of an M2 MacBook Pro from the firmware mark to the desktop](docs/screenshots/m2-boot.gif)

The handoff, frame by frame: the logo plays backwards to the plain background and the desktop fades in from it. No black or blank frame, no console and no cursor in between.

![The reverse outro ends on the plain background and the desktop fades in from it](docs/screenshots/m2-handoff-strip.jpg)

| Firmware hold (m1n1's mark) | Decrypt while the password is asked |
|---|---|
| ![Static mark where m1n1 drew its logo](docs/screenshots/m2-firmware-hold.jpg) | ![Decrypt animation with the LUKS prompt](docs/screenshots/m2-decrypt.jpg) |
| **Password typed** | **Unlocked** |
| ![Password bullets under the resolving logo](docs/screenshots/m2-password.jpg) | ![Logo resolved after unlock](docs/screenshots/m2-unlocked.jpg) |
| **Reverse outro** | **Desktop** |
| ![The logo dissolving back into the background](docs/screenshots/m2-outro.jpg) | ![The desktop right after the handoff](docs/screenshots/m2-desktop.jpg) |

### In QEMU

| Limine during its timeout | Limine menu after a key press |
|---|---|
| ![Limine quiet timeout with the Omarchy mark and the boot options hint](docs/screenshots/limine-timeout.png) | ![Limine menu with the mark above the entries](docs/screenshots/limine-menu.png) |
| **Unlock prompt (Decrypt)** | **Wrong password** |
| ![Decrypt animation with the LUKS prompt](docs/screenshots/boot-decrypt.png) | ![Wrong password reaction](docs/screenshots/boot-wrong-password.png) |
| **Unlocked** | **Reverse outro into the desktop background** |
| ![Logo resolved after unlock](docs/screenshots/boot-unlock.png) | ![Reverse outro](docs/screenshots/boot-outro.png) |

The two Limine screens need a Limine built with [`patches/limine-quiet-wallpaper.patch`](patches/limine-quiet-wallpaper.patch); a stock Limine shows nothing during the timeout and the themed menu after a key press.

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/avillagran/omarchy-ttfx-bootloader/main/install.sh | bash
```

By default the installer uses a prebuilt module, so the machine needs no compiler. To compile the module on the machine instead:

```bash
curl -fsSL https://raw.githubusercontent.com/avillagran/omarchy-ttfx-bootloader/main/install.sh | bash -s -- --build
```

The installer downloads a pinned source archive and checks its sha256, then detects whether the host uses Omarchy 4.6's `omarchy-splash` or Plymouth:

- **On Omarchy 4.6 (`omarchy-splash`):** installs `qt6-declarative`, `cmake`, `base-devel`, `python` (and Rust if not present), builds the `Omarchy.Ttfx` Qt Quick module (`/usr/lib/qt6/qml/Omarchy/Ttfx`) from vendored TTFX 0.5.1, installs the themed QML splash & startup cover files and initcpio hook, writes `/etc/omarchy/boot-splash-ttfx.conf` (defaulting to `decrypt`), rebuilds the boot splash image, and adds `Menu → Appearance → Bootloader → Effect`.
- **On Omarchy 4.5 / Apple Silicon (Plymouth):** installs `plymouth`, `pkgconf`, `python`, `file` and `binutils` (`--build` also needs `base-devel`, `wayland`, `wayland-protocols` and Rust), downloads the pinned prebuilt module and continuity client (or compiles them with `--build`), activates the `omarchy` theme, rebuilds the UKI/initramfs and verifies the image, and themes Limine or GRUB with the matching Omarchy mark.

When the splash ends, the logo animation plays backwards until only the background is left. On Apple Silicon a static mark covers the seconds before the native display driver takes over, placed where m1n1 draws its logo.

Omarchy boots Limine with `quiet: yes`, which draws nothing during its one-second timeout. The installer adds `quiet_wallpaper` to `/boot/limine.conf`; a Limine built with [`patches/limine-quiet-wallpaper.patch`](patches/limine-quiet-wallpaper.patch) then shows the mark and "Press any key for boot options" during the timeout, and raises the mark above the entries when the menu opens. A stock Limine ignores the key. The patched package is proposed to Omarchy in omacom/omarchy-pkgs.

The prebuilt modules target exactly the Plymouth ABI the build supports (`26.134.222`, the same on Arch x86_64 and Arch Linux ARM). On any other Plymouth version the default mode stops before changing anything and asks for `--build`.

The native installer verifies only the boot images it rebuilds: owned Omarchy UKIs or the images named by mkinitcpio presets. Other distributions and hand-saved images are left untouched.

It also adds these entries under `Menu → Appearance → Bootloader`:

- `Input Only`: the default. Plays once, speeds up when the password is submitted, and holds the final frame until the desktop appears.
- `Full Animated`: loops continuously from boot until the desktop appears.
- `Effect`: picks any supported TTFX effect and keeps it. `Decrypt` is the initial and fallback effect; `Off` is not offered.

The animation runs at 2×. Your effect and playback choices survive reinstalls and theme branding changes. The installer includes the quattro branding helper and backs up the command it replaces.

The menu entries go into your `~/.config/omarchy/extensions/omarchy-menu.jsonc` as a block between `// omarchy-ttfx-bootloader:start` and `:end` markers. The installer edits the file as your user, only inside those markers, and changes nothing if the result would not parse.

The runtime helpers are installed in `/usr/share/omarchy/bin`, `/usr/local/bin` and `/usr/bin`.

### Handoff to the desktop

The splash's last frame stays on screen until the desktop is ready, with no blank frame, console or cursor in between:

- **Plymouth only deactivates** when the login starts, as GDM does: it stops drawing but keeps the display open, so its last frame stays scanned out and the kernel never restores the console over it. `omarchy-plymouth-reap` quits Plymouth as soon as the compositor has drawn its own frame (20 seconds at most).
- **A continuity client** (`/usr/lib/omarchy/plymouth/omarchy-plymouth-continuity`) shows that frame as an overlay from Hyprland's first frame until the wallpaper intro plays, then fades out. Hyprland starts it from a block in your `~/.config/hypr/autostart.lua` between `-- omarchy-ttfx-bootloader:start` and `:end` markers, edited as your user like the menu block. `/usr/share/omarchy/default/hypr/plymouth-handoff.lua` holds its layer rules.
- **Hyprland adopts the frame.** With Omarchy's aquamarine (0.16.0-1.2 or later) and Hyprland (0.57.2-9 or later), `/usr/share/uwsm/env.d/20-omarchy-ttfx-adopt` lets Hyprland take over the lit display without a mode set, only for the first session of each boot. Older builds skip this and show one short black frame when Hyprland starts.

The client and module come prebuilt for both architectures, pinned by sha256 like the module. The renderer of the `omarchy-audio-background` plugin is its own and is not touched.

An `omarchy-settings` update may put the stock Plymouth theme back. Run the installer again afterwards. A failed install or reinstall restores its pre-attempt snapshot; publication is serialized with effect and branding commands through the shared Plymouth lock. Pre-attempt snapshots are retained under `/var/tmp` for inspection.

Reboot after installation to check the full boot path.

## Uninstall

```bash
curl -fsSL https://raw.githubusercontent.com/avillagran/omarchy-ttfx-bootloader/main/uninstall.sh | bash
```

Uninstall restores the original of each file only if the file is still exactly what the install wrote. A file that changed since then stays as it is and is listed at the end, for example one that an `omarchy-settings` update replaced.

It also:

- removes the menu block and the Hyprland autostart block;
- restores the previous Plymouth theme;
- rebuilds the boot images.

An install made by the 2026-09 installer must be upgraded by running the current installer once before it can be uninstalled.

## Prebuilt modules

`scripts/build-prebuilt.sh` builds both release modules and continuity clients from a clean commit inside rootless Arch containers. aarch64 runs under qemu-user, so the host needs `qemu-user-static` binfmt. The script prints each module's sha256 and records the toolchain versions in `build-info.txt`. Publish the modules as assets of a GitHub release, write that release URL and the sha256 values into `prebuilt/manifest`, and re-pin the one-liner to the commit that carries the manifest.

## Local verification

```bash
bash tests/verify.sh
```

Run this on the target architecture with Rust (including Clippy), GCC, Python 3,
Node.js, strace, and the matching Plymouth development libraries installed.
The checks include an isolated offline build, C ABI isolation tracing, sanitized
plugin tests, and a real module build staged into a temporary directory. They
run without root and leave fixtures under `${TMPDIR:-/var/tmp}` for inspection.
They do not activate the staged theme or rebuild the machine's boot images.

TTFX 0.4.0 introduced an assembly engine; upstream removed it in 0.5.0. This
integration pins 0.5.1. Plymouth uses the original engine's structured cell API;
upstream's optimized `fx` terminal runner is not used by the boot animation.
See [the upstream releases](https://github.com/omacom/ttfx/releases) and
[the integration details](native/plymouth-ttfx-engine/UPSTREAM.md).


`native/` and the runtime helpers in `bin/` come from the Omarchy branch `feature/ttfx-plymouth-quattro`. `native/plymouth-ttfx-engine/UPSTREAM.md` records the TTFX import and its downstream patch.
