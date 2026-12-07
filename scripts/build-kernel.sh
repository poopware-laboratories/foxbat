#!/bin/bash
# Runs inside Foxbat. Builds a mainline kernel (Gentoo sources) for the VM, starting from ChromiumOS's config.
# Usage: build-kernel.sh 7.3.7 [16k] (16 KB memory pages, as on Apple computers)
#    Output: /boot/vmlinuz-<release>, /lib/modules/<release>
set -euo pipefail
ver=$1 pages=${2:-4k}
name=-foxbat; [ $pages = 4k ] || name=-foxbat-$pages
atom="=sys-kernel/gentoo-sources-$ver"
echo "$atom ~arm64" > /etc/portage/package.accept_keywords/foxbat-kernel
emerge --getbinpkg --noreplace --color=n "$atom" sys-devel/bc dev-util/pahole app-arch/cpio 2>/dev/null || emerge --getbinpkg --noreplace --color=n "$atom"
src=/usr/src/linux-$ver-gentoo
out=/usr/foxbat/tmp/kernel-$ver-$pages
mkdir -p "$out"; cd "$src"
cp /usr/foxbat/config-5.15 "$out/.config"
# A QEMU window asks the guest to change its screen size whenever the window changes, which makes
# the desktop glitch. virtio_gpu.width= and virtio_gpu.height= make Foxbat keep one size instead.
python3 - <<'P'
f = "drivers/gpu/drm/virtio/virtgpu_vq.c"; s = open(f).read()
if "foxbat_width" not in s:
    old = "\t\tvgdev->outputs[i].info = resp->pmodes[i];\n"
    assert s.count(old) == 1
    s = s.replace(old, old + """\t\tif (i == 0 && foxbat_width && foxbat_height) {
\t\t\tvgdev->outputs[i].info.enabled = cpu_to_le32(1);
\t\t\tvgdev->outputs[i].info.r.width = cpu_to_le32(foxbat_width);
\t\t\tvgdev->outputs[i].info.r.height = cpu_to_le32(foxbat_height);
\t\t}
""")
    at = s.index("static void virtio_gpu_cmd_get_display_info_cb")
    s = s[:at] + """static unsigned int foxbat_width, foxbat_height;
module_param_named(width, foxbat_width, uint, 0444);
module_param_named(height, foxbat_height, uint, 0444);

""" + s[at:]
    s = s.replace("#include <linux/dma-mapping.h>\n", "#include <linux/dma-mapping.h>\n#include <linux/moduleparam.h>\n", 1)
    open(f, "w").write(s)
P
c() { scripts/config --file "$out/.config" "$@"; }
# Hardware a virtual machine never has
for o in $(sed -n 's/^CONFIG_\(ARCH_[A-Z0-9_]*\)=y$/\1/p' "$out/.config" | grep -E '^ARCH_(MEDIATEK|ROCKCHIP|QCOM|TEGRA|SUNXI|MESON|BCM|EXYNOS|HISI|MVEBU|RENESAS|SPRD|XGENE|ZYNQMP|LAYERSCAPE|MXC|K3|KEEMBAY|INTEL_SOCFPGA|UNIPHIER|VISCONTI|THUNDER|ALPINE|AGILEX|SEATTLE|STRATIX10|SYNQUACER|VEXPRESS|VULCAN|BERLIN|S32|APPLE)'); do c -d "$o"; done
c -d WLAN -d IIO -d MEDIA_SUPPORT -d SND_SOC -d DRM_MSM -d DRM_MALI_MIDGARD -d DRM_PANFROST -d DRM_LIMA -d DRM_NOUVEAU -d DRM_AMDGPU -d DRM_RADEON \
  -d STAGING -d CROS_EC -d CHROME_PLATFORMS -d CORESIGHT -d CAN -d NFC -d INFINIBAND -d COMEDI -d WWAN -d USB_SERIAL -d TOUCHSCREEN_ATMEL_MXT
# ChromiumOS-only security modules do not exist upstream; loadpin would refuse Portage's modules
c -d SECURITY_LOADPIN -d SECURITY_CHROMIUMOS -d MODULE_SIG -d MODULE_SIG_FORCE -d TRIM_UNUSED_KSYMS -d DEBUG_INFO_BTF -d WERROR \
  -e DEBUG_INFO_NONE -d DEBUG_INFO_DWARF4 -d DEBUG_INFO_DWARF5 -d DEBUG_INFO_DWARF_TOOLCHAIN_DEFAULT -d KASAN -d UBSAN -d KFENCE -d FTRACE \
  --set-str LSM "landlock,lockdown,yama,safesetid,selinux,bpf" --set-str LOCALVERSION "$name" -d LOCALVERSION_AUTO -d ARM64_PTR_AUTH
# The virtual machine's devices, built in because there is no initramfs
c -e VIRTIO -e VIRTIO_PCI -e VIRTIO_BLK -e VIRTIO_NET -e DRM -e DRM_VIRTIO_GPU -e DRM_FBDEV_EMULATION -e HW_RANDOM_VIRTIO -e VIRTIO_INPUT -e VIRTIO_BALLOON \
  -e USB_XHCI_HCD -e USB_XHCI_PCI -e USB_HID -e HID_GENERIC -e SERIAL_AMBA_PL011 -e SERIAL_AMBA_PL011_CONSOLE -e PCI_HOST_GENERIC -e RTC_DRV_PL031 \
  -e EXT4_FS -e FS_ENCRYPTION -e DM_CRYPT -e DM_VERITY -e FUSE_FS -e OVERLAY_FS -e VIRTIO_FS -e SQUASHFS -e SQUASHFS_ZSTD -e BTRFS_FS \
  -e INPUT_UINPUT -e INPUT_EVDEV -e TUN -e SND -e SND_VIRTIO -e SND_HDA_INTEL -e SND_HDA_GENERIC
# Starting from any disk: EFI partition, USB sticks, SATA and NVMe disks, the firmware's own screen
c -e VFAT_FS -e NLS_CODEPAGE_437 -e NLS_ISO8859_1 -e NLS_UTF8 -e EFIVAR_FS -e RTC_DRV_EFI -e EFI_PARTITION -e USB_STORAGE -e USB_UAS -e USB_EHCI_HCD -e ATA -e SATA_AHCI \
  -e BLK_DEV_SD -e BLK_DEV_NVME -e VIRTIO_SCSI -e SCSI_VIRTIO -e DRM_SIMPLEDRM -e SYSFB_SIMPLEFB -e BLK_DEV_LOOP -e ISO9660_FS -e SQUASHFS_XATTR -e SQUASHFS_DECOMP_MULTI_PERCPU -e DRM_FBDEV_EMULATION
[ $pages = 4k ] || c -d ARM64_4K_PAGES -e ARM64_16K_PAGES -d COMPAT
# What ordinary Linux programs expect (containers, sandboxes, Steam-style runtimes, Waydroid-style tools)
c -e USER_NS -e PID_NS -e NET_NS -e IPC_NS -e UTS_NS -e CGROUPS -e MEMCG -e CGROUP_PIDS -e CGROUP_BPF -e CPUSETS -e CGROUP_FREEZER -e BLK_CGROUP \
  -e BPF_SYSCALL -e BPF_JIT -e SECCOMP_FILTER -e BINFMT_MISC -e KVM -e VETH -e BRIDGE -e NF_TABLES -e NFT_COMPAT -e IP_NF_IPTABLES -e IP6_NF_IPTABLES \
  -e IP_NF_IPTABLES_LEGACY -e NETFILTER_XTABLES_LEGACY -e NTSYNC -e IKCONFIG -e IKCONFIG_PROC -e ZRAM -e ZRAM_BACKEND_ZSTD -e ZRAM_BACKEND_LZ4 -e CRYPTO_ZSTD -e ZSWAP -e SYSVIPC -e POSIX_MQUEUE -e DEVTMPFS -e TMPFS_XATTR -e TMPFS_POSIX_ACL
# Android apps (Waydroid)
c -e ANDROID_BINDER_IPC -e ANDROID_BINDERFS --set-str ANDROID_BINDER_DEVICES "binder,hwbinder,vndbinder" -e NF_NAT -e NF_TABLES_IPV4 -e NF_TABLES_IPV6 -e NF_TABLES_INET \
  -e NFT_CT -e NFT_NAT -e NFT_MASQ -e NFT_REJECT -e NFT_FIB_IPV4 -e IP_NF_NAT -e IP_NF_MANGLE -e NETFILTER_XT_TARGET_MASQUERADE -e NETFILTER_XT_TARGET_CHECKSUM -e PSI
# ChromiumOS still uses version 1 control groups
c -e CPUSETS_V1 -e MEMCG_V1 -e CGROUP_V1 -e AUDIT -e AUDITSYSCALL -e RT_GROUP_SCHED -d RT_GROUP_SCHED
make -s O="$out" olddefconfig
make -s O="$out" -j"$(nproc)" Image modules 2>&1 | tail -40
rel=$(make -s O="$out" kernelrelease)
make -s O="$out" INSTALL_MOD_PATH=/ modules_install
cp "$out/arch/arm64/boot/Image" "/boot/vmlinuz-$rel"; cp "$out/.config" "/boot/config-$rel"
rm -rf "$out"   # the build tree is over 1 GB
ls -lh "/boot/vmlinuz-$rel"; du -sh "/lib/modules/$rel"
