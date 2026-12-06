# Device facts (the user's tablet)

Read this when you need a property name, an expected value, or the mapping between Android's About screen and properties. Use only property names listed here or pasted by the user from `getprop`; any other name is a guess.

Contents: 1 Identity, 2 Properties seen with their values, 3 Sysfs values, 4 About-screen mapping, 5 Unknowns, 6 Settings app findings.

All values are **[confirmed]**: they come from the user's own `getprop` dump, `cat` output, or screenshots.

---

## 1. Identity

| Item | Value |
|---|---|
| Device | OnePlus Pad 4, model code `OPD2514`, `ro.product.device` = `OP657AL1`, `ro.product.name` = `OPD2514IN` |
| Region | IN (India), export build (`ro.oplus.connectivity.oversea` = true) |
| ROM | ColorOS 17 (`ro.build.version.oplusrom.display` = `17.0`) |
| Android | 17, API 37 (`sdk_full` 37.0). The vendor partition is still Android 16 (sdk 36) |
| Build id | `OPD2514_17.0.0.101(EX01)` |
| SoC | `ro.soc.model` = `SM8850P` (manufacturer `QTI`); marketed as Snapdragon 8 Elite Gen 5 |
| CPU | 2 Prime Oryon + 6 Performance Oryon, no little cores |
| RAM | 12 GB + 12 GB expansion (kernel `MemTotal` is about 11 GiB) |
| Storage | 512 GB (155 GB used when the screenshot was taken) |
| Display | 13.2 in, 33.53 cm |
| Battery | 13380 mAh (typical), from the Settings screen |
| Cameras | front 8 MP, rear 13 MP |

---

## 2. Properties seen, with values

Check the name exactly; the `ro.` / `persist.` prefix is part of it.

### Identity and version

| Property | Value |
|---|---|
| `ro.soc.model` | `SM8850P` |
| `ro.product.oplus.cpuinfo` | `SM8850` (a second source for the SoC code) |
| `ro.build.version.oplusrom` | `V17.0.0` |
| `ro.build.version.oplusrom.display` | `17.0` |
| `ro.build.version.oplusrom.confidential` | `V17.0.0` |
| `ro.build.version.release` | `17` |
| `ro.build.version.sdk` | `37` |
| `ro.build.version.sdk_full` | `37.0` |
| `ro.build.version.oplus.api` | `40` |
| `ro.build.display.id` | `OPD2514_17.0.0.101(EX01)` |
| `persist.sys.oplus.ota_ver_display` | `OPD2514_17.0.0.101(EX01)` |
| `ro.vendor.build.version.release` | `16` |

### Host

| Property | Value |
|---|---|
| `ro.vendor.oplus.market.name` | `OnePlus Pad 4` |
| `ro.vendor.oplus.market.enname` | `OnePlus Pad 4` |
| `ro.product.model` | `OPD2514` |
| `ro.product.brand` | `OnePlus` |
| `ro.product.manufacturer` | `OnePlus` |
| `ro.product.device` | `OP657AL1` |
| `ro.product.name` | `OPD2514IN` |
| `ro.oplus.product.series` | `Pad_Pro` |
| `ro.oplus.image.system_ext.device_type` | `tablet` |
| `ro.product.marketname` | not present on this device |

### Hardware extras

| Property | Value |
|---|---|
| `ro.oplus.memory.size` | `12` (GB, installed) |
| `persist.sys.oplus.nandswap.swapsize` | `12` (GB, RAM expansion) |
| `persist.sys.oplus.nandswap.swapsize.curr` | `12` |
| `ro.vendor.oplus.camera.frontCamSize` | `8MP` |
| `ro.vendor.oplus.camera.backCamSize` | `13MP` |
| `ro.oplus.display.screenSizeCentimeter.primary` | `33.53` |
| `ro.oplus.display.screenSizeInches.primary` | `13.2` |
| `persist.sys.oplus.region` | `IN` |

### Not found

No property on this device contains the words "ColorOS" or "OxygenOS". The ROM name must come from a rule, not from a property value.

---

## 3. Sysfs and procfs values

| Path | Value |
|---|---|
| `/sys/devices/system/cpu/cpufreq/policy0/affected_cpus` | `0 1 2 3 4 5` |
| `.../policy0/cpuinfo_max_freq` and `scaling_max_freq` | `3628800` kHz |
| `.../policy6/affected_cpus` | `6 7` |
| `.../policy6/cpuinfo_max_freq` and `scaling_max_freq` | `4608000` kHz |
| `/proc/meminfo` | readable; `MemTotal` about 11 GiB |
| `/dev/__properties__/property_info` | 201684 bytes, mode 0444 |
| `/dev/__properties__/u:object_r:soc_prop:s0` | 262144 bytes; holds `ro.soc.model` |

---

## 4. About-screen mapping

How each row on the Settings "About device" screen lines up with a property (matched by comparing values):

| Row | Shown | Source |
|---|---|---|
| Model line | `OPD2514_17.0.0.101(EX01)` | `ro.build.display.id` (identical string) |
| Device name | OnePlus Pad 4 | market name; the user-editable name is a Settings value, not a property |
| RAM | 12.0 GB + 12.0 GB | `ro.oplus.memory.size` and `persist.sys.oplus.nandswap.swapsize` |
| Cameras | 8 MP / 13 MP | `ro.vendor.oplus.camera.frontCamSize` and `backCamSize` |
| Display | 33.53 cm | `ro.oplus.display.screenSizeCentimeter.primary` |

---

## 5. Unknowns (do not guess; investigate with the user)

| Row | Shown | Status |
|---|---|---|
| Processor | Snapdragon® 8 Elite Gen 5 Mobile Platform | source unknown. `ro.product.oplus.cpuinfo` = `SM8850` is a likely input, but the name must come from a table or code not yet found |
| Battery | 13380 mAh (TYP) | source unknown. Candidates to ask the user to try: `/sys/class/power_supply/battery/charge_full_design`, `ls /sys/class/power_supply` |
| Storage | 155 GB / 512 GB | probably filesystem stats with the total rounded up to a "marketing" size [from memory]; check with `df /data` |
| Game architecture | OP Gaming Core | unknown, low priority |

---

## 6. Settings app findings

- Location: `/system_ext/priv-app/Settings/Settings.apk`. It contains 14 dex files (`classes.dex` through `classes14.dex`, about 100 MB of code) and a 124 MB `resources.arsc`. `Settings.apk.prof` and an `oat` folder sit next to it. Related: `/product/overlay/SettingsResCommon_Sys.apk`.
- `resources.arsc` is UTF-8 pooled. Its processor-name strings are only older chips with the registered mark and the words "Mobile Platform": 7 Gen 1, 7+ Gen 2, 8 Gen 2, 8+ Gen 1. No Elite entry exists, so the Pad 4's processor name comes from somewhere else.
- The overlay APK produced no processor strings.
- Lowercase `elite` matches are noise from accent-stripped words in other languages ("želite" appears as "elite").
- Next steps are in `references/workflows.md`, section 1.
