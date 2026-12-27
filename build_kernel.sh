#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KSRC="${ROOT_DIR}/kernel"
OUT_DIR="${ROOT_DIR}/out"
MOD_DIR="${ROOT_DIR}/out_modules"
FRAG="${ROOT_DIR}/configs/kali_pro.fragment"
JOBS="${JOBS:-10}"

export ARCH=arm64
export SUBARCH=arm64
export PKG_CONFIG_PATH="/usr/lib/openssl-3/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"

MAKE_ARGS=(
    -C "${KSRC}"
    "O=${OUT_DIR}"
    ARCH=arm64
    LLVM=1
    LLVM_IAS=1
    CROSS_COMPILE=aarch64-linux-gnu-
)

echo "[1/4] Generating base lineage-a52sxq_defconfig..."
make "${MAKE_ARGS[@]}" vendor/lineage-a52sxq_defconfig

echo "[2/4] Merging Kali/Linux Pro config fragment..."
KCONFIG_CONFIG="${OUT_DIR}/.config" "${KSRC}/scripts/kconfig/merge_config.sh" \
    -m -O "${OUT_DIR}" "${OUT_DIR}/.config" "${FRAG}"
make "${MAKE_ARGS[@]}" olddefconfig

echo "[3/4] Building Image, dtbs, and modules (-j${JOBS})..."
make "${MAKE_ARGS[@]}" -j"${JOBS}" Image dtbs modules

echo "[4/4] Installing kernel modules into ${MOD_DIR}..."
rm -rf "${MOD_DIR}"
mkdir -p "${MOD_DIR}"
make "${MAKE_ARGS[@]}" INSTALL_MOD_PATH="${MOD_DIR}" modules_install

echo "=== BUILD COMPLETE ==="
ls -lh "${OUT_DIR}/arch/arm64/boot/Image"
find "${OUT_DIR}/arch/arm64/boot/dts" -name "*yupik*.dtb" -o -name "*a52sxq*.dtbo"
