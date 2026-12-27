obj-m += kalipro_ctrl.o

KBUILD_OUT ?= /home/waze/.gemini/antigravity/scratch/a52sxq-kernel/out

all:
	$(MAKE) -C $(KBUILD_OUT) M=$(CURDIR) ARCH=arm64 LLVM=1 LLVM_IAS=1 CROSS_COMPILE=aarch64-linux-gnu- modules

clean:
	$(MAKE) -C $(KBUILD_OUT) M=$(CURDIR) ARCH=arm64 LLVM=1 LLVM_IAS=1 CROSS_COMPILE=aarch64-linux-gnu- clean
