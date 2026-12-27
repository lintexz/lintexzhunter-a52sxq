#!/usr/bin/env bash
set -euo pipefail
# Runs on PC to create /tmp/kalipro_overlay.tar.gz containing scripts, systemd units, and configs for Kali rootfs

STAGE="/tmp/kalipro_overlay"
rm -rf "$STAGE"
mkdir -p \
  "$STAGE/usr/local/sbin" \
  "$STAGE/etc/systemd/system/phosh.service.d" \
  "$STAGE/etc/systemd/system/multi-user.target.wants" \
  "$STAGE/etc/systemd/system/basic.target.wants" \
  "$STAGE/etc/NetworkManager/conf.d" \
  "$STAGE/etc/ssh/sshd_config.d" \
  "$STAGE/etc/phosh" \
  "$STAGE/etc/kalipro"

cat > "$STAGE/usr/local/sbin/kalipro-usb-gadget.sh" << 'EOF'
#!/bin/sh
set -u
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

mountpoint -q /sys/kernel/config || mount -t configfs none /sys/kernel/config 2>/dev/null || true

UDC=""
for _ in 1 2 3 4 5 6 7 8 9 10; do
    UDC=$(ls /sys/class/udc 2>/dev/null | head -n 1 || true)
    [ -n "$UDC" ] && break
    sleep 0.5
done

if [ -n "$UDC" ] && [ -d /sys/kernel/config/usb_gadget ]; then
    G=/sys/kernel/config/usb_gadget/kalipro
    if [ ! -d "$G" ]; then
        mkdir -p "$G"
        echo 0x1d6b > "$G/idVendor"
        echo 0x0104 > "$G/idProduct"
        echo 0x0100 > "$G/bcdDevice"
        echo 0x0200 > "$G/bcdUSB"
        mkdir -p "$G/strings/0x409"
        echo "a52sxq-kalipro" > "$G/strings/0x409/serialnumber"
        echo "KaliPro" > "$G/strings/0x409/manufacturer"
        echo "A52s 5G Kali NetHunter Pro" > "$G/strings/0x409/product"
        mkdir -p "$G/configs/c.1/strings/0x409"
        echo "NCM Network" > "$G/configs/c.1/strings/0x409/configuration"
        echo 500 > "$G/configs/c.1/MaxPower"
        mkdir -p "$G/functions/ncm.usb0"
        echo "02:11:22:33:44:55" > "$G/functions/ncm.usb0/dev_addr"
        echo "02:11:22:33:44:56" > "$G/functions/ncm.usb0/host_addr"
        ln -sf "$G/functions/ncm.usb0" "$G/configs/c.1/"
    fi
    CUR_UDC=$(cat "$G/UDC" 2>/dev/null || true)
    if [ -z "$CUR_UDC" ]; then
        echo "$UDC" > "$G/UDC" 2>/dev/null || true
    fi
    sleep 1
fi

for d in /sys/class/net/*; do
    n=$(basename "$d")
    case "$n" in
        usb*|ncm*|rndis*)
            ip link set "$n" up || true
            ip addr show "$n" | grep -q "172.16.42.1/24" || ip addr add 172.16.42.1/24 dev "$n" || true
            echo "kalipro-usb-gadget: $n configured at 172.16.42.1/24" >/dev/kmsg 2>/dev/null || true
            break
            ;;
    esac
done
EOF
chmod 755 "$STAGE/usr/local/sbin/kalipro-usb-gadget.sh"

cat > "$STAGE/usr/local/sbin/kalipro-wifi.sh" << 'EOF'
#!/bin/sh
set -u
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

# Load internal WCN6750 Wi-Fi 6 driver
modprobe wlan 2>/dev/null || true

WPSS="/sys/devices/platform/soc/17a10040.qcom,wcn6750/wpss_boot"
for _ in 1 2 3 4 5 6 7 8 9 10; do
    [ -e "$WPSS" ] && break
    sleep 0.5
done

if [ -e "$WPSS" ]; then
    echo 1 > "$WPSS" 2>/dev/null || true
    sleep 2
fi

if [ -e /dev/wlan ]; then
    echo ON > /dev/wlan 2>/dev/null || true
fi

for _ in 1 2 3 4 5 6 7 8 9 10; do
    [ -d /sys/class/net/wlan0 ] && break
    sleep 0.5
done

if [ -d /sys/class/net/wlan0 ]; then
    # Generate persistent locally-administered MAC so default 00:03:7f:12:83:83 isn't reused
    MAC_FILE=/etc/kalipro/wifi_mac
    if [ ! -s "$MAC_FILE" ]; then
        mkdir -p /etc/kalipro
        python3 -c 'import random; print("02:%02x:%02x:%02x:%02x:%02x" % tuple(random.randint(0,255) for _ in range(5)))' > "$MAC_FILE" 2>/dev/null || true
    fi
    if [ -s "$MAC_FILE" ]; then
        MAC=$(cat "$MAC_FILE")
        ip link set wlan0 down 2>/dev/null || true
        ip link set wlan0 address "$MAC" 2>/dev/null || true
    fi
    ip link set wlan0 up 2>/dev/null || true
    echo "kalipro-wifi: wlan0 ready" >/dev/kmsg 2>/dev/null || true
else
    echo "kalipro-wifi: WARN wlan0 did not appear" >/dev/kmsg 2>/dev/null || true
fi
EOF
chmod 755 "$STAGE/usr/local/sbin/kalipro-wifi.sh"

cat > "$STAGE/usr/local/sbin/kalipro-backlight.sh" << 'EOF'
#!/bin/sh
if [ -w /sys/class/backlight/panel0-backlight/brightness ]; then
    echo 255 > /sys/class/backlight/panel0-backlight/brightness || true
fi
if [ -w /sys/class/backlight/panel/brightness ]; then
    echo 180 > /sys/class/backlight/panel/brightness || true
fi
EOF
chmod 755 "$STAGE/usr/local/sbin/kalipro-backlight.sh"

cat > "$STAGE/usr/local/sbin/kalipro-bootlog.sh" << 'EOF'
#!/bin/sh
LOG=/var/log/kalipro-boot.log
for round in 1 2 3 4 5 6; do
    {
        echo "===== ROUND $round up=$(cut -d' ' -f1 /proc/uptime) ====="
        uname -a
        echo "--- IP ---"
        ip -br addr 2>&1
        echo "--- FAILED UNITS ---"
        systemctl --failed --no-pager 2>&1 || true
        echo "--- PHOSH STATUS ---"
        systemctl status phosh --no-pager -n 30 2>&1 || true
        echo "--- SSH STATUS ---"
        systemctl status ssh --no-pager -n 10 2>&1 || true
        echo "--- DMESG TAIL ---"
        dmesg | tail -n 60 2>&1 || true
    } > "$LOG"
    sync
    sleep 15
done
EOF
chmod 755 "$STAGE/usr/local/sbin/kalipro-bootlog.sh"

cat > "$STAGE/etc/systemd/system/kalipro-usb-gadget.service" << 'EOF'
[Unit]
Description=KaliPro USB NCM SSH Network (172.16.42.1)
DefaultDependencies=no
After=sysinit.target local-fs.target
Before=network-pre.target ssh.service NetworkManager.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/sbin/kalipro-usb-gadget.sh

[Install]
WantedBy=multi-user.target
EOF

cat > "$STAGE/etc/systemd/system/kalipro-wifi.service" << 'EOF'
[Unit]
Description=KaliPro Internal Wi-Fi 6 (WCN6750) Bringup
After=kalipro-usb-gadget.service local-fs.target
Before=NetworkManager.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/sbin/kalipro-wifi.sh

[Install]
WantedBy=multi-user.target
EOF

cat > "$STAGE/etc/systemd/system/kalipro-bootlog.service" << 'EOF'
[Unit]
Description=KaliPro Periodic Boot Diagnostics Log
After=local-fs.target

[Service]
Type=simple
ExecStart=/usr/local/sbin/kalipro-bootlog.sh

[Install]
WantedBy=multi-user.target
EOF

ln -sf /etc/systemd/system/kalipro-usb-gadget.service "$STAGE/etc/systemd/system/multi-user.target.wants/kalipro-usb-gadget.service"
ln -sf /etc/systemd/system/kalipro-wifi.service "$STAGE/etc/systemd/system/multi-user.target.wants/kalipro-wifi.service"
ln -sf /etc/systemd/system/kalipro-bootlog.service "$STAGE/etc/systemd/system/multi-user.target.wants/kalipro-bootlog.service"

cat > "$STAGE/etc/systemd/system/phosh.service.d/a52sxq.conf" << 'EOF'
[Service]
Environment=WLR_RENDERER=pixman
Environment=WLR_BACKENDS=drm,libinput
Environment=WLR_NO_HARDWARE_CURSORS=1
Environment=WLR_DRM_NO_ATOMIC=1
ExecStartPre=+/usr/local/sbin/kalipro-backlight.sh
EOF

cat > "$STAGE/etc/NetworkManager/conf.d/99-kalipro-unmanaged.conf" << 'EOF'
[keyfile]
unmanaged-devices=interface-name:usb0;interface-name:ncm0;interface-name:rndis0;interface-name:p2p0;interface-name:swlan0;interface-name:wifi-aware0;interface-name:rmnet_ipa0
EOF

cat > "$STAGE/etc/ssh/sshd_config.d/99-kalipro.conf" << 'EOF'
PermitRootLogin yes
PasswordAuthentication yes
EOF

cat > "$STAGE/etc/phosh/phoc.ini" << 'EOF'
[output:DSI-1]
scale = 3
EOF

tar -C "$STAGE" -czf /tmp/kalipro_overlay.tar.gz .
ls -lh /tmp/kalipro_overlay.tar.gz
