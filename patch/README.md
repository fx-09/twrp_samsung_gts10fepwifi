# Out-of-Tree Source Patches (SM-X620 / gts10fepwifi)

> **Language:** **English** | [Tiếng Việt](./README.vi.md)
>
> Back to [Device Tree README](../README.md)

This directory contains all source modifications outside `device/samsung/gts10fepwifi` (`system/vold` and `bootable/recovery`) against `TWRP-Test/platform_manifest_twrp_aosp` (`twrp-16.0`), so fresh `repo sync` checkouts can reproduce the exact same build.

---

## Patch List

1. **`0001-system-vold-keystore-backup-fallback.patch`**
   - **Repo**: `system/vold` (`KeystoreInfo.cpp`)
   - **Purpose**: On OneUI 7 / Android 15 (`SM-X620`), `sqlite3_backup` inside `KeystoreInfo::backupDatabase()` can fail when backing up `/data/misc/keystore/persistent.sqlite` to `/tmp/misc/keystore/persistent.sqlite`, leaving a 0-byte file and breaking `Decrypt_User(0)`. Adds a raw binary copy fallback (including `-wal` and `-shm` sidecars if present) when SQLite backup fails.

2. **`0002-bootable-recovery-fbdev-unused-blank.patch`**
   - **Repo**: `bootable/recovery` (`twrpminui/graphics_fbdev.cpp`)
   - **Purpose**: Setting `TW_NO_SCREEN_BLANK := true` in `BoardConfig.mk` (to prevent the Novatek TDDI panel from dropping touch across sleep/wake) without defining a separate `TW_BRIGHTNESS_PATH` triggers `-Werror,-Wunused-parameter` on `blank` in `MinuiBackendFbdev::Blank(bool blank)`. Adds `(void)blank;`.

3. **`0003-system-vold-fscrypt-wrappedkey-retry-and-log.patch`**
   - **Repo**: `system/vold` (`FsCrypt.cpp`, `KeyUtil.cpp`)
   - **Purpose**: Fixes an upstream `fscrypt_initialize_systemwide_keys()` bug where the `wrappedkey` retry branch flipped a local `options.use_hw_wrapped_key` variable instead of `s_data_options.use_hw_wrapped_key` used after `goto install`. Also logs the `errno` returned by `exportWrappedStorageKey` / `FS_IOC_ADD_ENCRYPTION_KEY` to `stderr` (`/tmp/recovery.log`).

4. **`0004-bootable-recovery-ensure-inlinecrypt-remount.patch`**
   - **Repo**: `bootable/recovery` (`partition.cpp`)
   - **Purpose**: On the Exynos 1580 kernel (`SM-X620`), the first F2FS `mount()` onto `/dev/block/mapper/userdata` drops the `inlinecrypt` flag from `/proc/mounts`, causing `FS_IOC_ADD_ENCRYPTION_KEY` (`wrapped=1`) to return `errno=95 (EOPNOTSUPP)`. Runs `MS_REMOUNT` with `"inlinecrypt"` right after mounting F2FS when `mount_options_` contains `inlinecrypt`.

5. **`0005-system-vold-samsung-ddp-dyndata.patch`**
   - **Repo**: `system/vold` (`MetadataCrypt.cpp`)
   - **Purpose**: OneUI 7 (`SM-X620`) uses Samsung DDP (Dynamic Data Partition), appending the `dyndata` logical partition (`dm-7` on `super`, `12,845,056` sectors / ~6.57 GB) directly after `userdata` (`sda53`, `206,168,064` sectors) to form a `219,013,120`-sector block device underneath `dm-default-key`. Stock AOSP `vold` only wraps `sda53`, truncating the last 6.57 GB of F2FS (`sector=217284496 > limit=206168064` -> `-EIO` on `persistent.sqlite`, breaking PIN decryption and causing F2FS recovery errors at boot). Builds a `dm-linear` device `userdata-ddp` (`sda53` + `dyndata`) before creating `DmTargetDefaultKey` for `userdata`.
   - **Technical notes**: [SAMSUNG_DDP_RE_NOTES.md](./SAMSUNG_DDP_RE_NOTES.md)

6. **`0006-bootable-recovery-fast-rotated-blit.patch`**
   - **Repo**: `bootable/recovery` (`twrpminui/graphics.cpp`)
   - **Purpose**: With `TW_ROTATION := 90` (`GRRotation::RIGHT`), `gr_blit_raw()` fell back to a per-pixel scalar loop calling out-of-line `ROTATION_X_DISP()`/`ROTATION_Y_DISP()` twice per pixel and scattering byte writes across a 7,200-byte stride, slowing down `2880×1800` UI animations. Adds `blit_raw_sideways32()` using `16×16` cache tiles and ARM64 NEON `4×4` transposes (`vqtbl1q_u8` + `vtrn1q`/`vtrn2q`) for 32-bpp `RGBA8888`/`RGBX8888`/`BGRA8888`.

7. **`0007-bootable-recovery-gui2-display-perf.patch`**
   - **Repo**: `bootable/recovery` (`gui2/gui2_display.cpp`)
   - **Purpose**: `gui2_display_init()` always allocated a `20.7 MB` `recording_shadow_buffer` and copied flushed areas on every `flush_cb` even when screen recording was disabled, while capping LVGL's draw buffer height at `480` rows (4 render passes per full frame at `2880×1800`). Makes the shadow buffer lazy based on `is_recording()` and increases the LVGL draw buffer to full frame height (falling back to `480` rows if allocation fails).

8. **`0008-bootable-recovery-splash-landscape-layout.patch`**
   - **Repo**: `bootable/recovery` (`gui2/shell/splash.cpp`)
   - **Purpose**: On `2880×1800` landscape, `create_logo()` scaled only against `78%` of screen width without checking height, making the YARP logo ~`1950 px` tall and overlapping the loading bar at `y = 63%`. `dismiss_splash()` also kept `view->root` clickable during the fade-out animation, blocking initial taps. Caps logo scale to `36%` of height, bounds the track width, and sets `clickable = false` immediately on dismiss.

9. **`0009-bootable-recovery-fast-module-load-and-touch-ready.patch`**
   - **Repo**: `bootable/recovery` (`kernel_module_loader.cpp`, `twrp.cpp`)
   - **Purpose**: `CopyModulesToTmpfs()` copied all 100+ `.ko` files from `/vendor_dlkm/lib/modules` to `/tmp` even when only `novatek_ts_nt36523.ko` was requested, and `DecryptPage()` switched to the PIN screen before `/dev/input/event*` registered after SPI firmware upload, causing a multi-second touch delay. Filters copied `.ko` files via `modules.dep` to requested modules + transitive dependencies, and adds `WaitForTouchInputReady(3000)` before `hooks->decrypt()`.

10. **`0010-bootable-recovery-persist-settings-on-metadata-and-utc7.patch`**
    - **Repo**: `bootable/recovery` (`variables.h`, `infomanager.cpp`, `data.cpp`, `gui2/gui2.cpp`)
    - **Purpose**: On `SM-X620`, `/mnt/vendor/persist` is only a volatile `tmpfs` directory (there is no `persist` partition in `fstab.s5e8855`), so `.twrp_settings` (screen timeout, brightness, timezone, etc.) was lost on every reboot and reverted to `CST6CDT` (`UTC-6`). Moves `TW_PERSIST_ROOT` to `/metadata` (unencrypted `f2fs` mounted `rw,sync`), ensures `TW_PERSIST_DIR` exists and calls `fflush()` + `fsync()` in `InfoManager::SaveValues()`, and sets default timezone to `THAIST-7` (`UTC+7`).

---

## Applying Patches After `repo sync`

Run from the root of the TWRP source tree:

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
git -C bootable/recovery apply device/samsung/gts10fepwifi/patch/0010-bootable-recovery-persist-settings-on-metadata-and-utc7.patch
```
