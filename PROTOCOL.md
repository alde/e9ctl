# SOLAKAKA E9 configuration protocol

Derived from the vendor's WebHID driver (`driver.yuandaxin-tech.com/HYX/E9PRO`,
template `V1000_SM809`). Nothing here comes from vendor documentation.

## Device

| | |
|---|---|
| Vendor ID | `0x04F3` (ELAN) |
| Product ID | `0x026E` wired, `0x026F` 2.4G dongle |
| Config interface | the keyboard-class interface (usage page 1, usage 6); the only one with feature reports |

macOS treats that interface as a keyboard, so the process needs Input Monitoring.

## Reports

| ID | Type | Size | Use |
|---|---|---|---|
| `0x04` | input | 31 | status, pushed by the mouse |
| `0x05` | feature | 31 | read to wake/poll the mouse |
| `0x06` | feature | 31 | commands (write) and acknowledgement (read) |
| `0xBC`–`0xBF` | feature | 7/135 | unused by the driver |

## Command frame (feature `0x06`)

```
[opcode, seq, arg0, checksum, arg1, arg2, ...]
```

Build `[opcode, seq, args...]`, pad to 30 bytes with the command's pad byte,
then insert `checksum = (0x06 + sum(all 30 bytes)) & 0xFF` at index 3.
The pad byte matters because it counts towards the checksum.

After each write, wait ~60 ms and read feature `0x06`: the first byte after
the report ID is `1` on success (the vendor code reads index 1 because WebHID
keeps the report ID in feature reads). The driver retries three times, pausing 100 ms + 50 ms per attempt.

## Opcodes

| Op | Args (after opcode, seq) | Pad | Meaning |
|---|---|---|---|
| `0x01` | `2`, buttons 1–9 × 3 bytes | FF | button map, first packet |
| `0x01` | `0x12`, buttons 10–17 × 3 bytes | FF | button map, second packet |
| `0x02` | axis (`2` X, `0x12` Y), active stage, enabled-stage bitmask, 8 × (lo, hi) | FF | DPI stages; value = dpi/step − 1, step 50 for sensors 0x95/0x50/0x70/0x80, else 100; unused = `FFFF` |
| `0x03` | `1`, 8 × (r, g, b) | FF | DPI stage colours |
| `0x04` | `1`, rate code | 00 | polling rate: 125=8, 250=4, 500=2, 1000=1, 2000=17, 4000=18, 8000=20 |
| `0x05` | `1`, mm | FF | lift-off distance (1 or 2) |
| `0x06` | `1`, `FF`, mode, brightness<<4 \| speed, direction, [r, g, b] | FF | lighting |
| `0x07` | `1`, sleep minutes, wake on move, lights off while moving | FF | power |
| `0x08` | `1`, angle snap, motion sync, ripple control | FF | sensor tuning |
| `0x0F` | `1`, `FF` | 00 | factory reset |
| `0x10` | index<<4 \| count, 1 + len, button, ≤25 data bytes | 00 | macro chunk |
| `0x11` | `1`, `FF` | 00 | erase all macros |

## Button function codes (3 bytes each)

| Bytes | Meaning |
|---|---|
| `10 mask 00` | mouse: 1 left, 2 right, 4 middle, 8 back, 16 forward, 32 wheel up, 64 wheel down |
| `70 mods usage` | key with modifiers; mods 1 ctrl, 2 shift, 4 alt, 8 GUI (Cmd); usage = USB HID keyboard usage |
| `80 lo hi` | consumer usage (media keys), little-endian |
| `40 n 00` | DPI: 1 cycle, 2 up, 3 down |
| `60 00 00` | disabled |
| `60 04 00` | lighting toggle |
| `90 mode<<4\|button repeat` | macro: mode 1 until the button is released, 2 `repeat` times, 4 until any key is pressed |

Macro button IDs must fit a nibble: buttons 16 and 17 (wheel) become 13 and 14.

## Buttons (V1000_SM809 layout)

| # | Default | # | Default |
|---|---|---|---|
| 1–7 | keys `0`–`6` (side grid) | 13 | left click (fixed) |
| 8 | forward | 14 | right click |
| 9 | back | 15 | middle click |
| 10 | Win+D | 16 | wheel up |
| 11 | DPI up | 17 | wheel down |
| 12 | DPI down | | |

## Macro step encoding (3 bytes each)

`[flags | delayHigh4, delayLow8, value]`, delay = pause after the step in ms (max 4095).
Flags: `0x80` release, `0x30` key (value = usage), `0x20` modifier (value = bitmask),
`0x10` mouse (value = button bitmask), `0x60` wheel (value 1 up, FF down).

## Status report (input `0x04`)

`[link, dpiStage, rateCode, battery, batteryStatus, lightingMode, ?, maxRateCode, sensorType]`
