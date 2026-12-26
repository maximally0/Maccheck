# Check the model in a listing

[First Mac guide](first-mac.md) · [MacBook Air](#macbook-air) · [MacBook Pro](#macbook-pro) · [MacBook Neo](#macbook-neo) · [Intel notebooks](#intel-notebooks) · [All specifications and limits](probes.md)

**Look for the model identifier.** In MacCheck, open **Test results → Identity → Model identifier**. Without MacCheck, hold **Option ⌥** while opening the **Apple ** menu, choose **System Information** and select **Hardware**. Search this page with **⌘ F**. On a phone, use the browser’s **Find on Page** option.

An identifier like `Mac15,12` identifies a family. A regional order number such as `MLY13HN/A` describes a sales configuration. The serial identifies an individual device. Keep the serial private and compare it with the case and invoice in person.

## How to read the tables

- Select the linked model to check the original Apple specification. Each group lists possible configurations across all identifiers in the group. Check the **chip name and tier** before comparing memory or core counts.
- In the options column, **8 / 10 → 16, 24** means an eight-core CPU, ten-core GPU and a choice of 16 or 24 GB of unified memory. A GPU core is different from a CPU core. Memory is different from disk storage.
- The storage list covers this chassis across chip tiers. Some options were limited to specific configurations or channels. Compare physical disk capacity, allowing for formatting and provisioning. The panel dimensions describe the original display. A scaled desktop can show fewer pixels.
- An unlisted combination deserves a second look at the listing, machine and original order. No entry authenticates a part, confirms ownership or predicts performance. Apple may add configurations after this catalog was published.

These tables reflect [MacCheck 1.0.1’s hardware catalog](../Sources/MacCheckCore/ProbeHardware.swift) and [configuration checks](../Sources/MacCheckCore/ProbeFactory.swift) as reviewed on 26 December 2026. They cover 42 Apple silicon and 30 Intel identifiers. Coverage describes identification and comparison logic. [Hardware validation remains separate](validation.md).

## MacBook Air

Apple silicon Air models are fanless. Slower sustained throughput can be normal as the chassis warms up. [Apple’s Air identification guide](https://support.apple.com/en-us/102869).

| Model and identifiers | CPU / GPU cores → RAM in GB | Original panel and SSD tiers |
| --- | --- | --- |
| [15-inch, M5, 2026](https://support.apple.com/en-us/126321)<br>`Mac17,4` | **M5**<br>10 / 10 → 16, 24, 32 | 15.3-inch<br>2880 × 1864<br>512 GB, 1 TB, 2 TB, 4 TB |
| [13-inch, M5, 2026](https://support.apple.com/en-us/126320)<br>`Mac17,3` | **M5**<br>10 / 8 → 16, 24, 32<br>10 / 10 → 16, 24, 32 | 13.6-inch<br>2560 × 1664<br>512 GB, 1 TB, 2 TB, 4 TB |
| [15-inch, M4, 2025](https://support.apple.com/en-us/122210)<br>`Mac16,13` | **M4**<br>10 / 10 → 16, 24, 32 | 15.3-inch<br>2880 × 1864<br>256 GB, 512 GB, 1 TB, 2 TB |
| [13-inch, M4, 2025](https://support.apple.com/en-us/122209)<br>`Mac16,12` | **M4**<br>10 / 8 → 16, 24, 32<br>10 / 10 → 16, 24, 32 | 13.6-inch<br>2560 × 1664<br>256 GB, 512 GB, 1 TB, 2 TB |
| [15-inch, M3, 2024](https://support.apple.com/en-us/118552)<br>`Mac15,13` | **M3**<br>8 / 10 → 8, 16, 24 | 15.3-inch<br>2880 × 1864<br>256 GB, 512 GB, 1 TB, 2 TB |
| [13-inch, M3, 2024](https://support.apple.com/en-us/118551)<br>`Mac15,12` | **M3**<br>8 / 8 → 8, 16, 24<br>8 / 10 → 8, 16, 24 | 13.6-inch<br>2560 × 1664<br>256 GB, 512 GB, 1 TB, 2 TB |
| [15-inch, M2, 2023](https://support.apple.com/en-us/111346)<br>`Mac14,15` | **M2**<br>8 / 10 → 8, 16, 24 | 15.3-inch<br>2880 × 1864<br>256 GB, 512 GB, 1 TB, 2 TB |
| [13-inch, M2, 2022](https://support.apple.com/en-us/111867)<br>`Mac14,2` | **M2**<br>8 / 8 → 8, 16, 24<br>8 / 10 → 8, 16, 24 | 13.6-inch<br>2560 × 1664<br>256 GB, 512 GB, 1 TB, 2 TB |
| [13-inch, M1, 2020](https://support.apple.com/en-us/111883)<br>`MacBookAir10,1` | **M1**<br>8 / 7 → 8, 16<br>8 / 8 → 8, 16 | 13.3-inch<br>2560 × 1600<br>128 GB, 256 GB, 512 GB, 1 TB, 2 TB |

## MacBook Pro

MacBook Pro models have active cooling. A quiet fan can be normal at idle. [Apple’s Pro identification guide](https://support.apple.com/en-us/108052).

| Model and identifiers | CPU / GPU cores → RAM in GB | Original panel and SSD tiers |
| --- | --- | --- |
| [14-inch, M6, 2026](https://support.apple.com/en-us/148300)<br>`Mac18,1` | **M6**<br>12 / 12 → 16, 24, 32 | 14.2-inch<br>3024 × 1964<br>1 TB, 2 TB, 4 TB |
| [14-inch PROLED XDR, 2026](https://support.apple.com/en-us/148301)<br>`Mac17,11`<br>`Mac17,13` | **M5 Pro**<br>15 / 16 → 24, 48<br>18 / 20 → 24, 48, 64<br>**M5 Max**<br>18 / 32 → 36<br>18 / 40 → 48, 64, 128 | 14.2-inch<br>3024 × 1986<br>1 TB, 2 TB, 4 TB, 8 TB, 16 TB |
| [16-inch PROLED XDR, 2026](https://support.apple.com/en-us/148302)<br>`Mac17,10`<br>`Mac17,12` | **M5 Pro**<br>18 / 20 → 24, 48, 64<br>**M5 Max**<br>18 / 32 → 36<br>18 / 40 → 48, 64, 128 | 16.3-inch<br>3472 × 2266<br>1 TB, 2 TB, 4 TB, 8 TB, 16 TB |
| [14-inch, 2026](https://support.apple.com/en-us/126318)<br>`Mac17,7`<br>`Mac17,9` | **M5 Pro**<br>15 / 16 → 24, 48<br>18 / 20 → 24, 48, 64<br>**M5 Max**<br>18 / 32 → 36<br>18 / 40 → 48, 64, 128 | 14.2-inch<br>3024 × 1964<br>1 TB, 2 TB, 4 TB, 8 TB |
| [16-inch, 2026](https://support.apple.com/en-us/126319)<br>`Mac17,6`<br>`Mac17,8` | **M5 Pro**<br>18 / 20 → 24, 48, 64<br>**M5 Max**<br>18 / 32 → 36<br>18 / 40 → 48, 64, 128 | 16.2-inch<br>3456 × 2234<br>1 TB, 2 TB, 4 TB, 8 TB |
| [14-inch, M5, 2025](https://support.apple.com/en-us/125405)<br>`Mac17,2` | **M5**<br>10 / 10 → 16, 24, 32 | 14.2-inch<br>3024 × 1964<br>512 GB, 1 TB, 2 TB, 4 TB |
| [16-inch, 2024](https://support.apple.com/en-us/121554)<br>`Mac16,5`<br>`Mac16,7` | **M4 Pro**<br>14 / 20 → 24, 48<br>**M4 Max**<br>14 / 32 → 36<br>16 / 40 → 48, 64, 128 | 16.2-inch<br>3456 × 2234<br>512 GB, 1 TB, 2 TB, 4 TB, 8 TB |
| [14-inch, 2024](https://support.apple.com/en-us/121553)<br>`Mac16,6`<br>`Mac16,8` | **M4 Pro**<br>12 / 16 → 24, 48<br>14 / 20 → 24, 48<br>**M4 Max**<br>14 / 32 → 36<br>16 / 40 → 48, 64, 128 | 14.2-inch<br>3024 × 1964<br>512 GB, 1 TB, 2 TB, 4 TB, 8 TB |
| [14-inch, M4, 2024](https://support.apple.com/en-us/121552)<br>`Mac16,1` | **M4**<br>10 / 10 → 16, 24, 32 | 14.2-inch<br>3024 × 1964<br>512 GB, 1 TB, 2 TB |
| [16-inch, Nov 2023](https://support.apple.com/en-us/117737)<br>`Mac15,7`<br>`Mac15,9`<br>`Mac15,11` | **M3 Pro**<br>12 / 18 → 18, 36<br>**M3 Max**<br>14 / 30 → 36, 96<br>16 / 40 → 48, 64, 128 | 16.2-inch<br>3456 × 2234<br>512 GB, 1 TB, 2 TB, 4 TB, 8 TB |
| [14-inch, Nov 2023](https://support.apple.com/en-us/117736)<br>`Mac15,6`<br>`Mac15,8`<br>`Mac15,10` | **M3 Pro**<br>11 / 14 → 18, 36<br>12 / 18 → 18, 36<br>**M3 Max**<br>14 / 30 → 36, 96<br>16 / 40 → 48, 64, 128 | 14.2-inch<br>3024 × 1964<br>512 GB, 1 TB, 2 TB, 4 TB, 8 TB |
| [14-inch, M3, Nov 2023](https://support.apple.com/en-us/117735)<br>`Mac15,3` | **M3**<br>8 / 10 → 8, 16, 24 | 14.2-inch<br>3024 × 1964<br>512 GB, 1 TB, 2 TB |
| [16-inch, 2023](https://support.apple.com/en-us/111838)<br>`Mac14,6`<br>`Mac14,10` | **M2 Pro**<br>12 / 19 → 16, 32<br>**M2 Max**<br>12 / 30 → 32, 64<br>12 / 38 → 32, 64, 96 | 16.2-inch<br>3456 × 2234<br>512 GB, 1 TB, 2 TB, 4 TB, 8 TB |
| [14-inch, 2023](https://support.apple.com/en-us/111340)<br>`Mac14,5`<br>`Mac14,9` | **M2 Pro**<br>10 / 16 → 16, 32<br>12 / 19 → 16, 32<br>**M2 Max**<br>12 / 30 → 32, 64<br>12 / 38 → 32, 64, 96 | 14.2-inch<br>3024 × 1964<br>512 GB, 1 TB, 2 TB, 4 TB, 8 TB |
| [13-inch, M2, 2022](https://support.apple.com/en-us/111869)<br>`Mac14,7` | **M2**<br>8 / 10 → 8, 16, 24 | 13.3-inch<br>2560 × 1600<br>256 GB, 512 GB, 1 TB, 2 TB |
| [16-inch, 2021](https://support.apple.com/en-us/111901)<br>`MacBookPro18,1`<br>`MacBookPro18,2` | **M1 Pro**<br>10 / 16 → 16, 32<br>**M1 Max**<br>10 / 24 → 32, 64<br>10 / 32 → 32, 64 | 16.2-inch<br>3456 × 2234<br>512 GB, 1 TB, 2 TB, 4 TB, 8 TB |
| [14-inch, 2021](https://support.apple.com/en-us/111902)<br>`MacBookPro18,3`<br>`MacBookPro18,4` | **M1 Pro**<br>8 / 14 → 16, 32<br>10 / 14 → 16, 32<br>10 / 16 → 16, 32<br>**M1 Max**<br>10 / 24 → 32, 64<br>10 / 32 → 32, 64 | 14.2-inch<br>3024 × 1964<br>512 GB, 1 TB, 2 TB, 4 TB, 8 TB |
| [13-inch, M1, 2020](https://support.apple.com/en-us/111893)<br>`MacBookPro17,1` | **M1**<br>8 / 8 → 8, 16 | 13.3-inch<br>2560 × 1600<br>256 GB, 512 GB, 1 TB, 2 TB |

## MacBook Neo

The Neo is fanless. MacCheck uses [Stats’ model catalog](https://github.com/exelban/stats/blob/623dbb9e71541cd00d06fa603776bc0616016a67/Kit/plugins/SystemKit.swift) to cross-check the identifier and Apple for the hardware specifications.

| Model and identifiers | CPU / GPU cores → RAM in GB | Original panel and SSD tiers |
| --- | --- | --- |
| [13-inch, 2026](https://support.apple.com/en-us/126322)<br>`Mac17,5` | **A18 Pro**<br>6 / 5 → 8 | 13.0-inch<br>2408 × 1506<br>256 GB, 512 GB |

## Intel notebooks

MacCheck needs **macOS 13 Ventura or later**. Check the installed version under ** → About This Mac**. A compatible model may still have older software installed. An older operating system may lack security updates even when it launches the app. Review the current requirements for the software you actually need.

The compatibility entries use Apple’s lists for [MacBook Pro](https://support.apple.com/en-us/108052), [MacBook Air](https://support.apple.com/en-us/102869), [12-inch MacBook](https://support.apple.com/en-us/103257) and [Ventura](https://support.apple.com/en-us/102861). Intel model names can span two years. An original order code can help narrow them down. The app reads installed hardware separately.

### Eligible for the native app with a supported OS

| Identifier | Model | macOS compatibility |
| --- | --- | --- |
| `MacBookPro16,3` | MacBook Pro (13-inch, 2020, two Thunderbolt 3 ports) | Sequoia 15 |
| `MacBookPro16,2` | MacBook Pro (13-inch, 2020, four Thunderbolt 3 ports) | Tahoe 26 |
| `MacBookPro16,1` | MacBook Pro (16-inch, 2019) | Tahoe 26 |
| `MacBookPro16,4` | MacBook Pro (16-inch, 2019) | Tahoe 26 |
| `MacBookPro15,4` | MacBook Pro (13-inch, 2019, two Thunderbolt 3 ports) | Sequoia 15 |
| `MacBookPro15,3` | MacBook Pro (15-inch, 2019) | Sequoia 15 |
| `MacBookPro15,2` | MacBook Pro (13-inch, 2018 or 2019, four Thunderbolt 3 ports) | Sequoia 15 |
| `MacBookPro15,1` | MacBook Pro (15-inch, 2018 or 2019) | Sequoia 15 |
| `MacBookPro14,3` | MacBook Pro (15-inch, 2017) | Ventura 13 |
| `MacBookPro14,2` | MacBook Pro (13-inch, 2017, four Thunderbolt 3 ports) | Ventura 13 |
| `MacBookPro14,1` | MacBook Pro (13-inch, 2017, two Thunderbolt 3 ports) | Ventura 13 |
| `MacBookAir9,1` | MacBook Air (13-inch, 2020) | Sequoia 15 |
| `MacBookAir8,2` | MacBook Air (13-inch, 2019) | Sonoma 14 |
| `MacBookAir8,1` | MacBook Air (13-inch, 2018) | Sonoma 14 |
| `MacBook10,1` | MacBook (Retina, 12-inch, 2017) | Ventura 13 compatible |

### Identification only on older models

These models fall below the normal OS requirement. Do not modify system protections to run MacCheck. Use Apple’s tools and the [manual checklist](manual.md) instead.

| Identifier | Model | macOS compatibility |
| --- | --- | --- |
| `MacBookPro13,3` | MacBook Pro (15-inch, 2016) | Monterey 12 |
| `MacBookPro13,2` | MacBook Pro (13-inch, 2016, four Thunderbolt 3 ports) | Monterey 12 |
| `MacBookPro13,1` | MacBook Pro (13-inch, 2016, two Thunderbolt 3 ports) | Monterey 12 |
| `MacBookPro12,1` | MacBook Pro (13-inch, 2015) | Monterey 12 |
| `MacBookPro11,4` | MacBook Pro (15-inch, 2015) | Monterey 12 |
| `MacBookPro11,5` | MacBook Pro (15-inch, 2015) | Monterey 12 |
| `MacBookPro11,2` | MacBook Pro (15-inch, late 2013 or mid 2014) | Big Sur 11 |
| `MacBookPro11,3` | MacBook Pro (15-inch, late 2013 or mid 2014) | Big Sur 11 |
| `MacBookPro11,1` | MacBook Pro (13-inch, late 2013 or mid 2014) | Big Sur 11 |
| `MacBookAir7,2` | MacBook Air (13-inch, 2015 or 2017) | Monterey 12 |
| `MacBookAir7,1` | MacBook Air (11-inch, 2015) | Monterey 12 |
| `MacBookAir6,2` | MacBook Air (13-inch, 2013 or 2014) | Big Sur 11 |
| `MacBookAir6,1` | MacBook Air (11-inch, 2013 or 2014) | Big Sur 11 |
| `MacBook9,1` | MacBook (Retina, 12-inch, 2016) | Monterey 12 |
| `MacBook8,1` | MacBook (Retina, 12-inch, 2015) | Big Sur 11 |

For any model, verify the [seller’s right to transfer it](manual.md#witness-the-transfer-before-paying) and inspect the actual display, ports, battery and accessories before paying.
