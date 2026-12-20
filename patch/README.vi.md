# Các bản vá ngoài tree (SM-X620 / gts10fepwifi)

> **Ngôn ngữ:** [English](./README.md) | **Tiếng Việt**
>
> Quay lại [README Device Tree](../README.vi.md)

Thư mục này lưu toàn bộ các patch chỉnh sửa ngoài `device/samsung/gts10fepwifi` (`system/vold` và `bootable/recovery`) trên nền `TWRP-Test/platform_manifest_twrp_aosp` (`twrp-16.0`), để khi `repo sync` lại cây source mới có thể áp dụng đúng lại từng thay đổi.

---

## Danh sách Patch

1. **`0001-system-vold-keystore-backup-fallback.patch`**
   - **Repo áp dụng**: `system/vold` (`KeystoreInfo.cpp`)
   - **Mục đích**: Trên OneUI 7 / Android 15 (`SM-X620`), `sqlite3_backup` trong `KeystoreInfo::backupDatabase()` có thể lỗi khi sao lưu `/data/misc/keystore/persistent.sqlite` sang `/tmp/misc/keystore/persistent.sqlite`, để lại file 0 byte và khiến `Decrypt_User(0)` báo sai mật khẩu. Patch thêm nhánh fallback copy nhị phân trực tiếp (kèm `-wal` và `-shm` nếu có) khi SQLite backup thất bại.

2. **`0002-bootable-recovery-fbdev-unused-blank.patch`**
   - **Repo áp dụng**: `bootable/recovery` (`twrpminui/graphics_fbdev.cpp`)
   - **Mục đích**: Khi bật `TW_NO_SCREEN_BLANK := true` trong `BoardConfig.mk` (giữ cảm ứng Novatek TDDI hoạt động sau khi tắt/bật màn hình) mà không đặt `TW_BRIGHTNESS_PATH` riêng, tham số `blank` trong `MinuiBackendFbdev::Blank(bool blank)` gây lỗi biên dịch `-Werror,-Wunused-parameter`. Patch thêm `(void)blank;`.

3. **`0003-system-vold-fscrypt-wrappedkey-retry-and-log.patch`**
   - **Repo áp dụng**: `system/vold` (`FsCrypt.cpp`, `KeyUtil.cpp`)
   - **Mục đích**: Sửa lỗi upstream trong `fscrypt_initialize_systemwide_keys()` ở nhánh retry `wrappedkey` (đảo nhầm biến cục bộ `options.use_hw_wrapped_key` thay vì `s_data_options.use_hw_wrapped_key` dùng sau `goto install`), đồng thời in mã lỗi `errno` từ `exportWrappedStorageKey` / `FS_IOC_ADD_ENCRYPTION_KEY` ra `/tmp/recovery.log`.

4. **`0004-bootable-recovery-ensure-inlinecrypt-remount.patch`**
   - **Repo áp dụng**: `bootable/recovery` (`partition.cpp`)
   - **Mục đích**: Trên kernel Exynos 1580 (`SM-X620`), lần `mount()` F2FS đầu tiên lên `/dev/block/mapper/userdata` bị mất cờ `inlinecrypt` trong `/proc/mounts`, khiến `FS_IOC_ADD_ENCRYPTION_KEY` (`wrapped=1`) trả về `errno=95 (EOPNOTSUPP)`. Patch thực hiện `MS_REMOUNT` với `"inlinecrypt"` ngay sau khi mount F2FS nếu `mount_options_` có `inlinecrypt`.

5. **`0005-system-vold-samsung-ddp-dyndata.patch`**
   - **Repo áp dụng**: `system/vold` (`MetadataCrypt.cpp`)
   - **Mục đích**: OneUI 7 (`SM-X620`) dùng Samsung DDP (Dynamic Data Partition), nối thêm logical partition `dyndata` (`dm-7` trên `super`, `12,845,056` sector / ~6.57 GB) nối tiếp sau `userdata` (`sda53`, `206,168,064` sector) tạo thành block device `219,013,120` sector bên dưới `dm-default-key`. Bản AOSP mặc định chỉ bọc `sda53`, làm thiếu 6.57 GB cuối của F2FS (`sector=217284496 > limit=206168064` -> `-EIO` khi đọc `persistent.sqlite`, gây lỗi `"Wrong credential"` và lỗi F2FS lúc boot). Patch tạo thiết bị `dm-linear` `userdata-ddp` ghép `sda53` + `dyndata` trước khi tạo `DmTargetDefaultKey` cho `userdata`.
   - **Ghi chú kỹ thuật**: [SAMSUNG_DDP_RE_NOTES.vi.md](./SAMSUNG_DDP_RE_NOTES.vi.md)

6. **`0006-bootable-recovery-fast-rotated-blit.patch`**
   - **Repo áp dụng**: `bootable/recovery` (`twrpminui/graphics.cpp`)
   - **Mục đích**: Với `TW_ROTATION := 90` (`GRRotation::RIGHT`), `gr_blit_raw()` rơi vào vòng lặp từng pixel, gọi hàm ngoài TU `ROTATION_X_DISP()`/`ROTATION_Y_DISP()` hai lần mỗi pixel và ghi rải từng byte dọc theo stride lớn khiến animation trên màn `2880×1800` bị khựng. Patch thêm đường `blit_raw_sideways32()` dùng block cache `16×16` và chuyển vị `4×4` bằng ARM64 NEON (`vqtbl1q_u8` + `vtrn1q`/`vtrn2q`) cho 32-bpp `RGBA8888`/`RGBX8888`/`BGRA8888`.

7. **`0007-bootable-recovery-gui2-display-perf.patch`**
   - **Repo áp dụng**: `bootable/recovery` (`gui2/gui2_display.cpp`)
   - **Mục đích**: `gui2_display_init()` luôn cấp phát `recording_shadow_buffer` (`20.7 MB`) và `memcpy` trên mọi `flush_cb` ngay cả khi không quay màn hình, đồng thời giới hạn chiều cao draw buffer của LVGL ở `480` dòng (phải render 4 pass mỗi khung hình `2880×1800`). Patch chuyển `recording_shadow_buffer` sang cấp phát lười theo `is_recording()` và nâng LVGL draw buffer lên toàn khung hình (fallback 480 dòng nếu thiếu bộ nhớ).

8. **`0008-bootable-recovery-splash-landscape-layout.patch`**
   - **Repo áp dụng**: `bootable/recovery` (`gui2/shell/splash.cpp`)
   - **Mục đích**: Trên màn ngang `2880×1800`, `create_logo()` chỉ scale theo `78%` chiều rộng mà không giới hạn chiều cao, làm logo YARP cao ~`1950 px` và đè lên thanh load tại `y = 63%`. Đồng thời `dismiss_splash()` giữ `view->root` clickable suốt quá trình fade-out khiến các chạm đầu tiên bị nuốt. Patch giới hạn scale theo `36%` chiều cao, bóp chiều rộng thanh load và đặt `clickable = false` ngay khi bắt đầu ẩn splash.

9. **`0009-bootable-recovery-fast-module-load-and-touch-ready.patch`**
   - **Repo áp dụng**: `bootable/recovery` (`kernel_module_loader.cpp`, `twrp.cpp`)
   - **Mục đích**: `CopyModulesToTmpfs()` copy toàn bộ hơn 100 file `.ko` trong `/vendor_dlkm/lib/modules` sang `/tmp` dù chỉ yêu cầu `novatek_ts_nt36523.ko`, và `DecryptPage()` chuyển sang màn hình nhập PIN trước khi `/dev/input/event*` kịp đăng ký xong sau lúc nạp firmware SPI, gây trễ cảm ứng vài giây đầu. Patch lọc theo `modules.dep` để chỉ copy các module cần thiết kèm dependency và thêm `WaitForTouchInputReady(3000)` trước khi gọi `hooks->decrypt()`.

10. **`0010-bootable-recovery-persist-settings-on-metadata-and-utc7.patch`**
    - **Repo áp dụng**: `bootable/recovery` (`variables.h`, `infomanager.cpp`, `data.cpp`, `gui2/gui2.cpp`)
    - **Mục đích**: Trên `SM-X620`, `/mnt/vendor/persist` chỉ là thư mục RAM (`tmpfs`) vì `fstab.s5e8855` không có phân vùng `persist`, nên `.twrp_settings` (screen timeout, độ sáng, múi giờ...) bị mất sau mỗi lần reboot và quay về `CST6CDT` (`UTC-6`). Patch chuyển `TW_PERSIST_ROOT` sang `/metadata` (phân vùng `f2fs` không mã hóa, mount `rw,sync`), đảm bảo tạo `TW_PERSIST_DIR` và gọi `fflush()` + `fsync()` trong `InfoManager::SaveValues()`, đồng thời đặt múi giờ mặc định về `THAIST-7` (`UTC+7`).

---

## Cách áp dụng lại sau khi `repo sync` mới

Chạy tại thư mục gốc cây source TWRP:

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
