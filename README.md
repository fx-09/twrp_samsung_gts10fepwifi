# [RECOVERY][UNOFFICIAL][16.0] YARP (Yet Another Recovery Project) for Galaxy Tab S10 FE+ Wi-Fi (SM-X620 / gts10fepwifi)

> **Language:** **English** | [Tiếng Việt](./README.vi.md)

> [!CAUTION]
> **Back up your data before flashing.** Unlocking the bootloader and flashing custom recovery images voids your warranty and carries risk of data loss or soft/hard bricks. If you flash this, you are responsible for your own device — make sure you already know the hardware key combos for Download Mode and Recovery before proceeding.

Device tree for YARP (`twrp-16.0` / LVGL `gui2`) targeting the **Samsung Galaxy Tab S10 FE+ Wi-Fi (`SM-X620`)**.

Recovery lives inside `vendor_boot` under a Virtual A/B layout, and OneUI 7 uses FBE v2 with `wrappedkey_v0`, Weaver AIDL v2, and Samsung DDP (`dyndata`). Everything in this tree has been tested on the actual tablet, including unlocking User 0 CE / `/sdcard` without formatting `/data`.

---

## Device Info

| Item | Details |
|---|---|
| **Device** | Samsung Galaxy Tab S10 FE+ Wi-Fi |
| **Model / Codename** | `SM-X620` / `gts10fepwifi` |
| **SoC** | Samsung Exynos 1580 (`s5e8855` / `erd8855`) |
| **Firmware Base** | OneUI 7 (Android 15) — Kernel 6.6.x (4K page-size GKI) |
| **Partition Scheme** | Virtual A/B, recovery in `vendor_boot` (`BOARD_MOVE_RECOVERY_RESOURCES_TO_VENDOR_BOOT := true`) |
| **Display** | 1800×2880 @ 90 Hz (`RGBX_8888`, Novatek NT36532E BOE/CSOT) |
| **Touch / Pen** | Novatek TDDI (`novatek_ts_nt36523.ko` in `vendor_dlkm`) + Wacom EMR (`w9021`) |
| **Encryption Stack** | FBE v2 + Metadata Encryption (`wrappedkey_v0`) + TEEgris + VaultKeeper + KeyMint AIDL v3 + Weaver (`hermesd`) + Samsung DDP (`dyndata`) |

---

## Working

- **Direct boot into YARP**: Boots straight into recovery without `KP` reboot loops or Download Mode kicks.
- **Landscape `2880×1800` @ 90 Hz**:
  - `TW_ROTATION := 90` with `devfreq_disp`/`mif`/`int` min frequencies locked in `on boot` (eliminates DSI underruns and white horizontal flashes).
  - Tiled `16×16` + ARM64 NEON `4×4` rotated blit in `twrpminui`, lazy recording shadow buffer, and full-frame LVGL draw buffer for smooth animations.
  - Height-capped splash screen so the loading bar stays below the YARP logo.
- **`/data` and `/sdcard` Decryption (No Format Data)**:
  - Remounts F2FS `/data` with `inlinecrypt`, unlocks DE keys, brings up all 7 Samsung/Android crypto services, and builds `userdata-ddp` (`sda53` + `dyndata`, `219,013,120` sectors) underneath `dm-default-key` so `persistent.sqlite` and User 0 CE unlock cleanly with your OneUI PIN.
- **Touchscreen & Screen Wake**:
  - Loads only `novatek_ts_nt36523.ko` from `vendor_dlkm`, waits for `/dev/input/event*` (`ABS_MT_POSITION_X`) before leaving the splash screen, and keeps touch active after screen off/on (`TW_NO_SCREEN_BLANK := true`).
- **ADB Root, MTP, Fastbootd, Backup/Restore**
- **Magisk Fix**: Keeps `scsi_mod.scan=sync` in cmdline and bootconfig so OneUI boots do not trigger *"Requires Additional Setup"* in Magisk.

---

## Known Issues

- **No Vibration**: **Hardware limitation.** The Wi-Fi `SM-X620` has no physical vibration motor (`cmd vibrator_manager list` reports `No vibrator found` on OneUI). `TW_NO_HAPTICS := true` is set so button presses do not waste time scanning `/dev/input/event*`.
- **4K Kernel Only**: Targets the standard 4K-page GKI kernel (`BOARD_KERNEL_PAGESIZE := 2048` header v4, `prebuilts/dlkm/vendor_ramdisk_dlkm.cpio.lz4`), not the 16K developer option fragment.

---

## Requirements

- **Unlocked bootloader** (OEM Unlock enabled) with **RMM / KG status = Normal** (do not flash on Prenormal).
- **Disabled `vbmeta.img` (AVB disabled / flag 4)** flashed with `vendor_boot`. Stock `vbmeta` verifies `vendor_boot` and will bootloop or show a Security Error if left untouched.
- Know your button combos:
  - **Download Mode**: Hold `Vol Up + Vol Down` while plugging in USB.
  - **Recovery**: Hold `Vol Up + Power` while plugging in USB.
  - **Force Reboot**: Hold `Vol Down + Power`.
- Odin (Windows / Linux), `fastboot`, or root ADB.

---

## Installation

### Method 1: Odin

1. Pack `vendor_boot.img` (along with a disabled `vbmeta.img` if AVB is not already disabled) into a GNU tar (`.tar` with `ustar  \0` header).
2. Boot into **Download Mode**.
3. Load the `.tar` into **AP** in Odin and click Start.
4. **Hold `Volume Up + Power` (USB connected) as soon as the screen goes black to reboot**, so you enter recovery before OneUI boots.
5. Wait briefly on the splash screen for `novatek_ts_nt36523.ko` to register, then enter your OneUI PIN to unlock `/sdcard`.

### Method 2: Fastbootd / Bootloader

```bash
fastboot flash vendor_boot vendor_boot.img
fastboot reboot recovery
```

### Method 3: Root ADB

Check your active slot (`getprop ro.boot.slot_suffix`), then flash `vendor_boot_a` (or `_b`):

```bash
adb push vendor_boot.img /tmp/vendor_boot.img
adb shell "su -c 'dd if=/tmp/vendor_boot.img of=/dev/block/by-name/vendor_boot_a bs=4096 conv=fsync && sync'"
adb reboot recovery
```

---

## Building from Source

Manifest: [`TWRP-Test/platform_manifest_twrp_aosp`](https://github.com/TWRP-Test/platform_manifest_twrp_aosp) (branch `twrp-16.0`).

### 1. Sync manifest and clone the device tree

```bash
mkdir -p twrp && cd twrp
repo init --depth=1 -u https://github.com/TWRP-Test/platform_manifest_twrp_aosp.git -b twrp-16.0
repo sync -c -j$(nproc) --force-sync --no-clone-bundle --no-tags

git clone <this-repo-url> device/samsung/gts10fepwifi
```

### 2. Apply the out-of-tree patches

This build relies on patches across `system/vold` and `bootable/recovery`. Details are listed in [patch/README.md](./patch/README.md).

```bash
git -C system/vold apply device/samsung/gts10fepwifi/patch/0001-system-vold-keystore-backup-fallback.patch
git -C system/vold apply device/samsung/gts10fepwifi/patch/0003-system-vold-fscrypt-wrappedkey-retry-and-log.patch
git -C system/vold apply device/samsung/gts10fepwifi/patch/0005-system-vold-samsung-ddp-dyndata.patch

git -C bootable/recovery apply device/samsung/gts10fepwifi/patch/0002-bootable-recovery-fbdev-unused-blank.patch
git -C bootable/recovery apply device/samsung/gts10fepwifi/patch/0004-bootable-recovery-ensure-inlinecrypt-remount.patch
git -C bootable/recovery apply device/samsung/gts10fepwifi/patch/0006-bootable-recovery-fast-rotated-blit.patch
git -C bootable/recovery apply device/samsung/gts10fepwifi/patch/0007-bootable-recovery-gui2-display-perf.patch
git -C bootable/recovery apply device/samsung/gts10fepwifi/patch/0008-bootable-recovery-splash-landscape-layout.patch
git -C bootable/recovery apply device/samsung/gts10fepwifi/patch/0009-bootable-recovery-fast-module-load-and-touch-ready.patch
```

### 3. Compile `vendor_boot.img`

```bash
export ALLOW_MISSING_DEPENDENCIES=true
. build/envsetup.sh
lunch twrp_gts10fepwifi-bp2a-eng
mka vendorbootimage -j$(nproc)
```

> [!IMPORTANT]
> On incremental builds after modifying `twrpminui` or `BoardConfig.mk` (`TW_ROTATION`, `TW_NO_HAPTICS`, etc.), make sure `out/target/product/gts10fepwifi/recovery/root/system/lib64/libtwrpminui.so` was updated to match `out/target/product/gts10fepwifi/system/lib64/libtwrpminui.so`. If it stayed stale, delete the copy in `recovery/root/system/lib64/` and repack.

Output path: `out/target/product/gts10fepwifi/vendor_boot.img`

---

## Documentation

- [Patch Index](./patch/README.md)
- [Samsung DDP (`dyndata`) Reverse Engineering Notes](./patch/SAMSUNG_DDP_RE_NOTES.md)

---

## Credits

- **TeamWin / TWRP-Test** for `platform_manifest_twrp_aosp` (`twrp-16.0`) and YARP (`gui2`).
- **Samsung** for stock firmware blobs and kernel sources.
- **Maintainer**: `@fx-09`
