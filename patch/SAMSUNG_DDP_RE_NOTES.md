# Reverse Engineering Samsung DDP (`dyndata`) on SM-X620

> **Language:** **English** | [Tiếng Việt](./SAMSUNG_DDP_RE_NOTES.vi.md)
>
> Back to [Patch Index](./README.md) · [Device Tree README](../README.md)

This document records the reverse-engineering findings from Samsung's OneUI 7 / Android 15 binaries (`/system/bin/vold`, `/system/lib64/libddp.so`, `/system/lib64/libfs_mgr.so`) on the **Samsung Galaxy Tab S10 FE+ Wi-Fi (`SM-X620`, `gts10fepwifi`, Exynos 1580 / `s5e8855`, Virtual A/B)** that explained how **Samsung DDP (`dyndata`)** maps `/data` and led to [`0005-system-vold-samsung-ddp-dyndata.patch`](./0005-system-vold-samsung-ddp-dyndata.patch).

---

## 1. Symptoms

On YARP (`twrp-16.0`), FBE Device Encrypted (DE) keys unlocked and all 7 crypto services (`tzdaemon`, `tzts_daemon`, `vaultkeeperd`, `vaultkeeper-service`, `keymint-service`, `gatekeeper-service`, `hermesd`, plus `keystore2`) came up normally, reaching the PIN screen. However:

1. **User 0 Credential Encrypted (CE) unlock consistently failed with `"Wrong credential, try again"`**, even with the correct OneUI PIN.
2. `/tmp/recovery.log` reported `KeystoreInfo::backupDatabase()` failing with `disk I/O error` while backing up `/data/misc/keystore/persistent.sqlite`, and a raw binary copy fallback (`0001-system-vold-keystore-backup-fallback.patch`) hit the same I/O read failure.
3. Kernel `dmesg` logged an out-of-bounds read on `dm-8` every time `persistent.sqlite` was accessed:
   ```text
   dm-8: rw=0, sector=217284496, nr_sectors = 8 limit=206168064
   ```
4. During boot, `fsck.f2fs` also encountered `[ASSERT] Bad dentry` and `F2FS-fs (dm-8): Cannot recover all fsync data errno=-22`, causing 1–3x KP bootloops before recovery came up.

---

## 2. Block Device & F2FS Size Analysis

Comparing live device sizes inside YARP:

| Device | Path | 512B Sectors | 4KB Blocks | Size |
|---|---|---|---|---|
| Physical `userdata` | `/dev/block/sda53` | `206,168,064` (`0x0c49e000`) | `25,771,008` | ~105.55 GB |
| Logical `dyndata` | `/dev/block/dm-7` (on `sda46` / `super`) | `12,845,056` | `1,605,632` | ~6.57 GB |
| **Combined (`sda53` + `dyndata`)** | — | **`219,013,120`** | `27,376,640` | ~112.13 GB |
| F2FS superblock `F_BLOCKS` | `/sys/fs/f2fs/dm-8/sec_fs_stat` | **`219,009,024`** | `27,376,128` | ~112.13 GB |
| F2FS `DYNDATA_NBLK` | `/sys/fs/f2fs/dm-8/sec_ddp_stat` | `12,845,056` (in sectors) | **`1,605,632`** | Exact match with `dm-7` |

- The F2FS volume spans `219,013,120` sectors (`sda53` + `dyndata`).
- Stock AOSP `vold` only wraps `sda53` (`206,168,064` sectors) in `dm-default-key` (`dm-8` / `userdata`), omitting the `12,845,056`-sector `dyndata` tail (`206,168,064 .. 219,013,120`).
- Reading `/data/misc/keystore/persistent.sqlite` at sector `217,284,496` exceeds the `206,168,064` limit and returns `-EIO`.

Before implementing a fix, two candidate device-mapper layouts had to be ruled between because wrong sector ordering or alignment breaks `dm-default-key` inline-crypto DUN calculation:
- **Option A**: `vold` creates a `DmTable` with **two `DmTargetDefaultKey` targets** (Target 0 = `sda53`, Target 1 = `/dev/block/mapper/dyndata`).
- **Option B**: `libddp.so` + `libfs_mgr.so` combine `sda53` + `dyndata` extents into **one `dm-linear` device**, which `vold` then wraps in a **single `DmTargetDefaultKey` target**.

---

## 3. Binary Analysis

Tools used: `strings`, `llvm-objdump -T`, and `llvm-objdump -d --demangle` from the AOSP Clang toolchain on binaries pulled from `/system_root/`.

### 3.1 `/system/bin/vold`

```bash
llvm-objdump -T stock_vold | grep -iE "ddp|dyndata|DefaultKey|DmTable|DmTarget|DeviceMapper|Linear"
strings -t x stock_vold | grep -iE "dyndata|ddp|default-key|userdata-wrapper|Could not read"
```

Tracing string references via ARM64 `adrp` + `add` pairs:
1. **`create_crypto_blk_dev` (`0x45fdc .. 0x46790`)**:
   - Allocates and configures `DmTargetDefaultKey` (`0x70` bytes at `0x461d4`, setting `use_legacy_options_format` / `set_dun` / `wrappedkey_v0` flags at `0x4630c..0x46338`) once, appends it to `DmTable` once (`0x46354`), and creates `"userdata"`.
   - This rules out **Option A**.
2. **`userdata-wrapper` (`0x128974`, in `system/core/fs_mgr/fs_mgr.cpp`)**:
   - Called at `0x125344` (`"mount wrapper %s on %s since %s is holding the partition"`) only when `/sys/dev/block/%u:%u/holders` is non-empty; unrelated to DDP concatenation.
3. **Dynamic symbols in `stock_vold`**:
   - Imports `_Z12isDDPenabledv`, `_Z19f2fsDDPShrinkBlocksm`, `_Z20f2fsDDPReserveBlocksm` from **`libddp.so`**.

### 3.2 `/system/lib64/libddp.so`

Disassembling `PrepareDyndata(android::fs_mgr::FstabEntry*)` (`0xc1a0`) and `PrepareDyndataVab(android::fs_mgr::FstabEntry*)` (`0xa8f0`) in `libddp.so` (`101,640` bytes), at `0xb010 .. 0xb170`:

```asm
    b014: 94001dcf      bl   0x12750 <_Z21GetBlockDev512SectorsPN7android6fs_mgr10FstabEntryE@plt>
    ...
    b020: 9274a815      and  x21, x0, #0x7ffffffffff000
```

1. **Alignment (`0xb020`)**: The sector count from `GetBlockDev512Sectors()` is masked with `0x7ffffffffff000` (`nr_sec & ~0xfffULL`), aligning `sda53` down to a **4096-sector (2 MiB)** multiple. On `sda53`, `206,168,064` (`0x0c49e000`) is already aligned.
2. **`CreateLogicalPartitionParams` setup (`0xb070 .. 0xb15c`)**:
   - Sets partition name to `"dyndata"`.
   - Resolves `android::base::Realpath(...)` (`0xb0dc`) of the `userdata` block device (`/dev/block/sda53`) into a Samsung-added `std::string` field at struct offset **`0x88`**.
   - Stores `x21` (`base_nr_sec`) at struct offset **`0xa0`** (`0xb144: stp x21, xzr, [x29, #-0x20]`).
   - Calls `android::fs_mgr::CreateLogicalPartition(...)` (`0xb15c`).

### 3.3 `/system/lib64/libfs_mgr.so`

Disassembling `CreateDmTableInternal` (`0x4f294 .. 0x4f400`) in `libfs_mgr.so` (`797,832` bytes) confirms **Option B**:

```asm
000000000004f294 <android::fs_mgr::CreateDmTableInternal(...)>:
   4f2c8: 38488f19      ldrb w25, [x24, #0x88]!     ; read prepended blk_device string at offset 0x88
   ...
   4f2dc: b4000208      cbz  x8, 0x4f31c            ; skip if empty
   4f2e0: 52800700      mov  w0, #0x38              ; allocate DmTargetLinear (56 bytes)
   4f2e4: 94019b2b      bl   0xb5f90 <_Znwm@plt>
   4f2ec: f9405268      ldr  x8, [x19, #0xa0]       ; length = base_nr_sec (offset 0xa0)
   4f2f8: a900a01f      stp  xzr, x8, [x0, #0x8]    ; logical_start = 0, length = x8
   ...                                              ; device = sda53, physical_sector = 0
   4f344: 94019cc7      bl   0xb6660 <DmTable::AddTarget(...)@plt>
   ...
   4f350: f9405275      ldr  x21, [x19, #0xa0]      ; starting logical sector = base_nr_sec
   ...
   4f38c: 2a1503e2      mov  w2, w21
   4f390: 94019d7c      bl   0xb6980 <CreateDmTableInternalExtent(..., start_sector)>
   ...
   4f3c4: 2a1503e2      mov  w2, w21
   4f3c8: 94019d6a      bl   0xb6970 <CreateDmTableInternalMeta(..., start_sector)>
```

When `libddp.so` maps `dyndata`, Samsung's `CreateDmTableInternal` places `/dev/block/sda53` at logical `[0, 206,168,064)` as Target 0, then appends the `dyndata` extents from `super` (`sda46`) starting at logical sector `206,168,064`. `vold` then wraps that combined `dm-linear` device with a single `DmTargetDefaultKey`.

---

## 4. Device-Mapper Layout Comparison

### Stock OneUI 7
```text
sda53 (userdata, 206,168,064) ──┐
                                ├─► dm-linear ("dyndata", 219,013,120)
sda46 (super extents, 12,845,056)┘         │
                                           ▼
                      dm-default-key ("userdata", 219,013,120) ─► /data (F2FS)
```

### Stock AOSP / Unpatched TWRP
```text
sda46 (super extents) ──► dm-linear ("dyndata", dm-7, 12,845,056)  [unused]

sda53 (userdata, 206,168,064) ──► dm-default-key ("userdata", dm-8, 206,168,064) ─► missing 6.57 GB (-EIO)
```

### Patched YARP (`0005-system-vold-samsung-ddp-dyndata.patch`)
```text
sda53 (206,168,064) ──────────────────────┐
                                          ├─► dm-linear ("userdata-ddp", dm-8, 219,013,120)
dyndata (dm-7) table targets (12,845,056) ┘         │
                                                    ▼
                           dm-default-key ("userdata", dm-9, 219,013,120) ─► /data (F2FS)
```

Implementing this in `system/vold/MetadataCrypt.cpp` avoids touching `liblp`, `libfs_mgr`, or `fstab`, writes nothing to `super` or `misc`, keeps the exact sector/DUN mapping expected by OneUI, and falls back to `blk_device` if `dyndata` is absent (or reuses `dyndata` directly if already combined).

---

## 5. Verification on Device

Measured on live `SM-X620` in YARP recovery:

- `/dev/block/mapper/userdata-ddp` (`dm-8`): `219,013,120` sectors (`slaves = sda46 sda53`).
- `/dev/block/mapper/userdata` (`dm-9`): `219,013,120` sectors (`slaves = dm-8`).
- `/tmp/recovery.log`:
  ```text
  Samsung DDP: combined /dev/block/sda53 (206168064) + dyndata (12845056) -> /dev/block/dm-8 (219013120 sectors)
  ```
- Kernel `dmesg`: no `limit=206168064` errors, no `-EIO`, `underrun = 0`.
- `cp /data/misc/keystore/persistent.sqlite /tmp/test_ks.sqlite` copied `872,448` bytes cleanly, and OneUI PIN unlocked User 0 CE / `/sdcard`.
