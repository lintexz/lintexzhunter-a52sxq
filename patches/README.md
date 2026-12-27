# Kernel Patches (`GPL-2.0-only`)

These patches apply on top of the **LineageOS** kernel source tree for Samsung Galaxy A52s 5G (`SM-A528B` / `a52sxq`):

- **Upstream base:** [LineageOS/android_kernel_samsung_sm7325](https://github.com/LineageOS/android_kernel_samsung_sm7325)
- **Original contributors:** Linux kernel authors, Samsung Electronics Co., Ltd., and the LineageOS contributors.
- **License:** `GPL-2.0-only` (see [LICENSE](./LICENSE)).

## Applying

```bash
git clone https://github.com/LineageOS/android_kernel_samsung_sm7325.git kernel
cd kernel
git apply ../patches/0001-kalipro-a52sxq-kernel.patch
```

This repository is an independent project and is not affiliated with or endorsed by LineageOS, Samsung Electronics, or Offensive Security / Kali Linux.
