# KaliPro for Samsung Galaxy A52s 5G (`a52sxq` / `SM-A528B`)

Native **Kali Linux NetHunter Pro + Phosh** running directly on the **Samsung Galaxy A52s 5G** (Snapdragon 778G / SM7325) on top of a custom-patched Linux `5.4.302` kernel (`LineageOS/android_kernel_samsung_sm7325`) with a custom Netfilter kernel module and 1-click privacy/security launchers.

> **Prebuilt Boot Images, Kernel Modules & SHA256 Checksums:** [GitHub Release `v1.0-a52sxq`](https://github.com/lintexz/lintexzhunter-a52sxq/releases/tag/v1.0-a52sxq)
>
> **Standalone Install Doc:** [docs/INSTALL.md](./docs/INSTALL.md)

---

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
  - `kalipro-duress-set` / `kalipro-duress-check` / `kalipro-duress-pam` — Salted PBKDF2-HMAC-SHA256 Duress/Fake PIN PAM helper (`decoy` or instant `wipe` mode).
  - `kalipro-launch-nethunter` / `kalipro-launch-hijacker` — 1-tap root Wayland launchers.
- `build_kernel.sh` — Builds kernel `Image`, DTBs, and modules with LLVM/Clang.
- `build_kalipro_boot.sh` — Packs Header v3 `boot.img` & `vendor_boot.img` with Alpine `switch_root` initramfs and USB NCM SSH rescue fallback.
- `prepare_overlay.sh` — Builds the base rootfs overlay (systemd units, USB gadget & Wi-Fi services).

---

## Complete Installation Guide

> **WARNING — READ FIRST**
> - This **completely wipes Android and all data on `userdata` (`/dev/sda34`)**.
> - Only tested on **`SM-A528B` (`a52sxq`)**. Do **not** flash these images on other devices or variants.
> - **Always back up** your unique device partitions before modifying anything. You do this strictly at your own risk.

---

## Release Files (`v1.0-a52sxq`)

Download from [GitHub Releases](https://github.com/lintexz/lintexzhunter-a52sxq/releases/tag/v1.0-a52sxq):

| File | Description |
| --- | --- |
| `boot.img` | Custom Header v3 kernel (`5.4.302-KaliPro-a52sxq+ #5`) + Alpine `switch_root` initramfs with USB NCM SSH rescue shell |
| `vendor_boot.img` | Matching Header v3 `vendor_boot` with DTB & cmdline (`console=null msm_drm.fbdev=0`) |
| `kalipro-modules-5.4.302.tar.gz` | All stripped kernel modules (internal `WCN6750` `wlan.ko`, `stm_ts.ko`, USB Wi-Fi pentest drivers, and `extra/kalipro_ctrl.ko`) |
| `kalipro_ctrl.ko` | Standalone copy of our custom Netfilter Tor kill-switch kernel module |
| `kalipro-apps.tar.gz` | Source snapshot: `kalipro_apps/`, `configs/`, `patches/`, `modules/`, build & overlay scripts |
| `SHA256SUMS.txt` | Checksums to verify every download |

Verify checksums first:

```bash
sha256sum -c SHA256SUMS.txt
```

---

## Partition Layout (`SM-A528B` / `a52sxq`)

| Label | Block Device | Purpose |
| --- | --- | --- |
| `modemst1` / `modemst2` | `/dev/sda1`, `/dev/sda2` | Modem EFS — **BACKUP, DO NOT MODIFY** |
| `persist` | `/dev/sda5` | Calibration data — **BACKUP, DO NOT MODIFY** |
| `efs` / `sec_efs` | `/dev/sda6`, `/dev/sda9` | IMEI / Samsung EFS — **BACKUP, DO NOT MODIFY** |
| `param` | `/dev/sda7` | Boot mode flag (Recovery sets byte 0 to `0x02`) |
| `boot` | `/dev/sda19` | Kernel + initramfs (**flash `boot.img` here**) |
| `recovery` | `/dev/sda20` | Recovery (TWRP / LineageOS Recovery) — keep intact! |
| `vendor_boot` | `/dev/sda21` | DTB + cmdline (**flash `vendor_boot.img` here**) |
| `dtbo` | `/dev/sda22` | Device Tree Overlay — **BACKUP, keep stock/LOS** |
| `apnhlos` | `/dev/sda23` | Signed vendor firmware (mounted read-only at `/vendor/firmware_mnt`) |
| `vbmeta` | `/dev/sde19` | Verified boot metadata (must be disabled for custom images) |
| `userdata` | `/dev/sda34` | **Kali NetHunter Pro ext4 rootfs** (auto-expands to full ~105 GB) |

---

## Prerequisites

1. **Unlocked bootloader** on Samsung Galaxy A52s 5G (`SM-A528B`).
2. **Custom Recovery with ADB root shell** installed (e.g. LineageOS Recovery or TWRP) and `vbmeta` disabled.
3. **Linux PC** with `adb`, `e2fsprogs` (`e2fsck`, `tune2fs`), `tar`, `ssh`, and `scp` (`heimdall` optional).
4. **Official Kali NetHunter Pro `2026.4` (`sc7280`)** rootfs archive (`kali-nethunterpro-2026.4-sc7280.tar.gz` — do **not** use the FP5/Otter `boot-*.img` inside it).

---

## Step 0: Back Up Critical Partitions & Extract Your Vendor Firmware

Boot into **Recovery** with ADB enabled. Pull backups of every critical partition to your PC (store safely offline, **never publish them!**):

```bash
mkdir -p phone_backup
for p in modemst1 modemst2 persist efs sec_efs param boot recovery vendor_boot dtbo; do
  adb shell "cat /dev/disk/by-partlabel/${p}" > "phone_backup/${p}.img"
done
```

Also extract proprietary Wi-Fi / SoC firmware **from your own phone's stock `/vendor/firmware`** (we do not redistribute Samsung/Qualcomm firmware):

```bash
# Inside Recovery ADB shell, mount your existing vendor partition read-only (adjust path if super/logical):
# e.g., mount -o ro /dev/block/mapper/vendor /vendor
adb shell "tar -C /vendor/firmware -cf - ." > phone_backup/stock_vendor_fw.tar
```

> **Note:** On `a52sxq`, `/vendor/firmware` provides the `WCN6750` Wi-Fi calibration/firmware files (`bdwlan*`, `wlanmdsp*`, etc.), while `/dev/sda23` (`apnhlos`) provides the signed Qualcomm images mounted at `/vendor/firmware_mnt`.

---

## Step 1: Prepare & Flash Official Kali NetHunter Pro Rootfs

Extract the official `sc7280` rootfs image and **strip two ext4 features that Linux 5.4 does not support** (`orphan_file`, `metadata_csum_seed`):

```bash
tar -xzf kali-nethunterpro-2026.4-sc7280.tar.gz
cp kali-nethunterpro-last_snapshot-sc7280-phosh-arm64.rootfs.img rootfs_raw.img

# If the image is Android sparse format, convert it first with simg2img:
# simg2img input.img rootfs_raw.img

e2fsck -f -y rootfs_raw.img
tune2fs -O ^orphan_file,^metadata_csum_seed rootfs_raw.img
e2fsck -f -y rootfs_raw.img
```

Flash `rootfs_raw.img` straight onto `userdata` (`/dev/sda34`) from Recovery:

```bash
# Make sure userdata is unmounted first
adb shell "umount /data 2>/dev/null || true; umount /mnt/kali 2>/dev/null || true"
adb push rootfs_raw.img /dev/block/by-name/userdata
# Or stream directly with dd over adb:
# dd if=rootfs_raw.img bs=4M | adb exec-in "dd of=/dev/sda34 bs=4M conv=fsync"
```

Mount the new rootfs inside Recovery at `/mnt/kali`:

```bash
adb shell "mkdir -p /mnt/kali && mount -t ext4 -o rw /dev/sda34 /mnt/kali"
# Verify rootfs ext4 UUID (save this for /etc/fstab!)
adb shell "blkid /dev/sda34"
```

---

## Step 2: Downgrade `systemd` / `udev` (`262.x` → Debian Trixie `257.13-1~deb13u1`)

> **Why this is mandatory:** Official Kali NetHunter Pro `2026.4` ships `systemd 262.2-1`, which requires Linux **5.8+** (`STATX_MNT_ID`). On our Linux `5.4` kernel, PID 1 freezes immediately with:
> `Failed to determine whether /proc is a mount point: Protocol driver not attached`
>
> Debian Trixie's **`systemd 257.13-1~deb13u1`** officially supports Linux `5.4` and boots cleanly.

### 2.1 Download the 14 `arm64` `.deb` packages on your PC

Download these exact packages from Debian Trixie (`http://deb.debian.org/debian/pool/main/s/systemd/`, or `https://snapshot.debian.org/` if moved):

1. `libnss-myhostname_257.13-1~deb13u1_arm64.deb`
2. `libnss-systemd_257.13-1~deb13u1_arm64.deb`
3. `libpam-systemd_257.13-1~deb13u1_arm64.deb`
4. `libsystemd0_257.13-1~deb13u1_arm64.deb`
5. `libsystemd-shared_257.13-1~deb13u1_arm64.deb`
6. `libudev1_257.13-1~deb13u1_arm64.deb`
7. `systemd_257.13-1~deb13u1_arm64.deb`
8. `systemd-cryptsetup_257.13-1~deb13u1_arm64.deb`
9. `systemd-repart_257.13-1~deb13u1_arm64.deb`
10. `systemd-resolved_257.13-1~deb13u1_arm64.deb`
11. `systemd-sysv_257.13-1~deb13u1_arm64.deb`
12. `systemd-timesyncd_257.13-1~deb13u1_arm64.deb`
13. `systemd-userdbd_257.13-1~deb13u1_arm64.deb`
14. `udev_257.13-1~deb13u1_arm64.deb`

Also grab **`upower_1.91.5-1+b1_arm64.deb`** from the Kali `arm64` repo (not preinstalled in the Kali image — required for battery percentage in Phosh).

### 2.2 Push, downgrade, remove `systemd-tpm`, pin & hold

Push the `.deb` folder into `/mnt/kali/tmp/sd257/` (and `upower` into `/mnt/kali/tmp/kali_debs/`):

```bash
adb shell "mkdir -p /mnt/kali/tmp/sd257 /mnt/kali/tmp/kali_debs"
adb push sd257/*.deb /mnt/kali/tmp/sd257/
adb push upower_1.91.5-1+b1_arm64.deb /mnt/kali/tmp/kali_debs/
```

Enter a bind-mounted chroot inside Recovery (or install later once booted into Rescue SSH if `chroot` works natively on arm64):

```bash
adb shell '
for d in proc sys dev run; do mount --bind /$d /mnt/kali/$d; done
chroot /mnt/kali /bin/bash -e -c "
  # Remove systemd-tpm if present (not in 257.13)
  dpkg --purge --force-depends systemd-tpm 2>/dev/null || true

  # Force downgrade all 14 systemd/udev packages to 257.13-1~deb13u1
  dpkg --force-downgrade --force-depends -i /tmp/sd257/*.deb

  # Install upower for battery reporting
  dpkg -i /tmp/kali_debs/upower_1.91.5-1+b1_arm64.deb || true
  apt-get -o Dpkg::Options::=--force-confold -f install -y 2>/dev/null || true

  # Hold all 14 packages so apt upgrade never pulls 262.x back!
  apt-mark hold \
    libnss-myhostname libnss-systemd libpam-systemd \
    libsystemd-shared libsystemd0 libudev1 \
    systemd systemd-cryptsetup systemd-repart systemd-resolved \
    systemd-sysv systemd-timesyncd systemd-userdbd udev

  # Clean up temp debs
  rm -rf /tmp/sd257 /tmp/kali_debs
"
'
```

Create `/mnt/kali/etc/apt/preferences.d/99-kalipro-systemd` so APT permanently pins `systemd` to `257.*`:

```ini
Package: systemd systemd-* libsystemd0 libsystemd-shared libpam-systemd libnss-systemd libnss-myhostname libudev1 udev
Pin: version 257.*
Pin-Priority: 1001
```

> **Tip:** Never run `apt full-upgrade` without checking that all 14 `systemd` packages stay at `257.13-1~deb13u1`.

---

## Step 3: Install Kernel Modules & Your Vendor Firmware

Always use **`--no-same-owner`** when extracting tarballs onto the rootfs so `/` and `/etc` keep `root:root` ownership!

```bash
# 1. Push and extract our stripped kernel modules (includes wlan.ko, stm_ts.ko, USB Wi-Fi drivers, kalipro_ctrl.ko)
adb push kalipro-modules-5.4.302.tar.gz /mnt/kali/tmp/
adb shell "tar --no-same-owner -C /mnt/kali/lib/modules -xzf /mnt/kali/tmp/kalipro-modules-5.4.302.tar.gz && rm /mnt/kali/tmp/kalipro-modules-5.4.302.tar.gz"

# Auto-load our custom Tor kill-switch module at boot
adb shell "echo kalipro_ctrl > /mnt/kali/etc/modules-load.d/kalipro.conf"

# 2. Push and extract YOUR OWN stock vendor firmware
adb push phone_backup/stock_vendor_fw.tar /mnt/kali/tmp/
adb shell "
  mkdir -p /mnt/kali/lib/firmware /mnt/kali/vendor/firmware /mnt/kali/vendor/firmware_mnt
  tar --no-same-owner -C /mnt/kali/lib/firmware -xf /mnt/kali/tmp/stock_vendor_fw.tar
  tar --no-same-owner -C /mnt/kali/vendor/firmware -xf /mnt/kali/tmp/stock_vendor_fw.tar
  rm /mnt/kali/tmp/stock_vendor_fw.tar

  # Remove conflicting yupik_ipa_fws.* so the kernel loads the matching signed copy from /vendor/firmware_mnt/image/
  rm -f /mnt/kali/lib/firmware/yupik_ipa_fws.* /mnt/kali/vendor/firmware/yupik_ipa_fws.*
"
```

Configure `/mnt/kali/etc/fstab` (replace `<YOUR-USERDATA-UUID>` with the UUID printed by `blkid /dev/sda34`):

```fstab
UUID=<YOUR-USERDATA-UUID>	/	ext4	defaults,x-systemd.growfs	0	1
/dev/sda23	/vendor/firmware_mnt	vfat	ro,nofail,umask=0022	0	0
```

---

## Step 4: Essential Linux 5.4, Phosh, Wi-Fi & Performance Fixes

### 4.1 Fix `/etc/shadow` permissions (Phosh lockscreen PIN `1234`)

```bash
adb shell "
  chown root:shadow /mnt/kali/etc/shadow
  chmod 0640 /mnt/kali/etc/shadow
  echo 'root:kali' | chroot /mnt/kali chpasswd
"
```

### 4.2 Fix `dbus.service` early-boot race (`/dev/null: Permission denied`)

Create `/mnt/kali/etc/systemd/system/dbus.service.d/99-kalipro.conf`:

```ini
[Unit]
After=systemd-udevd.service systemd-tmpfiles-setup-dev.service

[Service]
ExecStartPre=+/bin/chmod 666 /dev/null
```

### 4.3 `bwrap` compatibility wrapper for `glycin-loaders` (SVG icons for Phosh, NetHunter & Hijacker)

`bubblewrap 0.13` calls `open_tree()`, which does not exist in Linux `5.4`. Without this wrapper, SVG icons fail to load and `NetHunter` / `Hijacker` (running as `root`) cannot render properly.

```bash
chroot /mnt/kali /bin/sh -e -c '
  dpkg-divert --add --rename --divert /usr/bin/bwrap.distrib /usr/bin/bwrap
  cat > /usr/bin/bwrap << "EOF"
#!/bin/sh
# Linux 5.4 compatibility pass-through for glycin loaders (bwrap 0.13 requires open_tree)
while [ $# -gt 0 ]; do
    case "$1" in
        --unshare-all|--die-with-parent|--clearenv|--new-session|--share-net|--unshare-user|--unshare-ipc|--unshare-pid|--unshare-net|--unshare-uts|--unshare-cgroup)
            shift ;;
        --chdir|--dev|--proc|--tmpfs|--seccomp|--dir|--remount-ro|--hostname|--uid|--gid|--info-fd|--json-status-fd|--sync-fd|--block-fd|--userns-block-fd|--unsetenv)
            shift 2 ;;
        --ro-bind|--ro-bind-try|--bind|--bind-try|--dev-bind|--dev-bind-try|--symlink|--setenv|--chmod|--file|--bind-data|--ro-bind-data)
            shift 3 ;;
        --)
            shift; break ;;
        -*)
            shift ;;
        *)
            break ;;
    esac
done
exec "$@"
EOF
  chmod 755 /usr/bin/bwrap
'
```

*(Note: Do **not** set `user.max_user_namespaces=0` — it breaks `upower.service` (`217/USER` due to `PrivateUsers=yes`).)*

### 4.4 Smoothness & Display Config (54 FPS with Kernel `#5` `MSM_BO_CACHED`)

Create `/mnt/kali/etc/systemd/system/phosh.service.d/a52sxq.conf`:

```ini
[Service]
Environment=WLR_RENDERER=pixman
Environment=WLR_RENDERER_ALLOW_SOFTWARE=1
Environment=LIBGL_ALWAYS_SOFTWARE=1
Environment=LP_NUM_THREADS=6
Environment=WLR_BACKENDS=drm,libinput
Environment=WLR_NO_HARDWARE_CURSORS=1
Environment=WLR_RENDER_NO_EXPLICIT_SYNC=1
Environment=PHOC_DEBUG=disable-animations
Environment=GSK_RENDERER=cairo
Environment=GLYCIN_DISABLE_SANDBOX=1
Environment=GLYCIN_DISABLE_SANDBOXWARNING=1
TimeoutStopSec=3s
ExecStartPre=+/usr/local/sbin/kalipro-backlight.sh
```

Create `/mnt/kali/etc/phosh/phoc.ini`:

```ini
[core]
xwayland = false

[output:DSI-1]
scale = 3

[output:Virtual-1]
enable = false
```

Create `/mnt/kali/etc/udev/rules.d/99-kalipro.rules` (sets `kgsl-3d0` permissions and ignores noisy `sec_touchproximity` input device):

```udev
KERNEL=="kgsl-3d0", GROUP="render", MODE="0660"
ACTION=="add|change", SUBSYSTEM=="input", ATTRS{name}=="sec_touchproximity", ENV{LIBINPUT_IGNORE_DEVICE}="1"
```

Disable GNOME animations for user `kali` and fix the missing Kali GTK4 headerbar theme asset symlink:

```bash
chroot /mnt/kali /bin/sh -c '
  ln -s ../gtk-3.0/assets /usr/share/themes/adw-gtk3-dark/gtk-4.0/assets 2>/dev/null || true
  su - kali -c "gsettings set org.gnome.desktop.interface enable-animations false" 2>/dev/null || true
'
```

### 4.5 Mask Broken / Unsupported Foreign Units

```bash
chroot /mnt/kali systemctl mask \
  droid-juicer.service \
  run-rpc_pipefs.mount \
  serial-getty@hvc0.service \
  rmtfs.service \
  pd-mapper.service \
  tqftpserv.service \
  qrtr-ns.service \
  console-setup.service \
  ModemManager.service \
  fwupd.service
```

Enable `upower.service`, `phosh.service`, and `ssh.service`:

```bash
chroot /mnt/kali systemctl enable upower.service phosh.service ssh.service
```

---

## Step 5: USB NCM SSH, Internal `WCN6750` Wi-Fi & PolicyKit

You can generate the base overlay scripts on your PC using `prepare_overlay.sh` from `kalipro-apps.tar.gz`, extract them with `tar --no-same-owner -C /mnt/kali -xzf /tmp/kalipro_overlay.tar.gz`, **and make sure the following files are in place** (overwriting `a52sxq.conf` and `phoc.ini` with the tuned versions from Step 4.4!):

- **`/etc/NetworkManager/conf.d/99-kalipro-unmanaged.conf`** (keeps USB SSH `172.16.42.1` untouched by NM):
  ```ini
  [keyfile]
  unmanaged-devices=interface-name:usb0;interface-name:ncm0;interface-name:rndis0;interface-name:p2p0;interface-name:swlan0;interface-name:wifi-aware0;interface-name:rmnet_ipa0
  ```
- **`/etc/NetworkManager/conf.d/99-kalipro-wifi.conf`**:
  ```ini
  [connection]
  wifi.powersave = 2

  [device]
  wifi.scan-rand-mac-address = no
  ```
- **`/etc/polkit-1/rules.d/50-kalipro-networkmanager.rules`** (lets user `kali` control Wi-Fi without `auth` denials):
  ```javascript
  polkit.addRule(function(action, subject) {
      if (action.id.indexOf("org.freedesktop.NetworkManager.") === 0 &&
          (subject.user === "kali" || subject.isInGroup("netdev") || subject.isInGroup("sudo"))) {
          return polkit.Result.YES;
      }
  });
  ```
- **`/etc/ssh/sshd_config.d/99-kalipro.conf`**:
  ```ini
  PermitRootLogin yes
  PasswordAuthentication yes
  ```
- **`/etc/geoclue/conf.d/99-kalipro.conf`** (prevents 90s hang waiting for masked ModemManager):
  ```ini
  [3g]
  enable=false

  [cdma]
  enable=false

  [modem-gps]
  enable=false

  [static-source]
  enable=true
  ```

---

## Step 6: Install `kalipro_apps/`, 1-Tap Launchers & Duress PIN

Extract `kalipro-apps.tar.gz` and install the apps:

```bash
tar -xzf kalipro-apps.tar.gz
install -m 755 kalipro_apps/kalipro-control /mnt/kali/usr/local/bin/
for f in kalipro-tor-toggle kalipro-location-spoof kalipro-panic-wipe \
         kalipro-duress-set kalipro-duress-check kalipro-duress-pam \
         kalipro-launch-nethunter kalipro-launch-hijacker; do
  install -m 755 "kalipro_apps/${f}" /mnt/kali/usr/local/sbin/
done
```

### `/mnt/kali/etc/sudoers.d/kalipro` (`chmod 0440`)

```sudoers
kali ALL=(root) NOPASSWD: /usr/local/sbin/kalipro-tor-toggle, /usr/local/sbin/kalipro-location-spoof, /usr/local/sbin/kalipro-panic-wipe, /usr/local/sbin/kalipro-duress-set, /usr/local/sbin/kalipro-duress-check, /usr/local/sbin/kalipro-launch-nethunter, /usr/local/sbin/kalipro-launch-hijacker
```

### Duress / Fake PIN PAM Hook

Add this as the **first line** of `/mnt/kali/etc/pam.d/common-auth`:

```pam
auth	optional			pam_exec.so quiet expose_authtok /usr/local/sbin/kalipro-duress-pam
```

### 1-Tap Desktop Entries (`/mnt/kali/usr/share/applications/`)

- **`nethunter.desktop`**:
  ```ini
  [Desktop Entry]
  Name=NetHunter
  Comment=NetHunter for Linux
  Exec=sudo -n /usr/local/sbin/kalipro-launch-nethunter
  Icon=in.fossfrog.nethunter
  Terminal=false
  Type=Application
  Categories=06-wireless-attacks;
  X-Purism-FormFactor=Workstation;Mobile;
  StartupWMClass=nethunter.py
  ```
- **`hijacker.desktop`**:
  ```ini
  [Desktop Entry]
  Name=Hijacker
  Comment=A Clone of Android Hijacker for Linux Phones
  Exec=sudo -n /usr/local/sbin/kalipro-launch-hijacker
  Icon=in.fossfrog.hijacker
  Terminal=false
  Type=Application
  Categories=06-wireless-attacks;
  X-Purism-FormFactor=Workstation;Mobile;
  StartupWMClass=hijacker.py
  ```
- **`kalipro-control.desktop`**:
  ```ini
  [Desktop Entry]
  Type=Application
  Name=KaliPro Control
  Comment=Tor, Lokace, Falešný PIN a Panic Wipe
  Exec=/usr/local/bin/kalipro-control
  Icon=security-high
  Terminal=false
  Categories=System;Security;
  X-Purism-FormFactor=Workstation;Mobile;
  StartupWMClass=org.kalipro.control
  ```
- Add matching entries for `kalipro-tor.desktop` (`Exec=sudo -n /usr/local/sbin/kalipro-tor-toggle toggle`), `kalipro-location.desktop` (`Exec=sudo -n /usr/local/sbin/kalipro-location-spoof --random`), and `kalipro-wipe.desktop` (`Exec=sudo -n /usr/local/sbin/kalipro-panic-wipe`).

Unmount cleanly when done:

```bash
adb shell '
for d in run dev sys proc; do umount /mnt/kali/$d 2>/dev/null || true; done
sync
umount /mnt/kali
'
```

---

## Step 7: Flash `boot.img` & `vendor_boot.img`

Verify checksums match `SHA256SUMS.txt`, flash both images, **and clear the Recovery flag in `param` (`/dev/sda7`)**:

```bash
dd if=boot.img bs=4M | adb exec-in "dd of=/dev/sda19 bs=4M conv=fsync"
dd if=vendor_boot.img bs=4M | adb exec-in "dd of=/dev/sda21 bs=4M conv=fsync"

# Verify SHA256 directly on the flash partitions (24 * 4 MiB = 96 MiB)
adb shell "dd if=/dev/sda19 bs=4M count=24 status=none | sha256sum"
adb shell "dd if=/dev/sda21 bs=4M count=24 status=none | sha256sum"

# IMPORTANT: Booting into Recovery sets byte 0 of /dev/sda7 (param) to 0x02.
# Zero bytes 0..3 before rebooting so the bootloader boots normally instead of back into Recovery!
adb shell "printf '\x00\x00\x00\x00' | dd of=/dev/sda7 bs=1 count=4 conv=notrunc,fsync"

adb reboot
```

---

## First Boot & Default Credentials

- **Phosh Lockscreen:** user `kali`, PIN **`1234`** *(change immediately!)*
- **USB NCM SSH:** plug phone into PC (auto-creates USB Ethernet gadget at **`172.16.42.1`**):
  ```bash
  # Assign 172.16.42.2/24 to the USB NCM interface on your PC if NetworkManager doesn't
  ssh root@172.16.42.1   # password: kali (change immediately!)
  ```
- **Wi-Fi (`WCN6750`):** Open **KaliPro Control** → enter WPA password under **Wi-Fi (WCN6750)** → tap **Připojit**.
- **Check system health over SSH:**
  ```bash
  uname -a
  systemctl is-system-running   # expected: running
  systemctl --failed            # expected: 0 loaded units listed
  cat /proc/kalipro/status      # expected: module=kalipro_ctrl
  upower -i /org/freedesktop/UPower/devices/DisplayDevice
  ```

---

## Optional: Building Kernel & Boot Images From Source

```bash
git clone https://github.com/LineageOS/android_kernel_samsung_sm7325.git kernel
cd kernel
git apply ../patches/0001-kalipro-a52sxq-kernel.patch
cd ..

# Build Image, DTBs, and modules (LLVM/Clang + aarch64-linux-gnu binutils)
./build_kernel.sh

# Build custom Netfilter kernel module (kalipro_ctrl.ko)
make -C modules/kalipro_ctrl KDIR="$PWD/out" ARCH=arm64 LLVM=1 LLVM_IAS=1 CROSS_COMPILE=aarch64-linux-gnu-

# Pack Header v3 boot.img & vendor_boot.img (requires Alpine minirootfs, mkbootimg.py, avbtool.py, DTB)
./build_kalipro_boot.sh
```

---

## Troubleshooting

| Symptom | Cause / Fix |
| --- | --- |
| Freeze at Samsung logo after flashing | Verify `systemd` is downgraded to **`257.13-1~deb13u1`**, `orphan_file` & `metadata_csum_seed` stripped via `tune2fs`, and `/etc/fstab` UUID matches `blkid /dev/sda34`. |
| Phone keeps rebooting into Recovery | Zero bytes `0..3` of `/dev/sda7` (`param`) before rebooting from Recovery. |
| Need emergency shell without booting Phosh | Mount `/dev/sda34` in Recovery and run `touch /mnt/kali/.kalipro_rescue` — initramfs starts Dropbear SSH at `172.16.42.1` (`root`/`kali`). |
| Lockscreen rejects PIN `1234` | Check `ls -la /etc/shadow` — must be `root:shadow 0640`. |
| `Wi-Fi` scan returns permission denied | Ensure `/etc/polkit-1/rules.d/50-kalipro-networkmanager.rules` exists and `kalipro-wifi.service` ran (`ip link show wlan0`). |
| Battery shows `0%` or `1%` | Ensure `upower` is installed and enabled, and `user.max_user_namespaces` is **not** set to `0`. |
| `NetHunter`/`Hijacker` won't open or reboots phone | Must be on Kernel `#4+` (`hci_sock_create()` fix), with `/usr/bin/bwrap` pass-through wrapper and `kalipro-launch-*` launchers. |
| Restoring Android | Boot into Recovery/Download Mode and flash back your backed-up `boot.img`, `vendor_boot.img`, `dtbo.img`, and factory/Android image. |

---

## Notes & Safety

- This repo intentionally excludes device backups (`phone_backup/`), compiled binaries, rootfs images, and kernel source trees.
- Always back up `boot`, `vendor_boot`, `dtbo`, `efs`, `sec_efs`, `persist`, and `modemst*` before flashing anything to your device.
- Never flash images built for `SM-A528B` (`a52sxq`) onto other variants.

## License & Attribution

This repository uses **dual licensing** (`MIT` + `GPL-2.0-only`):

| Path | License | Notes |
| --- | --- | --- |
| `kalipro_apps/`, `configs/`, `docs/`, `build_*.sh`, `prepare_overlay.sh` | [`MIT`](./LICENSE) | Original userspace apps, configs, docs, and build scripts |
| `patches/` | [`GPL-2.0-only`](./patches/LICENSE) | Patches derived from [`LineageOS/android_kernel_samsung_sm7325`](https://github.com/LineageOS/android_kernel_samsung_sm7325) (Linux 5.4 + Samsung Electronics open-source kernel) |
| `modules/kalipro_ctrl/` | [`GPL-2.0-only`](./modules/kalipro_ctrl/LICENSE) | Out-of-tree Linux kernel module built against `LineageOS/android_kernel_samsung_sm7325` |

### Upstream Credits

- **Kernel base (required attribution):** [LineageOS/android_kernel_samsung_sm7325](https://github.com/LineageOS/android_kernel_samsung_sm7325) — maintained by the LineageOS contributors, based on the **Linux kernel** and **Samsung Electronics Co., Ltd.** open-source releases (all `GPL-2.0-only`).
- **Rootfs (not included in this repository):** Kali Linux NetHunter Pro (`sc7280`) by Offensive Security / Kali Linux.

### Disclaimer

This is an independent community/hobby project and is **not affiliated with, endorsed by, or sponsored by LineageOS, Samsung Electronics, or Offensive Security / Kali Linux**. All trademarks belong to their respective owners. Software is provided **"AS IS"**, without warranty of any kind — use at your own risk.
