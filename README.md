# KaliPro for Samsung Galaxy A52s 5G (`a52sxq` / `SM-A528B`)

Native **Kali Linux NetHunter Pro + Phosh** running directly on the **Samsung Galaxy A52s 5G** (Snapdragon 778G / SM7325) on top of a custom-patched Linux `5.4.302` kernel (`LineageOS/android_kernel_samsung_sm7325`) with a custom Netfilter kernel module and 1-click privacy/security launchers.

> **Full Step-by-Step Installation Guide (including `systemd 257` downgrade, ext4 fixes, `bwrap` wrapper, Wi-Fi, battery & 1-tap launchers):** [docs/INSTALL.md](./docs/INSTALL.md)
>
> **Prebuilt Boot Images, Kernel Modules & SHA256 Checksums:** [GitHub Release `v1.0-a52sxq`](https://github.com/lintexz/lintexzhunter-a52sxq/releases/tag/v1.0-a52sxq)

## Repository Contents

- `patches/0001-kalipro-a52sxq-kernel.patch` — Kernel patches applied on top of `LineageOS/android_kernel_samsung_sm7325`:
  - **`msm_gem.c` / `msm_drv.h` / `sde_plane.c`:** Switch DRM dumb buffers from uncached `MSM_BO_WC` to `MSM_BO_CACHED` with per-frame `msm_gem_sync_cached()` DMA cache flush (fixes lag: ~6–8 FPS → **~54 FPS** on `DSI-1` 1080×2400 with `phoc` `pixman` + GTK4 `cairo`).
  - **`sde_encoder.c`:** Fix NULL pointer dereference of `sde_enc->crtc` on frame kickoff.
  - **`sec_battery.c`:** Return real remaining capacity in µAh for `POWER_SUPPLY_PROP_CHARGE_NOW` instead of Samsung's `charging_mode` enum (fixes `upower` / Phosh battery percentage).
  - **`hci_sock.c` / `af_bluetooth.c`:** Restore `hci_sock_create()` stub to prevent hard kernel panic (`BUG_ON(!sk)`) when `hciconfig` / NetHunter / Hijacker open `AF_BLUETOOTH` sockets, and return `-EOPNOTSUPP` cleanly in `hci_sock_ioctl()`.
- `configs/kali_pro.fragment` — Kernel config fragment (systemd/udev essentials, AppArmor, SquashFS, nftables, BBR, USB gadget NCM/RNDIS, external USB Wi-Fi pentest drivers, `CONFIG_DRM_FBDEV_EMULATION=n`).
- `modules/kalipro_ctrl/` — Out-of-tree C Netfilter kernel module exposing `/proc/kalipro/{status,tor_only,tor_uid}` (IPv4/IPv6 transparent Tor kill-switch exempting `lo`, USB SSH `172.16.42.0/24`, and `debian-tor`).
- `kalipro_apps/` — Native GTK4/libadwaita hub and CLI/PAM helpers:
  - `kalipro-control` — Mobile control center (built-in `WCN6750` Wi-Fi scanner/connector via `nmcli`, Tor Shield toggle, Location Spoof presets, Duress PIN setup, Panic Wipe button).
  - `kalipro-tor-toggle` — 1-click transparent Tor proxy (`nftables` + `kalipro_ctrl.ko` kill-switch).
  - `kalipro-location-spoof` — GeoClue2 static location + timezone spoofer with presets, randomizer, and restore (`Europe/Prague`).
  - `kalipro-panic-wipe` — Secure shred + `fstrim` + immediate poweroff (with GTK4 confirmation dialog unless `--force`).
  - `kalipro-duress-set` / `kalipro-duress-check` — Salted PBKDF2-HMAC-SHA256 Duress/Fake PIN PAM helper (`decoy` or instant `wipe` mode).
- `build_kernel.sh` — Builds kernel `Image`, DTBs, and modules with LLVM/Clang.
- `build_kalipro_boot.sh` — Packs Header v3 `boot.img` & `vendor_boot.img` with Alpine `switch_root` initramfs and USB NCM SSH rescue fallback.
- `prepare_overlay.sh` — Builds the rootfs overlay (systemd drop-ins, udev rules, Polkit NetworkManager rule, Phosh/Phoc tuning, USB gadget & Wi-Fi services).

## Notes & Safety

- This repo intentionally excludes device backups (`phone_backup/`), compiled binaries, rootfs images, and kernel source trees.
- Always back up `boot`, `vendor_boot`, `dtbo`, `efs`, `sec_efs`, `persist`, and `modemst*` before flashing anything to your device.
- Never flash images built for `SM-A528B` (`a52sxq`) onto other variants.

## License & Attribution

This repository uses **dual licensing** (`MIT` + `GPL-2.0-only`):

| Path | License | Notes |
| --- | --- | --- |
| `kalipro_apps/`, `configs/`, `build_*.sh`, `prepare_overlay.sh` | [`MIT`](./LICENSE) | Original userspace apps, configs, and build scripts |
| `patches/` | [`GPL-2.0-only`](./patches/LICENSE) | Patches derived from [`LineageOS/android_kernel_samsung_sm7325`](https://github.com/LineageOS/android_kernel_samsung_sm7325) (Linux 5.4 + Samsung Electronics open-source kernel) |
| `modules/kalipro_ctrl/` | [`GPL-2.0-only`](./modules/kalipro_ctrl/LICENSE) | Out-of-tree Linux kernel module built against `LineageOS/android_kernel_samsung_sm7325` |

### Upstream Credits

- **Kernel base (required attribution):** [LineageOS/android_kernel_samsung_sm7325](https://github.com/LineageOS/android_kernel_samsung_sm7325) — maintained by the LineageOS contributors, based on the **Linux kernel** and **Samsung Electronics Co., Ltd.** open-source releases (all `GPL-2.0-only`).
- **Rootfs (not included in this repository):** Kali Linux NetHunter Pro (`sc7280`) by Offensive Security / Kali Linux.

### Disclaimer

This is an independent community/hobby project and is **not affiliated with, endorsed by, or sponsored by LineageOS, Samsung Electronics, or Offensive Security / Kali Linux**. All trademarks belong to their respective owners. Software is provided **"AS IS"**, without warranty of any kind — use at your own risk.
