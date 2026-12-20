# Ghi chú Reverse Engineering Samsung DDP (`dyndata`) trên SM-X620

> **Ngôn ngữ:** [English](./SAMSUNG_DDP_RE_NOTES.md) | **Tiếng Việt**
>
> Quay lại [Danh sách Patch](./README.vi.md) · [README Device Tree](../README.vi.md)

Tài liệu này ghi lại kết quả dịch ngược các binary gốc của Samsung OneUI 7 / Android 15 (`/system/bin/vold`, `/system/lib64/libddp.so`, `/system/lib64/libfs_mgr.so`) trên **Samsung Galaxy Tab S10 FE+ Wi-Fi (`SM-X620`, `gts10fepwifi`, SoC Exynos 1580 / `s5e8855`, Virtual A/B)** để xác định cách **Samsung DDP (`dyndata`)** map `/data` và viết ra bản vá [`0005-system-vold-samsung-ddp-dyndata.patch`](./0005-system-vold-samsung-ddp-dyndata.patch).

---

## 1. Triệu chứng

Khi chạy YARP (`twrp-16.0`), khoá FBE Device Encrypted (DE) đã mở được và cả 7 service crypto (`tzdaemon`, `tzts_daemon`, `vaultkeeperd`, `vaultkeeper-service`, `keymint-service`, `gatekeeper-service`, `hermesd`, cùng `keystore2`) đều hoạt động bình thường, vào tới màn hình nhập PIN. Tuy nhiên:

1. **Giải mã User 0 Credential Encrypted (CE) luôn báo `"Wrong credential, try again"`** dù nhập đúng PIN của OneUI.
2. `/tmp/recovery.log` báo `KeystoreInfo::backupDatabase()` gặp lỗi `disk I/O error` khi sao lưu `/data/misc/keystore/persistent.sqlite`, và nhánh fallback copy nhị phân (`0001-system-vold-keystore-backup-fallback.patch`) cũng dính lỗi đọc file đúng tại file này.
3. Kernel `dmesg` ghi nhận đọc vượt giới hạn trên `dm-8` ngay lúc truy cập `persistent.sqlite`:
   ```text
   dm-8: rw=0, sector=217284496, nr_sectors = 8 limit=206168064
   ```
4. Lúc khởi động, `fsck.f2fs` thỉnh thoảng gặp `[ASSERT] Bad dentry` và `F2FS-fs (dm-8): Cannot recover all fsync data errno=-22`, gây bootloop KP 1–3 lần trước khi vào được recovery.

---

## 2. Phân tích kích thước Block Device & F2FS

Đối chiếu thông số thực tế đo trên YARP:

| Thiết bị | Đường dẫn | Sector (512B) | Block (4KB) | Dung lượng |
|---|---|---|---|---|
| `userdata` vật lý | `/dev/block/sda53` | `206,168,064` (`0x0c49e000`) | `25,771,008` | ~105.55 GB |
| Logical `dyndata` | `/dev/block/dm-7` (trên `sda46` / `super`) | `12,845,056` | `1,605,632` | ~6.57 GB |
| **Tổng (`sda53` + `dyndata`)** | — | **`219,013,120`** | `27,376,640` | ~112.13 GB |
| `F_BLOCKS` của F2FS | `/sys/fs/f2fs/dm-8/sec_fs_stat` | **`219,009,024`** | `27,376,128` | ~112.13 GB |
| `DYNDATA_NBLK` báo bởi F2FS | `/sys/fs/f2fs/dm-8/sec_ddp_stat` | `12,845,056` (quy đổi) | **`1,605,632`** | Khớp với `dm-7` |

- Volume F2FS trải dài trên toàn bộ `219,013,120` sector (`sda53` + `dyndata`).
- `vold` mặc định của AOSP chỉ bọc mỗi `sda53` (`206,168,064` sector) trong `dm-default-key` (`dm-8` / `userdata`), bỏ sót `12,845,056` sector của `dyndata` (`206,168,064 .. 219,013,120`).
- `/data/misc/keystore/persistent.sqlite` nằm ở sector `217,284,496` — vượt quá giới hạn `206,168,064` nên tầng block trả về `-EIO`.

Trước khi sửa code, cần xác định chắc chắn Samsung xếp tầng `sda53` + `dyndata` + `dm-default-key` theo phương án nào để không làm sai cách tính DUN của inline crypto:
- **Phương án A**: `vold` tạo `DmTable` gồm **2 target `DmTargetDefaultKey`** (Target 0 = `sda53`, Target 1 = `/dev/block/mapper/dyndata`).
- **Phương án B**: `libddp.so` + `libfs_mgr.so` ghép `sda53` + các extent của `dyndata` thành **1 thiết bị `dm-linear`** trước, rồi `vold` bọc thiết bị đó bằng **1 target `DmTargetDefaultKey` duy nhất**.

---

## 3. Phân tích Binary

Công cụ: `strings`, `llvm-objdump -T`, và `llvm-objdump -d --demangle` từ toolchain Clang của AOSP, chạy trên các binary kéo từ `/system_root/`.

### 3.1 `/system/bin/vold`

```bash
llvm-objdump -T stock_vold | grep -iE "ddp|dyndata|DefaultKey|DmTable|DmTarget|DeviceMapper|Linear"
strings -t x stock_vold | grep -iE "dyndata|ddp|default-key|userdata-wrapper|Could not read"
```

Dò tham chiếu chuỗi qua cặp lệnh ARM64 `adrp` + `add`:
1. **`create_crypto_blk_dev` (`0x45fdc .. 0x46790`)**:
   - Chỉ cấp phát và cấu hình `DmTargetDefaultKey` (`0x70` bytes tại `0x461d4`, gán cờ `use_legacy_options_format` / `set_dun` / `wrappedkey_v0` tại `0x4630c..0x46338`) đúng 1 lần, gọi `DmTable::AddTarget` đúng 1 lần (`0x46354`), rồi tạo `"userdata"`.
   - Loại trừ **Phương án A**.
2. **`userdata-wrapper` (`0x128974`, trong `system/core/fs_mgr/fs_mgr.cpp`)**:
   - Chỉ được gọi ở `0x125344` (`"mount wrapper %s on %s since %s is holding the partition"`) khi `/sys/dev/block/%u:%u/holders` có device khác đang giữ, không dùng để ghép `dyndata`.
3. **Dynamic imports trong `stock_vold`**:
   - Import `_Z12isDDPenabledv`, `_Z19f2fsDDPShrinkBlocksm`, `_Z20f2fsDDPReserveBlocksm` từ **`libddp.so`**.

### 3.2 `/system/lib64/libddp.so`

Disassemble `PrepareDyndata(android::fs_mgr::FstabEntry*)` (`0xc1a0`) và `PrepareDyndataVab(android::fs_mgr::FstabEntry*)` (`0xa8f0`) trong `libddp.so` (`101,640` bytes), tại `0xb010 .. 0xb170`:

```asm
    b014: 94001dcf      bl   0x12750 <_Z21GetBlockDev512SectorsPN7android6fs_mgr10FstabEntryE@plt>
    ...
    b020: 9274a815      and  x21, x0, #0x7ffffffffff000
```

1. **Căn chỉnh kích thước `sda53` (`0xb020`)**: Số sector từ `GetBlockDev512Sectors()` được `AND` với `0x7ffffffffff000` (`nr_sec & ~0xfffULL`), làm tròn xuống bội số **4096 sector (2 MiB)**. Trên `sda53`, `206,168,064` (`0x0c49e000`) vốn đã chia hết.
2. **Thiết lập `CreateLogicalPartitionParams` (`0xb070 .. 0xb15c`)**:
   - Đặt tên partition là `"dyndata"`.
   - Gọi `android::base::Realpath(...)` (`0xb0dc`) trên block device của `userdata` (`/dev/block/sda53`) và lưu vào trường `std::string` Samsung thêm riêng tại offset **`0x88`**.
   - Ghi `x21` (`base_nr_sec`) vào offset **`0xa0`** (`0xb144: stp x21, xzr, [x29, #-0x20]`).
   - Gọi `android::fs_mgr::CreateLogicalPartition(...)` (`0xb15c`).

### 3.3 `/system/lib64/libfs_mgr.so`

Disassemble `CreateDmTableInternal` (`0x4f294 .. 0x4f400`) trong `libfs_mgr.so` (`797,832` bytes) xác nhận **Phương án B**:

```asm
000000000004f294 <android::fs_mgr::CreateDmTableInternal(...)>:
   4f2c8: 38488f19      ldrb w25, [x24, #0x88]!     ; đọc chuỗi blk_device mở rộng tại offset 0x88
   ...
   4f2dc: b4000208      cbz  x8, 0x4f31c            ; bỏ qua nếu rỗng
   4f2e0: 52800700      mov  w0, #0x38              ; cấp phát DmTargetLinear (56 bytes)
   4f2e4: 94019b2b      bl   0xb5f90 <_Znwm@plt>
   4f2ec: f9405268      ldr  x8, [x19, #0xa0]       ; length = base_nr_sec (offset 0xa0)
   4f2f8: a900a01f      stp  xzr, x8, [x0, #0x8]    ; logical_start = 0, length = x8
   ...                                              ; device = sda53, physical_sector = 0
   4f344: 94019cc7      bl   0xb6660 <DmTable::AddTarget(...)@plt>
   ...
   4f350: f9405275      ldr  x21, [x19, #0xa0]      ; start_sector kế tiếp = base_nr_sec
   ...
   4f38c: 2a1503e2      mov  w2, w21
   4f390: 94019d7c      bl   0xb6980 <CreateDmTableInternalExtent(..., start_sector)>
   ...
   4f3c4: 2a1503e2      mov  w2, w21
   4f3c8: 94019d6a      bl   0xb6970 <CreateDmTableInternalMeta(..., start_sector)>
```

Khi `libddp.so` map `dyndata`, hàm `CreateDmTableInternal` của Samsung đặt `/dev/block/sda53` ở đoạn logical `[0, 206,168,064)` làm Target 0, sau đó nối các extent của `dyndata` từ `super` (`sda46`) bắt đầu từ logical sector `206,168,064`. `vold` chỉ bọc thiết bị `dm-linear` gộp này bằng một `DmTargetDefaultKey` duy nhất.

---

## 4. So sánh sơ đồ Device-Mapper

### OneUI 7 gốc
```text
sda53 (userdata, 206,168,064) ──┐
                                ├─► dm-linear ("dyndata", 219,013,120)
sda46 (super extents, 12,845,056)┘         │
                                           ▼
                      dm-default-key ("userdata", 219,013,120) ─► /data (F2FS)
```

### AOSP gốc / TWRP trước khi vá
```text
sda46 (super extents) ──► dm-linear ("dyndata", dm-7, 12,845,056)  [chưa dùng]

sda53 (userdata, 206,168,064) ──► dm-default-key ("userdata", dm-8, 206,168,064) ─► thiếu 6.57 GB (-EIO)
```

### YARP sau bản vá `0005` (`MetadataCrypt.cpp`)
```text
sda53 (206,168,064) ──────────────────────┐
                                          ├─► dm-linear ("userdata-ddp", dm-8, 219,013,120)
dyndata (dm-7) table targets (12,845,056) ┘         │
                                                    ▼
                           dm-default-key ("userdata", dm-9, 219,013,120) ─► /data (F2FS)
```

Xử lý tại `system/vold/MetadataCrypt.cpp` giúp giữ nguyên `liblp`, `libfs_mgr` và `fstab`, không ghi đè metadata lên `super` hay `misc`, bảo toàn đúng mapping sector/DUN của OneUI, và tự fallback về `blk_device` trên máy không có `dyndata` (hoặc tái sử dụng trực tiếp nếu `dyndata` đã gộp sẵn).

---

## 5. Kiểm chứng trên máy thật

Kết quả đo trực tiếp trong YARP trên `SM-X620`:

- `/dev/block/mapper/userdata-ddp` (`dm-8`): `219,013,120` sector (`slaves = sda46 sda53`).
- `/dev/block/mapper/userdata` (`dm-9`): `219,013,120` sector (`slaves = dm-8`).
- `/tmp/recovery.log`:
  ```text
  Samsung DDP: combined /dev/block/sda53 (206168064) + dyndata (12845056) -> /dev/block/dm-8 (219013120 sectors)
  ```
- Kernel `dmesg`: không còn lỗi `limit=206168064`, hết `-EIO`, `underrun = 0`.
- `cp /data/misc/keystore/persistent.sqlite /tmp/test_ks.sqlite` copy trọn vẹn `872,448` bytes, nhập PIN OneUI mở khoá thành công User 0 CE và `/sdcard`.
