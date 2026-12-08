#!/bin/bash
# Runs on ARM Linux (GitHub does it: .github/workflows/mac.yml). Builds Foxbat's kernel for Macs from Gravity Linux's source, with what ChromiumOS needs.
# 16 KB pages, as Apple's chips need; Chrome gets 4 KB ones (P3S). Everything needed to start is built in: there is no initramfs.
# The graphics chip's driver is a module, so that a Mac it doesn't work on can start without it (module_blacklist=gravity).
# The kernel keeps the speakers silent unless beatdropd is there to protect them: see mac-sound.
# Left out for now: Apple's display driver, as it has no mouse pointer that ChromiumOS can use.
# Parts are written in Rust: needs bindgen, clang, and Rust's library source (RUST_LIB_SRC, if rustc doesn't come with it).
# Output: $DEST/boot/vmlinuz-RELEASE, $DEST/boot/j713-RELEASE.dtb, $DEST/lib/modules/RELEASE
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd) dest=${DEST:-}
ref=${1:-a00279d75c4448318965d13a3e123a81f4651698}
# bindgen needs to be told where clang is.
export LIBCLANG_PATH=${LIBCLANG_PATH:-$(ls -d /usr/lib/llvm/*/lib64/libclang.so 2>/dev/null | sort -V | tail -1 | xargs -r dirname)}
src=${GRAVITY_SRC:-/usr/foxbat/src/gravity} out=${KERNEL_OUT:-/usr/foxbat/tmp/kernel-mac}
if [ "$(cat $src/.foxbat-ref 2>/dev/null)" != "$ref" ]; then
	rm -rf $src; mkdir -p $src; curl -fsSL "https://codeload.github.com/GravityLinux/linux/tar.gz/$ref" | tar xz --strip-components=1 -C $src
fi
echo "$ref" > $src/.foxbat-ref
mkdir -p $out; cd $src
cp "$here/scripts/kernel-mac.config" $out/.config
c() { scripts/config --file $out/.config "$@"; }
each() { local how=$1 o; shift; for o; do c "$how" "$o"; done; }
c --set-str LOCALVERSION -foxbat-mac -d LOCALVERSION_AUTO -e EXPERT
each -e ARCH_APPLE ARM64_16K_PAGES ARM64_VA_BITS_47 ARM64_PER_PROCESS_PAGE_SIZE PM OF IOMMU_SUPPORT
each -d ARM64_VA_BITS_48 ARM64_VA_BITS_52 COMPAT MODVERSIONS RANDSTRUCT_FULL RANDSTRUCT_PERFORMANCE DRM_APPLE DRM_ADP DRM_VKMS
# Gravity's platform options
each -e APPLE_SART BLK_DEV_NVME NVME_CORE NVME_APPLE APPLE_DART APPLE_DOCKCHANNEL APPLE_MAILBOX APPLE_PMGR_MISC APPLE_RTKIT APPLE_RTKIT_HELPER APPLE_PMGR_PWRSTATE APPLE_AIC \
	APPLE_ADMAC APPLE_SIO APPLE_WATCHDOG WATCHDOG ARM_APPLE_M4_CPUIDLE ARM_APPLE_CPUIDLE ARM_APPLE_SOC_CPUFREQ COMMON_CLK_APPLE_NCO GPIO_MACSMC I2C_APPLE SPI SPI_APPLE SPMI SPMI_APPLE NVMEM_APPLE_SPMI NVMEM_APPLE_EFUSES \
	INPUT_MACSMC_INPUT MACSMC_POWER MFD_MACSMC POWER_RESET POWER_RESET_MACSMC RTC_DRV_MACSMC SENSORS_MACSMC_HWMON HWMON PINCTRL GPIOLIB PINCTRL_APPLE_GPIO PWM PWM_APPLE HID HID_APPLE HID_MAGICMOUSE HID_DOCKCHANNEL HID_MULTITOUCH \
	PHY_APPLE_ATC RESET_APPLE_CIO TYPEC TYPEC_TPS6598X TYPEC_SN201202X USB_ROLE_SWITCH USB_GADGET USB_DWC3 USB_DWC3_DUAL_ROLE USB_DWC3_APPLE USB_XHCI_PLATFORM USB_ULPI_BUS USB4 USB4_APPLE_SOC \
	PCIE_APPLE PCI_MSI DRM_SIMPLEDRM FB_SIMPLE BACKLIGHT_CLASS_DEVICE SERIAL_SAMSUNG SERIAL_SAMSUNG_CONSOLE EFI EFI_STUB VMAP_PFN SUSPEND
# M1 and M2 Macs: the keyboard and trackpad of laptops, and the sockets of desktops
each -e SPI_HID_APPLE_CORE SPI_HID_APPLE_OF APPLE_M1_CPU_PMU USB_XHCI_PCI_ASMEDIA
each -m TIGON3 AQTION
each -e NET_VENDOR_BROADCOM NET_VENDOR_AQUANTIA
# Wi-Fi and Bluetooth, and network adapters on USB
each -e WLAN WIRELESS
each -m CFG80211 MAC80211 BRCMFMAC BT BT_HCIBCM4377 BT_HCIMT793B CENTAURI USB_USBNET USB_NET_AX88179_178A USB_RTL8152 USB_NET_CDCETHER USB_NET_CDC_NCM
each -e WLAN_VENDOR_BROADCOM BRCMFMAC_PCIE BT_BRCMEXT RFKILL
# Sound: speakers, headphones and microphones. ALOOP carries ChromiumOS's sound to beatdropd.
each -e SND SND_SOC SND_SOC_APPLE_SPEAKER_SAFETY SND_SOC_APPLE_MCA SND_DMAENGINE_PCM IIO
each -m SND_SOC_APPLE_MACAUDIO SND_SOC_APPLE_AOP_AUDIO APPLE_AOP SND_SOC_TAS2764 SND_SOC_TAS2770 SND_SOC_CS42L83 SND_SOC_CS42L84 SND_ALOOP
# Graphics
each -e RANDSTRUCT_NONE RUST IOMMU_IO_PGTABLE_APPLE_UAT APPLE_PMP_REPORT DMA_SHARED_BUFFER SYNC_FILE
c -m DRM_GRAVITY
# What happens while starting can be shown on the screen (see grub.cfg). There's no VT, so nothing else would show it.
each -e EFI_EARLYCON DRM_CLIENT_LOG DRM_PANIC
# ChromiumOS knows how to draw on a fixed list of displays. This one, the firmware's, works the same way as one it knows.
sed -i 's/^#define DRIVER_NAME\t"simpledrm"/#define DRIVER_NAME\t"vkms"/' drivers/gpu/drm/sysfb/simpledrm.c
# It also needs to take pictures with transparency, as Chrome's are, and ignore the transparency.
python3 - <<'P'
f = "drivers/gpu/drm/sysfb/drm_sysfb_modeset.c"; s = open(f).read()
if "foxbat" not in s:
    for old, new in (("\t\tDRM_FORMAT_XRGB8888,\n\t};", "\t\tDRM_FORMAT_XRGB8888,\n\t\tDRM_FORMAT_ARGB8888, /* foxbat */\n\t};"),
                     ("\tif (src_format == dst_format) {\n\t\treturn drm_sysfb_memcpy;", "\tif (src_format == DRM_FORMAT_ARGB8888 && dst_format != src_format)\n\t\tsrc_format = DRM_FORMAT_XRGB8888;\n\tif (src_format == dst_format) {\n\t\treturn drm_sysfb_memcpy;")):
        assert s.count(old) == 1, old
        s = s.replace(old, new)
    open(f, "w").write(s)
P
# And a mouse cursor, which these screens don't have. A screen whose size in mm is known is a laptop's own, so Chrome makes things the right size.
cp "$here/rootfs/usr/src/foxbat/simpledrm-cursor.h" drivers/gpu/drm/sysfb/foxbat-cursor.h
python3 - <<'P'
f = "drivers/gpu/drm/sysfb/simpledrm.c"; s = open(f).read()
if "foxbat" not in s:
    for old, new in (("static const struct drm_plane_helper_funcs simpledrm_primary_plane_helper_funcs = {\n\tDRM_SYSFB_PLANE_HELPER_FUNCS,\n",
                      '#include "foxbat-cursor.h"\n\nstatic const struct drm_plane_helper_funcs simpledrm_primary_plane_helper_funcs = {\n\tDRM_SYSFB_PLANE_HELPER_FUNCS,\n'
                      "\t.atomic_update = foxbat_plane_update,\n\t.atomic_disable = foxbat_plane_disable,\n"),
                     ("\tDRM_SYSFB_CRTC_FUNCS,\n", "\tDRM_SYSFB_CRTC_FUNCS,\n\t.cursor_set = foxbat_cursor_set,\n\t.cursor_move = foxbat_cursor_move,\n"),
                     ("DRM_MODE_CONNECTOR_Unknown)", "width_mm ? DRM_MODE_CONNECTOR_eDP : DRM_MODE_CONNECTOR_Unknown)")):
        assert s.count(old) == 1, old
        s = s.replace(old, new)
    open(f, "w").write(s)
P
# Programs can't reach the hardware directly. ChromiumOS's flashrom looked for a Chromebook's firmware chip that way, and an M4 Mac
# answers with an error the kernel can't recover from, so it restarted (see mac-init). Nothing in Foxbat needs it.
each -d DEVMEM DEVPORT
make -s O=$out olddefconfig
for o in ARCH_APPLE ARM64_PER_PROCESS_PAGE_SIZE ARM64_16K_PAGES NVME_APPLE APPLE_DART HID_DOCKCHANNEL SPI_HID_APPLE_OF TIGON3 PCIE_APPLE USB_DWC3_APPLE DRM_SIMPLEDRM BRCMFMAC MFD_MACSMC EXT4_FS DM_CRYPT VFAT_FS PINCTRL_APPLE_GPIO APPLE_PMGR_PWRSTATE SPMI_APPLE PHY_APPLE_ATC VIRTIO_BLK RUST DRM_GRAVITY SND_SOC_APPLE_SPEAKER_SAFETY SND_SOC_APPLE_MACAUDIO SND_SOC_APPLE_AOP_AUDIO SND_SOC_CS42L84 SND_ALOOP EFI_EARLYCON DRM_CLIENT_LOG; do
	grep -q "^CONFIG_$o=[ym]" $out/.config || { echo "NOT SET: $o"; bad=1; }
done
if grep -q "^CONFIG_DEVMEM=y" $out/.config; then echo "STILL SET: DEVMEM"; bad=1; fi
[ -z "${bad:-}" ] || exit 1
[ "${2:-}" = check ] && exit
make -s O=$out -j"$(nproc)" Image modules apple/t8132-j713.dtb > $out/log 2>&1 || { grep -nE "error|Error" $out/log | head -40; tail -30 $out/log; exit 1; }
rel=$(make -s O=$out kernelrelease)
mkdir -p "$dest/boot"
make -s O=$out INSTALL_MOD_PATH="$dest/" INSTALL_MOD_STRIP=1 modules_install
rm -f "$dest/lib/modules/$rel"/{build,source}
cp $out/arch/arm64/boot/Image "$dest/boot/vmlinuz-$rel"; cp $out/.config "$dest/boot/config-$rel"
cp $out/arch/arm64/boot/dts/apple/t8132-j713.dtb "$dest/boot/j713-$rel.dtb"
[ -n "${KEEP:-}" ] || rm -rf $out
ls -lh "$dest"/boot/*$rel*; du -sh "$dest/lib/modules/$rel"
