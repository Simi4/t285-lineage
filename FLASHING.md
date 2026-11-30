# Installing LineageOS 14.1 on the SM-T285

Applies to the files on the [Releases](../../releases) page. **SM-T285 (`gtexslte`) only** — not the
Wi-Fi SM-T280. Flashing any custom image permanently trips Samsung's **Knox** warranty flag.

## Which package?

| File | Kernel | Use |
|---|---|---|
| `…-cve-kernel.tar.md5` | 3.10.107 + 727 kernel CVE backports + charge limit | **recommended** |
| `…-orig-kernel.tar.md5` | 3.10.107 as smt285 shipped it + charge limit | fallback |
| `…-TWRP.zip` | same content as the matching `.tar.md5` | only if you already use TWRP |

Check downloads against `SHA256SUMS`. Switching between the two packages does **not** wipe data.
Always flash `boot.img` and `system.img` from the **same** package (the Wi-Fi driver in
`system.img` only loads with its own kernel).

## 0. Before you start

1. **Back up** your files — step 3 wipes the tablet.
2. **Remove your Google account** (Settings → Accounts) to avoid Factory Reset Protection.
3. **Flash the latest Samsung stock firmware for your region** (e.g. via Frija / SamFw / SamMobile, with
   Odin: BL + AP + CP + CSC) if you are not on it already. LineageOS cannot update the bootloader or the
   LTE modem firmware, and this is also your way back to stock.
4. Charge to > 60 %. Use a cable straight into the PC (not a hub).

## 1. Download mode
Power off → hold **Vol Down + Home + Power** → press **Vol Up** at the warning.

## 2a. Odin (Windows)
**AP** slot → `…-cve-kernel.tar.md5` → Options: **Auto Reboot OFF**, Re-Partition OFF → Start → *PASS*.

## 2b. Heimdall (Linux / macOS)
```sh
tar -xf lineage-14.1-*-cve-kernel.tar.md5 boot.img system.img
heimdall flash --KERNEL boot.img --SYSTEM system.img --no-reboot
```
If heimdall fails with `setintf … errno 110`, re-enter Download mode (step 1) and run it again.

## 3. Wipe data
Needed when coming from stock, another ROM, or a build signed with **different keys**
(including the earlier test-key builds). Not needed when updating between releases of this build.

Hold **Vol Down + Home + Power** until the screen turns off, then immediately hold
**Vol Up + Home + Power** → stock recovery → *Wipe data/factory reset* → *Reboot system now*.

First boot takes **about 3 minutes** (the tablet compiles its own Java runtime image; the logo just
keeps animating). Apps are optimized later in the background while charging.

## Optional: TWRP recovery
Download `twrp-3.1.1-…-gtexslte.tar.md5` from the release.
- **Odin:** Download mode → **AP** slot → the TWRP `.tar.md5` → Start.
- **Heimdall:** `heimdall flash --RECOVERY twrp-3.1.1-…-gtexslte.img`
- Enter TWRP: power off, then hold **Vol Up + Home + Power** (or `adb reboot recovery`).
- First thing to do in TWRP: **Backup → Modem + all "NV" entries** and copy the backup to your PC.
  They hold your IMEI/radio calibration; restore them only to this same tablet.
- The ROM does not overwrite TWRP.

## Optional: Google apps (GApps)
GApps are not included. Play services still supports Android 7.0+ (as of mid 2026).
1. Download **OpenGApps → arm → 7.1 → pico** (SourceForge `opengapps/arm`, newest 7.1 build) and
   check it against the `.md5` next to it.
2. TWRP → **Install** → the GApps zip.
3. GApps should be installed **before the first boot** of a fresh install. If LineageOS was already
   set up without them: TWRP → **Wipe → Factory reset** after installing GApps (this erases apps and
   settings; internal storage stays), then reboot.
4. After a ROM update via the `-TWRP.zip`, GApps survive (addon.d) — no need to reflash them.

## Updating
- **With TWRP:** TWRP → Install → the new `…-cve-kernel-TWRP.zip` → reboot. No wipe.
- **Without TWRP:** flash the new `.tar.md5` the same way (steps 1–2), no wipe.

There is no OTA server; watch the releases page.

## If something goes wrong
- Stuck at the logo > 10 min, or Wi-Fi/LTE misbehave → flash the `orig-kernel` package (no wipe) and
  open an issue saying which package works.
- Logs: enable Developer options (tap *Build number* 7×) → USB debugging, accept the prompt, then
  `adb logcat > log.txt`. For kernel logs: Developer options → Root access → *ADB only*, then
  `adb root && adb shell dmesg > dmesg.txt`.
- Back to stock: flash the stock firmware from step 0.3 with Odin.

## Tips
- Developer options → animation scales 0.5x for snappier UI.
- Disable apps you don't use; 1.5 GB RAM is the real limit.
- Charge limit: *Charge limit* app, Settings → Device, or the Quick Settings tile (edit tiles to add it).
