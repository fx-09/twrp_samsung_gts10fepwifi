# [RECOVERY][UNOFFICIAL][16.0] YARP (Yet Another Recovery Project) cho Galaxy Tab S10 FE+ Wi-Fi (SM-X620 / gts10fepwifi)

> **Ngôn ngữ:** [English](./README.md) | **Tiếng Việt**

> [!CAUTION]
> **Nhớ sao lưu dữ liệu trước khi flash.** Việc mở khoá bootloader và flash recovery ngoài sẽ làm mất bảo hành và luôn có rủi ro mất dữ liệu hoặc brick máy. Làm theo hướng dẫn này đồng nghĩa với việc bạn tự chịu trách nhiệm cho thiết bị của mình — hãy chắc chắn là bạn đã thuộc tổ hợp phím cứng vào Download Mode và Recovery trước khi đụng tay vào máy.

Device tree YARP (`twrp-16.0` / LVGL `gui2`) cho **Samsung Galaxy Tab S10 FE+ Wi-Fi (`SM-X620`)**.

Trên máy này, recovery nằm chung trong `vendor_boot` theo chuẩn Virtual A/B, còn OneUI 7 sử dụng FBE v2 kết hợp `wrappedkey_v0`, Weaver AIDL v2 và Samsung DDP (`dyndata`). Toàn bộ cấu hình và các bản vá trong repo đều đã được kiểm chứng trực tiếp trên máy thật, bao gồm giải mã `/sdcard` **mà không cần format `/data`**.

---

## Thông số thiết bị

| Hạng mục | Chi tiết |
|---|---|
| **Thiết bị** | Samsung Galaxy Tab S10 FE+ Wi-Fi |
| **Mã máy / Codename** | `SM-X620` / `gts10fepwifi` |
| **SoC** | Samsung Exynos 1580 (`s5e8855` / `erd8855`) |
| **Nền tảng Firmware** | OneUI 7 (Android 15) — Kernel 6.6.x (GKI 4K page-size) |
| **Sơ đồ phân vùng** | Virtual A/B, recovery nằm trong `vendor_boot` (`BOARD_MOVE_RECOVERY_RESOURCES_TO_VENDOR_BOOT := true`) |
| **Màn hình** | 1800×2880 @ 90 Hz (`RGBX_8888`, panel Novatek NT36532E BOE/CSOT) |
| **Cảm ứng / Bút** | Novatek TDDI (`novatek_ts_nt36523.ko` trong `vendor_dlkm`) + Wacom EMR (`w9021`) |
| **Hệ thống mã hoá** | FBE v2 + Metadata Encryption (`wrappedkey_v0`) + TEEgris + VaultKeeper + KeyMint AIDL v3 + Weaver (`hermesd`) + Samsung DDP (`dyndata`) |

---

## Những gì hoạt động

- **Boot thẳng vào YARP**: Vào recovery ngay từ lần đầu, không còn bootloop KP hay tự văng về Download Mode.
- **Giao diện ngang `2880×1800` @ 90 Hz**:
  - Xoay ngang `TW_ROTATION := 90` kèm đặt mức xung sàn cho `devfreq_disp`/`mif`/`int` trong `on boot` (khắc phục hoàn toàn lỗi DSI underrun gây chớp sọc trắng).
  - Bổ sung blit xoay tile `16×16` + ARM64 NEON `4×4` trong `twrpminui`, cấp phát lười recording shadow buffer và dùng LVGL draw buffer toàn khung hình để animation mượt hơn.
  - Giới hạn chiều cao logo trên splash screen để thanh load không chèn lên chữ YARP.
- **Giải mã `/data` và `/sdcard` (Không cần Format Data)**:
  - Remount F2FS `/data` với cờ `inlinecrypt`, mở khoá DE, khởi chạy đủ 7 service crypto của Samsung/Android và tự dựng `userdata-ddp` (`sda53` + `dyndata`, `219,013,120` sectors) bên dưới `dm-default-key` để đọc trọn vẹn `persistent.sqlite` và giải mã User 0 CE bằng PIN OneUI.
- **Cảm ứng & Tắt/Bật màn hình**:
  - Chỉ nạp đúng `novatek_ts_nt36523.ko` từ `vendor_dlkm`, chờ node `/dev/input/event*` (`ABS_MT_POSITION_X`) đăng ký xong trước khi tắt splash, và giữ cảm ứng hoạt động bình thường sau khi tắt/bật màn hình (`TW_NO_SCREEN_BLANK := true`).
- **ADB Root, MTP, Fastbootd, Backup/Restore**
- **Sửa lỗi Magisk**: Giữ sẵn `scsi_mod.scan=sync` trong cmdline và bootconfig để khi boot về OneUI không bị Magisk báo *"Yêu cầu thiết lập bổ sung"*.

---

## Hạn chế hiện tại

- **Cố định xoay ngang (`90°`)**: YARP `gui2` hiện chưa hỗ trợ tự xoay theo cảm biến gyro hay nút khoá xoay màn hình, nên giao diện giữ cố định theo chiều ngang (`2880×1800`).
- **Không có rung (Vibration)**: **Đây là giới hạn phần cứng.** Bản Wi-Fi `SM-X620` không được trang bị motor rung vật lý (`cmd vibrator_manager list` trên OneUI trả về `No vibrator found`). Cờ `TW_NO_HAPTICS := true` được bật để tránh việc bấm nút bị khựng do quét `/dev/input/event*`.
- **Chỉ dùng cho kernel 4K**: Hướng tới kernel GKI 4K chuẩn (`BOARD_KERNEL_PAGESIZE := 2048` header v4, `prebuilts/dlkm/vendor_ramdisk_dlkm.cpio.lz4`), không áp dụng cho bản 16K page-size.

---

## Yêu cầu

- Đã **mở khoá Bootloader (OEM Unlock)** và trạng thái **RMM / KG là Normal** (không flash khi RMM đang Prenormal).
- Đã flash **`vbmeta.img` tắt AVB (flag 4)** đi kèm `vendor_boot`. `vbmeta` gốc kiểm tra chữ ký của `vendor_boot` nên sẽ gây bootloop hoặc Security Error nếu chưa vô hiệu hoá.
- Biết trước các tổ hợp phím cứng:
  - **Download Mode**: Giữ `Vol Up + Vol Down` lúc cắm cáp USB.
  - **Recovery**: Giữ `Vol Up + Power` lúc cắm cáp USB.
  - **Ép reboot**: Giữ `Vol Down + Power`.
- Odin (Windows / Linux), `fastboot`, hoặc ADB có quyền root.

---

## Hướng dẫn Flash

### Cách 1: Odin

1. Đóng gói `vendor_boot.img` (cùng với `vbmeta.img` flag 4 nếu máy chưa tắt AVB) thành file `.tar` chuẩn GNU tar (magic `ustar  \0`).
2. Đưa máy vào **Download Mode**.
3. Chọn file `.tar` ở mục **AP** trong Odin rồi nhấn Start.
4. **Ngay khi màn hình tắt để khởi động lại, giữ liền `Volume Up + Power` (có cắm USB)** để vào thẳng recovery trước khi OneUI boot.
5. Chờ ngắn ở màn hình splash cho driver `novatek_ts_nt36523.ko` khởi tạo xong rồi nhập PIN OneUI để mở khoá `/sdcard`.

### Cách 2: Fastbootd / Bootloader

```bash
fastboot flash vendor_boot vendor_boot.img
fastboot reboot recovery
```

### Cách 3: ADB Root

Kiểm tra slot đang hoạt động (`getprop ro.boot.slot_suffix`), rồi flash vào `vendor_boot_a` (hoặc `_b`):

```bash
adb push vendor_boot.img /tmp/vendor_boot.img
adb shell "su -c 'dd if=/tmp/vendor_boot.img of=/dev/block/by-name/vendor_boot_a bs=4096 conv=fsync && sync'"
adb reboot recovery
```

---

## Tự Build từ Source

Manifest: [`TWRP-Test/platform_manifest_twrp_aosp`](https://github.com/TWRP-Test/platform_manifest_twrp_aosp) (nhánh `twrp-16.0`).

### 1. Sync source và clone device tree

```bash
mkdir -p twrp && cd twrp
repo init --depth=1 -u https://github.com/TWRP-Test/platform_manifest_twrp_aosp.git -b twrp-16.0
repo sync -c -j$(nproc) --force-sync --no-clone-bundle --no-tags

git clone <url-repo-nay> device/samsung/gts10fepwifi
```

### 2. Áp dụng 9 bản vá ngoài tree

Bản build này cần 9 patch cho `system/vold` và `bootable/recovery`. Mô tả chi tiết xem trong [patch/README.vi.md](./patch/README.vi.md).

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

### 3. Biên dịch `vendor_boot.img`

```bash
export ALLOW_MISSING_DEPENDENCIES=true
. build/envsetup.sh
lunch twrp_gts10fepwifi-bp2a-eng
mka vendorbootimage -j$(nproc)
```

> [!IMPORTANT]
> Khi build incremental sau lúc sửa `twrpminui` hoặc `BoardConfig.mk` (`TW_ROTATION`, `TW_NO_HAPTICS`, v.v.), nên kiểm tra để chắc chắn `out/target/product/gts10fepwifi/recovery/root/system/lib64/libtwrpminui.so` khớp với `out/target/product/gts10fepwifi/system/lib64/libtwrpminui.so`. Nếu bản trong `recovery/root/` bị cũ, hãy xoá đi rồi đóng gói lại.

File đầu ra: `out/target/product/gts10fepwifi/vendor_boot.img`

---

## Tài liệu kỹ thuật

- [Danh sách bản vá](./patch/README.vi.md)
- [Ghi chú Reverse Engineering Samsung DDP (`dyndata`)](./patch/SAMSUNG_DDP_RE_NOTES.vi.md)

---

## Ghi công

- **TeamWin / TWRP-Test** cho source `platform_manifest_twrp_aosp` (`twrp-16.0`) và YARP (`gui2`).
- **Samsung** cho stock firmware blobs và kernel source.
- **Maintainer**: `@fx-09`
