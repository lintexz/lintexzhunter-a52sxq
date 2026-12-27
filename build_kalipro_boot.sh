#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ALPINE_DIR="${ROOT_DIR}/tools/alpine"
WORK_DIR="${ROOT_DIR}/kalipro_initramfs"
OUT_BOOT="${ROOT_DIR}/kalipro_out"
KIMAGE="${ROOT_DIR}/out/arch/arm64/boot/Image"
DTB="${ROOT_DIR}/unpacked/los_vboot/dtb"
MOD_SRC="${ROOT_DIR}/out_modules/lib/modules/5.4.302-KaliPro-a52sxq+"

ALPINE_VER="v3.25"
MINIROOTFS="alpine-minirootfs-3.25.1-aarch64.tar.gz"

mkdir -p "${OUT_BOOT}"
rm -rf "${WORK_DIR}"
mkdir -p "${WORK_DIR}/rootfs" "${WORK_DIR}/empty_vramdisk"

cat > "${WORK_DIR}/init.sh" << 'EOF'
#!/bin/sh
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

mount -t proc proc /proc
mount -t sysfs sysfs /sys
mount -t devtmpfs devtmpfs /dev
mkdir -p /dev/pts /dev/shm /run /tmp /var/log /etc/dropbear /newroot
mount -t devpts devpts /dev/pts
mount -t tmpfs tmpfs /run
mount -t tmpfs tmpfs /tmp
mount -t pstore pstore /sys/fs/pstore 2>/dev/null || true

log() {
    echo "<6>[KaliPro-Init] $*" >/dev/kmsg 2>/dev/null || true
    echo "[KaliPro-Init] $*" >> /tmp/init.log 2>/dev/null || true
}

start_rescue_shell() {
    REASON="$1"
    log "=== ENTERING RESCUE SSH MODE: ${REASON} ==="
    mount -t configfs none /sys/kernel/config 2>/dev/null || true

    # Load touch module for convenience in rescue
    for mod in sec_common_fn sec_cmd sec_tclm_v2 sec_tsp_log sec_tsp_dumpkey sec_secure_touch stm_ts; do
        modprobe "$mod" 2>/dev/null || true
    done

    UDC=""
    i=0
    while [ $i -lt 30 ]; do
        UDC=$(ls /sys/class/udc 2>/dev/null | head -n 1)
        [ -n "$UDC" ] && break
        sleep 0.5
        i=$((i + 1))
    done

    if [ -n "$UDC" ] && [ -d /sys/kernel/config/usb_gadget ]; then
        G=/sys/kernel/config/usb_gadget/kalipro
        mkdir -p "$G"
        echo 0x1d6b > "$G/idVendor"
        echo 0x0104 > "$G/idProduct"
        echo 0x0100 > "$G/bcdDevice"
        echo 0x0200 > "$G/bcdUSB"
        mkdir -p "$G/strings/0x409"
        echo "a52sxq-kalipro" > "$G/strings/0x409/serialnumber"
        echo "KaliPro" > "$G/strings/0x409/manufacturer"
        echo "A52s 5G Rescue Shell" > "$G/strings/0x409/product"
        mkdir -p "$G/configs/c.1/strings/0x409"
        echo "NCM Network" > "$G/configs/c.1/strings/0x409/configuration"
        echo 500 > "$G/configs/c.1/MaxPower"
        mkdir -p "$G/functions/ncm.usb0"
        echo "02:11:22:33:44:55" > "$G/functions/ncm.usb0/dev_addr"
        echo "02:11:22:33:44:56" > "$G/functions/ncm.usb0/host_addr"
        ln -sf "$G/functions/ncm.usb0" "$G/configs/c.1/"
        echo "$UDC" > "$G/UDC" 2>/dev/null || true
        sleep 2
        for d in /sys/class/net/*; do
            n=$(basename "$d")
            case "$n" in
                usb*|ncm*|rndis*|eth*)
                    ip link set "$n" up
                    ip addr add 172.16.42.1/24 dev "$n" 2>/dev/null || true
                    log "Rescue network $n up at 172.16.42.1/24"
                    break
                    ;;
            esac
        done
    fi

    dropbear -R -E -p 22 >/tmp/dropbear.log 2>&1 &
    log "Dropbear SSH started (root / kali)"
    while true; do
        log "RESCUE ALIVE reason='${REASON}' up=$(cut -d' ' -f1 /proc/uptime)"
        sleep 15
    done
}

log "========================================="
log "  KaliPro Native Linux Boot (a52sxq)"
log "  Kernel: $(uname -r)"
log "========================================="

mdev -s 2>/dev/null || true

# Wait for UFS userdata partition (/dev/sda34)
ROOTDEV=""
i=0
while [ $i -lt 20 ]; do
    for cand in /dev/sda34 /dev/block/sda34; do
        if [ -b "$cand" ]; then
            ROOTDEV="$cand"
            break 2
        fi
    done
    sleep 0.5
    mdev -s 2>/dev/null || true
    i=$((i + 1))
done

if [ -z "$ROOTDEV" ]; then
    start_rescue_shell "Root device /dev/sda34 not found"
fi

# Check if rootfs mounts cleanly as ext4
if ! mount -t ext4 -o rw,noatime "$ROOTDEV" /newroot 2>>/tmp/init.log; then
    start_rescue_shell "Failed to mount $ROOTDEV as ext4"
fi

# Allow explicit rescue flag on rootfs
if [ -f /newroot/.kalipro_rescue ]; then
    log "Found /.kalipro_rescue flag — keeping /newroot mounted at /newroot"
    start_rescue_shell "/.kalipro_rescue requested"
fi

if [ ! -x /newroot/sbin/init ] && [ ! -L /newroot/sbin/init ]; then
    start_rescue_shell "/sbin/init missing on $ROOTDEV"
fi

# Ensure essential mountpoints exist in target rootfs
mkdir -p /newroot/proc /newroot/sys /newroot/dev /newroot/run /newroot/tmp /newroot/var/log
cp -f /tmp/init.log /newroot/var/log/kalipro-initramfs.log 2>/dev/null || true

# Pre-load touch driver so input device is ready before Phosh starts
for mod in sec_common_fn sec_cmd sec_tclm_v2 sec_tsp_log sec_tsp_dumpkey sec_secure_touch stm_ts; do
    modprobe "$mod" 2>/dev/null && log "Preloaded $mod" || true
done

# Unmount initramfs-only pseudo filesystems cleanly so systemd mounts them itself
umount /sys/fs/pstore 2>/dev/null || true
umount /dev/pts 2>/dev/null || true
umount /tmp 2>/dev/null || true

# Move core mounts into /newroot
mount --move /proc /newroot/proc
mount --move /sys /newroot/sys
mount --move /dev /newroot/dev
mount --move /run /newroot/run

INIT_BIN="/sbin/init"
if [ -x /newroot/usr/local/sbin/kalipro-init ]; then
    INIT_BIN="/usr/local/sbin/kalipro-init"
fi

echo "<6>[KaliPro-Init] switch_root -> $INIT_BIN on $ROOTDEV" >/newroot/dev/kmsg 2>/dev/null || true
exec switch_root /newroot "$INIT_BIN"

# Should never reach here
exec /bin/sh
EOF

ROOT_HASH=$(openssl passwd -6 "kali")
export ROOT_HASH WORK_DIR ALPINE_DIR ALPINE_VER MINIROOTFS MOD_SRC

fakeroot bash -euo pipefail << 'FAKEROOT_EOF'
    tar -xzf "${ALPINE_DIR}/${MINIROOTFS}" -C "${WORK_DIR}/rootfs"
    "${ALPINE_DIR}/sbin/apk.static" \
        --root "${WORK_DIR}/rootfs" \
        --arch aarch64 \
        --usermode \
        --initdb \
        --no-scripts \
        --allow-untrusted \
        -X "https://dl-cdn.alpinelinux.org/alpine/${ALPINE_VER}/main" \
        -X "https://dl-cdn.alpinelinux.org/alpine/${ALPINE_VER}/community" \
        add alpine-baselayout busybox dropbear dropbear-scp kmod evtest iproute2 util-linux

    chown -R 0:0 "${WORK_DIR}/rootfs"

    mkdir -p "${WORK_DIR}/rootfs/bin" "${WORK_DIR}/rootfs/sbin" "${WORK_DIR}/rootfs/usr/bin" "${WORK_DIR}/rootfs/usr/sbin"
    for app in sh ash ls cat cp mv rm mkdir rmdir ln chmod chown echo printf grep sed awk head tail sort uniq wc find xargs ps top kill sleep mount umount switch_root ip mdev tee tr cut dmesg uname date vi less more setsid basename pidof; do
        [ -e "${WORK_DIR}/rootfs/bin/${app}" ] || ln -sf /bin/busybox "${WORK_DIR}/rootfs/bin/${app}"
    done

    python3 -c '
import os
p = os.path.join(os.environ["WORK_DIR"], "rootfs/etc/shadow")
h = os.environ["ROOT_HASH"]
lines = []
with open(p) as f:
    for line in f:
        if line.startswith("root:"):
            parts = line.split(":")
            parts[1] = h
            line = ":".join(parts)
        lines.append(line)
with open(p, "w") as f:
    f.writelines(lines)
'
    echo "kalipro-a52sxq" > "${WORK_DIR}/rootfs/etc/hostname"
    mkdir -p "${WORK_DIR}/rootfs/dev"
    mknod -m 600 "${WORK_DIR}/rootfs/dev/console" c 5 1
    mknod -m 666 "${WORK_DIR}/rootfs/dev/null" c 1 3

    # Install stripped touch modules into initramfs (rest live in rootfs /lib/modules)
    KVER=$(basename "${MOD_SRC}")
    MOD_DST="${WORK_DIR}/rootfs/lib/modules/${KVER}"
    mkdir -p "${MOD_DST}"
    for ko in \
        kernel/drivers/input/sec_input/sec_common_fn.ko \
        kernel/drivers/input/sec_input/sec_cmd.ko \
        kernel/drivers/input/sec_input/sec_tclm_v2.ko \
        kernel/drivers/input/sec_input/sec_tsp_log.ko \
        kernel/drivers/input/sec_input/sec_tsp_dumpkey.ko \
        kernel/drivers/input/sec_input/sec_secure_touch.ko \
        kernel/drivers/input/sec_input/stm/stm_ts.ko; do
        if [ -f "${MOD_SRC}/${ko}" ]; then
            install -D -m 644 "${MOD_SRC}/${ko}" "${MOD_DST}/${ko}"
            llvm-strip --strip-debug "${MOD_DST}/${ko}"
        fi
    done
    cp -f "${MOD_SRC}/modules.order" "${MOD_SRC}/modules.builtin" "${MOD_DST}/" 2>/dev/null || true
    depmod -b "${WORK_DIR}/rootfs" "${KVER}"

    install -m 755 "${WORK_DIR}/init.sh" "${WORK_DIR}/rootfs/init"
    rm -rf "${WORK_DIR}/rootfs/var/cache/apk/"*

    (cd "${WORK_DIR}/rootfs" && find . -print0 | cpio --null -ov --format=newc 2>/dev/null | lz4 -l -9 > "${WORK_DIR}/ramdisk.lz4")
    (cd "${WORK_DIR}/empty_vramdisk" && find . -print0 | cpio --null -ov --format=newc 2>/dev/null | lz4 -l -9 > "${WORK_DIR}/vramdisk.lz4")
FAKEROOT_EOF

CMDLINE="console=null msm_drm.fbdev=0 androidboot.hardware=qcom androidboot.memcg=1 lpm_levels.sleep_disabled=1 msm_rtb.filter=0x237 service_locator.enable=1 androidboot.usbcontroller=a600000.dwc3 swiotlb=0 loop.max_part=7 firmware_class.path=/vendor/firmware_mnt/image,/lib/firmware pcie_ports=compat iptable_raw.raw_before_defrag=1 ip6table_raw.raw_before_defrag=1 printk.devkmsg=on loglevel=7"

python3 "${ROOT_DIR}/tools/mkbootimg/mkbootimg.py" \
    --header_version 3 \
    --pagesize 4096 \
    --base 0x00000000 \
    --kernel_offset 0x00008000 \
    --ramdisk_offset 0x01000000 \
    --tags_offset 0x00000100 \
    --dtb_offset 0x01f00000 \
    --os_version 17.0.0 \
    --os_patch_level 2026-12 \
    --kernel "${KIMAGE}" \
    --ramdisk "${WORK_DIR}/ramdisk.lz4" \
    --cmdline "" \
    --dtb "${DTB}" \
    --vendor_ramdisk "${WORK_DIR}/vramdisk.lz4" \
    --vendor_cmdline "${CMDLINE}" \
    --output "${OUT_BOOT}/boot.img" \
    --vendor_boot "${OUT_BOOT}/vendor_boot.img"

python3 "${ROOT_DIR}/tools/avb/avbtool.py" add_hash_footer \
    --image "${OUT_BOOT}/boot.img" \
    --partition_name boot \
    --partition_size 100663296 \
    --algorithm NONE
python3 "${ROOT_DIR}/tools/avb/avbtool.py" add_hash_footer \
    --image "${OUT_BOOT}/vendor_boot.img" \
    --partition_name vendor_boot \
    --partition_size 100663296 \
    --algorithm NONE

ls -lh "${WORK_DIR}/ramdisk.lz4" "${OUT_BOOT}/boot.img" "${OUT_BOOT}/vendor_boot.img"
