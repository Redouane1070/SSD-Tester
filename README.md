# SSD Tester (Windows)

Read-only, offline SMART screening of USB-to-SATA SSDs for an auction inspection.

## Quick start (before leaving)

1. Download this repository as ZIP or clone it to your laptop's internal disk. Extract it first.
2. Run **SETUP.bat** once with internet access. Accept UAC. It installs the official smartmontools package using winget.
3. Disconnect the adapter and all removable disks. Run **START.bat**, accept UAC, then connect a known-good SATA SSD to the Herfair USB adapter. Confirm that the actual SSD model, serial, SMART attributes and writes are visible. If UNKNOWN, do not trust this adapter for auction testing.
4. At the auction, obtain permission to connect drives. Start with the adapter disconnected. Plug in one drive at a time; the tester automatically reads it. Wait for the result, safely disconnect the entire adapter (use Windows eject if available), then connect the next SSD. Use Q at the prompt to finish. If more than one eligible new disk appears, choose by disk number.
5. Reports are saved after each attempt in Results/<session>/ on your laptop. Open summary.html for a human-readable report or inventory.csv for analysis. Raw SMART JSON and diagnostic text are retained.

Windows 10/11, Windows PowerShell 5.1+, smartmontools 7.x or newer. No internet is needed after setup. Manual install if winget fails: https://www.smartmontools.org/ or https://github.com/smartmontools/smartmontools/releases . Install to the default directory or put smartctl.exe on PATH (or in tools/ with its supporting files).

## Safety

No filesystem browsing, write benchmarks, formatting, SMART enabling, firmware updates, repair or partition operations. Quick mode issues only smartctl -i/-a/-j reads. This is not a hardware write blocker: Windows may mount a filesystem independently. For stronger protection use a compatible hardware write blocker, or, before connecting auction drives, run diskpart as administrator, type automount to inspect current policy, then automount disable if currently enabled. After the visit, restore the original state with automount enable ONLY if it was previously enabled. Exit diskpart with exit. This is a system-wide change; existing known volumes may still mount. Never accept Windows initialization or repair prompts. Do not disconnect a drive while a test is running. Do not open its files. The script does not change automount policy automatically.

The optional short self-test is a drive-internal diagnostic that updates the SSD's own self-test log. Only use with seller permission. It does not write user LBAs. Quick mode is the default.

## Inventory / scoring

Expected: 4 x Samsung 870 EVO 1TB, 8 x 870 EVO 2TB, 5 x 870 QVO 8TB = 17 drives / 60 decimal TB. Rated endurance 600 / 1200 / 2880 TBW respectively. Attribute 241 uses 512-byte units for these models. Normalized attribute 177 is a wear indicator, NOT a precise lifespan prediction. Missing values are never assumed zero.

Conservative purchase screening: BAD for failed SMART, current failing attributes, uncorrectable/media errors or failed self-tests; CAUTION for nonzero reserve usage/program/erase errors, historical errors, CRC errors, high wear or excessive temperature. UNKNOWN for missing/partial data or unidentified model. EXCELLENT/GOOD are only preliminary SMART screening verdicts, not proof of data integrity or future reliability. Unknown models are not assigned Samsung-specific endurance scores. No full surface test is performed.

Herfair ASIN B07PTPDH8N: chipset and SMART passthrough are unverified. Auto, SAT, SAT-12 and SAT-16 modes are attempted. If none exposes actual ATA SMART data, try another adapter or direct SATA. USB bridge serials are not counted as SSD serials. CrystalDiskInfo Portable is a possible independent backup: https://crystalmark.info/en/software/crystaldiskinfo/ .

## Optional short self-test

After a quick result, enter S at the prompt while the same SSD is still connected. The script starts the short SMART test and polls for completion up to five minutes, then updates the result. If unsupported or incomplete, it reports that rather than declaring a pass. Never unplug during a test.

## Tests

Run `powershell -NoProfile -ExecutionPolicy Bypass -File .\Test-SSD.ps1 -SelfTest` to exercise synthetic classification cases without accessing hardware. Physical testing with your Windows laptop and adapter remains required.

References: https://www.smartmontools.org/ ; https://semiconductor.samsung.com/consumer-storage/internal-ssd/870evo/ ; https://semiconductor.samsung.com/consumer-storage/internal-ssd/870qvo/ .
