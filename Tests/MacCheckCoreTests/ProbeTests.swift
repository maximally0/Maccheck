import XCTest
@testable import MacCheckCore

// Every value here is a synthetic parser fixture, never a reference measurement.
// No seller machine, device identifier, account or network is represented.
private extension Array where Element == Finding {
    subscript(field: String) -> Finding? { first { $0.id == field } }
}

final class ProbeIdentityTests: XCTestCase {
    func testCatalogFamiliesAndCooling() {
        let cases = [
            ("MacBookAir10,1", "M1", "Fanless"), ("MacBookPro18,2", "M1", "Active"),
            ("Mac14,2", "M2", "Fanless"), ("Mac14,5", "M2", "Active"),
            ("Mac15,12", "M3", "Fanless"), ("Mac15,9", "M3", "Active"),
            ("Mac16,13", "M4", "Fanless"), ("Mac16,1", "M4", "Active"),
            ("Mac17,2", "M5", "Active"), ("Mac17,10", "M5", "Active"),
            ("Mac17,5", "A18", "Fanless"), ("Mac18,1", "M6", "Active"),
            ("MacBookPro15,1", "Intel", "Active"), ("MacBookAir9,1", "Intel", "Active"),
            ("MacBook10,1", "Intel", "Fanless")
        ]
        for (id, family, cooling) in cases {
            XCTAssertEqual(MacBookCatalog.family(id), family, id)
            XCTAssertEqual(MacBookCatalog.cooling(id), cooling, id)
        }
        XCTAssertNil(MacBookCatalog.model("Mac18,5"), "A desktop must not be mislabeled as a notebook")
        XCTAssertNil(MacBookCatalog.cooling("Mac99,9"))
        XCTAssertNil(MacBookCatalog.family("Mac99,9"))
        XCTAssertTrue(MacBookCatalog.model("MacBookPro15,1")?.contains("2018 or 2019") == true)
    }

    func testSyntheticAppleSiliconJSON() {
        let synthetic = """
        {
          "SPHardwareDataType": [{
            "machine_model": "Mac15,12",
            "chip_type": "Apple M3",
            "machine_name": "MacBook Air",
            "serial_number": "DEMO123456",
            "model_number": "DEMO3LL/A",
            "boot_rom_version": "100.00.10.2.0",
            "platform_UUID": "never-report-this"
          }],
          "SPDisplaysDataType": [{
            "sppci_model": "Apple M3",
            "sppci_cores": "10",
            "spdisplays_ndrvs": [
              {"_spdisplays_pixels": "2000 x 1000", "spdisplays_connection_type": "spdisplays_external"},
              {"_spdisplays_pixels": "2560 x 1664", "spdisplays_connection_type": "spdisplays_internal"}
            ]
          }]
        }
        """
        var probe = HardwareProbe(report: ProbeValue.json(Data(synthetic.utf8)))
        probe.serial = "DEMO123456"
        probe.coreCounts = ["cpu": 8, "performance": 4, "efficiency": 4]
        let result = probe.findings()
        XCTAssertEqual(result["hardware.model"]?.value, "MacBook Air (13-inch, M3, 2024)")
        XCTAssertEqual(result["hardware.chip"]?.value, "Apple M3")
        XCTAssertEqual(result["hardware.serial"]?.sensitive, true)
        XCTAssertEqual(result["hardware.serialmatch"]?.status, .passed)
        XCTAssertEqual(result["hardware.number"]?.value, "DEMO3LL/A")
        XCTAssertEqual(result["hardware.gpu"]?.value, "10")
        XCTAssertEqual(result["hardware.performance"]?.value, "4")
        XCTAssertEqual(result["hardware.efficiency"]?.value, "4")
        XCTAssertEqual(result["hardware.firmware"]?.value, "100.00.10.2.0")
        XCTAssertEqual(result["display.panel"]?.value, "2560 x 1664")
        XCTAssertFalse(String(describing: result).contains("never-report-this"))
        XCTAssertEqual(Set(result.map(\.id)).count, result.count)
    }

    func testSerialAndChipConflictAreNotConcealed() {
        let probe = HardwareProbe(report: ["SPHardwareDataType": [["machine_model": "Mac14,2", "serial_number": "DEMO123456"]]],
                                  machineID: "Mac15,12", serial: "DEMO987654", chipName: "Apple M4 Max")
        let result = probe.findings()
        XCTAssertEqual(result["hardware.serialmatch"]?.status, .failed)
        XCTAssertEqual(result["hardware.serialmatch"]?.critical, true)
        XCTAssertEqual(result["hardware.chipmatch"]?.status, .warning)
        XCTAssertEqual(result["hardware.modelmatch"]?.status, .warning)
    }

    func testMissingFieldsDoNotImplySerialAgreementOrZeroCores() {
        let result = HardwareProbe().findings()
        XCTAssertEqual(result["hardware.serialmatch"]?.status, .inconclusive)
        XCTAssertEqual(result["hardware.gpu"]?.status, .unsupported)
        XCTAssertNil(result["hardware.serial"])
        XCTAssertNil(result["hardware.performance"])
        XCTAssertNil(result["hardware.efficiency"])
    }

    func testIdenticalSerialPlaceholdersCannotPass() {
        for serial in ["0000000000", "XXXXXXXXXXXX", "1234567890", "SERIALNUMBER"] {
            let hw = HardwareProbe(report: ["SPHardwareDataType": [["serial_number": serial]]], serial: serial)
            let rows = hw.findings()
            XCTAssertEqual(rows["hardware.serial"]?.sensitive, true)
            XCTAssertEqual(rows["hardware.serialquality"]?.status, .warning)
            XCTAssertEqual(rows["hardware.serialmatch"]?.status, .inconclusive)
        }
    }

    func testUnknownAndInjectedValuesAreNotEchoed() {
        let attack = "<script>do-not-persist</script>"
        let probe = HardwareProbe(report: ["SPHardwareDataType": [["machine_name": attack, "model_number": attack, "boot_rom_version": attack]]],
                                  machineID: attack, serial: attack, chipName: attack, gpuName: attack)
        XCTAssertFalse(String(describing: probe.findings()).contains("do-not-persist"))
        XCTAssertNil(ProbeValue.number(true))
        XCTAssertNil(ProbeValue.int(false, in: 0...1))
        XCTAssertNil(ProbeValue.int(Double.nan, in: 0...100))
        XCTAssertNil(ProbeValue.int(1.5, in: 0...10))
        XCTAssertNil(ProbeValue.bool("enabled"))
        XCTAssertNil(ProbeValue.text(String(repeating: "a", count: 600)))
        XCTAssertTrue(ProbeValue.plist(Data("broken".utf8)).isEmpty)
        XCTAssertTrue(ProbeValue.json(Data("broken".utf8)).isEmpty)
    }

    func testIntelBrandAndChipMatch() {
        let brand = "Intel(R) Core(TM) i5-8257U CPU @ 1.40GHz"
        let result = HardwareProbe(machineID: "MacBookPro15,4", chipName: brand).findings()
        XCTAssertEqual(result["hardware.chip"]?.value, brand)
        XCTAssertNil(result["hardware.chipmatch"])
    }

    func testIntelYearIsRefinedOnlyByPublishedSalesCodes() {
        let cases = [
            ("MacBookPro15,1", "MR942LL/A", "2018"), ("MacBookPro15,1", "MV922HN/A", "2019"),
            ("MacBookPro15,2", "MR9U2J/A", "2018"), ("MacBookPro15,2", "MV9A2LL/A", "2019"),
            ("MacBookAir7,2", "MJVE2HN/A", "2015"), ("MacBookAir7,2", "MQD42LL/A", "2017"),
            ("MacBookAir6,1", "MD711LL/A", "2013"), ("MacBookAir6,1", "MD711LL/B", "2014"),
            ("MacBookPro11,1", "MGX82LL/A", "mid 2014"), ("MacBookPro11,2", "ME294LL/A", "late 2013")
        ]
        for (model, part, year) in cases {
            let profile: ProbeMap = ["SPHardwareDataType": [["machine_model": model, "model_number": part]]]
            let label = HardwareProbe(report: profile).findings()["hardware.model"]?.value ?? ""
            XCTAssertTrue(label.contains(year), label)
            XCTAssertFalse(label.contains(" or "), label)
        }
        for code in ["Z0EXAMPLE/A", "MR9U2J/A", "MV922LL/B", "MV922"] {
            XCTAssertEqual(MacBookCatalog.model("MacBookPro15,1", part: code), MacBookCatalog.model("MacBookPro15,1"))
        }
        XCTAssertEqual(MacBookCatalog.intelSupport("MacBookPro16,2", installedMajor: 26)?.value, "Tahoe 26")
        XCTAssertEqual(MacBookCatalog.intelSupport("MacBookPro16,3", installedMajor: 26)?.status, .warning)
        XCTAssertEqual(MacBookCatalog.intelSupport("MacBookAir8,1", installedMajor: 14)?.status, .info)
        XCTAssertNil(MacBookCatalog.intelSupport("MacBookAir10,1", installedMajor: 27))
    }

    func testPhysicalCoreCountsRemainSeparateFromPowerPolicy() {
        XCTAssertEqual(HardwareProbe.profileCPU("proc 8:4:4"), 8)
        XCTAssertEqual(HardwareProbe.profileCPU("proc 18:6:0:12"), 18)
        XCTAssertEqual(HardwareProbe.profileCPU("proc 18:6:12:0"), 18)
        XCTAssertNil(HardwareProbe.profileCPU("proc 10:6:0:8"))
        XCTAssertNil(HardwareProbe.profileCPU("proc 10:6:4 extra"))
        var probe = HardwareProbe(report: ["SPHardwareDataType": [["number_processors": "proc 8:4:4"]],
                                           "SPDisplaysDataType": [["sppci_model": "Apple M3", "sppci_cores": 10]]],
                                  machineID: "Mac15,12", chipName: "Apple M3", gpuCores: 8)
        XCTAssertEqual(probe.findings()["hardware.cpu"]?.value, "8")
        XCTAssertNil(probe.findings()["hardware.performance"])
        probe.coreCounts = ["cpu": 8, "available": 6]
        let rows = probe.findings()
        XCTAssertEqual(rows["hardware.availablecpu"]?.value, "6")
        XCTAssertEqual(rows["hardware.cpu"]?.value, "8")
        XCTAssertNil(rows["hardware.cpumatch"])
        XCTAssertEqual(rows["hardware.gpumatch"]?.status, .warning)
        probe.coreCounts["cpu"] = 12
        XCTAssertEqual(probe.findings()["hardware.cpumatch"]?.status, .warning)
    }
}

final class ProbeBatteryTests: XCTestCase {
    func testAppleSiliconNormalisedCapacityIsNotMilliampHours() {
        let probe = BatteryProbe(registry: ["MaxCapacity": 100, "CurrentCapacity": 76, "CycleCount": 254, "DesignCapacity": 5100])
        let results = probe.findings(model: "Mac14,2")
        XCTAssertEqual(probe.sample?.percent, 76)
        XCTAssertEqual(results["battery.cycles"]?.value, "254")
        XCTAssertNil(results["battery.full"])
        XCTAssertNil(results["battery.remaining"])
        XCTAssertEqual(results["battery.health"]?.status, .inconclusive)
    }

    func testSignedCurrentVoltageTemperatureAndHealth() {
        let profile: ProbeMap = ["SPPowerDataType": [["sppower_battery_health_info": [
            "sppower_battery_health_maximum_capacity": "91%", "sppower_battery_health": "Good"
        ]]]]
        let probe = BatteryProbe(registry: ["MaxCapacity": 100, "CurrentCapacity": 74, "AppleRawMaxCapacity": 4500,
                                            "AppleRawCurrentCapacity": 3400, "DesignCapacity": 5000, "CycleCount": 0,
                                            "Amperage": NSNumber(value: UInt64.max - 999), "Voltage": 12000, "Temperature": 3100],
                                 source: ["Current Capacity": 73, "Max Capacity": 100, "Power Source State": "Battery Power"],
                                 powerProfile: profile)
        XCTAssertEqual(probe.sample, PowerSample(percent: 73, temperatureC: 31, onAC: false, currentMA: -1000, voltageMV: 12000))
        let r = probe.findings(model: "Mac14,2")
        XCTAssertEqual(r["battery.health"]?.value, "91%")
        XCTAssertEqual(r["battery.ratio"]?.value, "90.0%")
        XCTAssertEqual(r["battery.cycles"]?.value, "0")
        XCTAssertEqual(r["battery.condition"]?.status, .passed)
        XCTAssertEqual(r["battery.flow"]?.value, "-12.00 W")
        XCTAssertEqual(r["battery.remaining"]?.value, "3400 mAh")
        XCTAssertEqual(r["battery.full"]?.value, "4500 mAh")
        XCTAssertEqual(Set(r.map(\.id)).count, r.count)
    }

    func testCurrentAndVoltageBoundaries() {
        XCTAssertEqual(BatteryProbe.current(NSNumber(value: UInt32.max - 299)), -300)
        XCTAssertEqual(BatteryProbe.current(1200), 1200)
        XCTAssertEqual(BatteryProbe.current(-1200), -1200)
        XCTAssertNil(BatteryProbe.current(1_000_000))
        XCTAssertNil(BatteryProbe.current(1.25))
        XCTAssertNil(BatteryProbe.current(NSNull()))
        XCTAssertNil(BatteryProbe(registry: ["Voltage": 0]).sample?.voltageMV)
    }

    func testPowerProfileFallbackAndPrivatePackInformation() {
        let data = """
        {"SPPowerDataType":[
          {"_name":"spbattery_information",
           "sppower_battery_health_info":{"sppower_battery_health":"Good","sppower_battery_health_maximum_capacity":"86\u{00A0}%","sppower_battery_cycle_count":205},
           "sppower_battery_charge_info":{"sppower_battery_is_charging":"TRUE","sppower_battery_state_of_charge":55},
           "sppower_battery_model_info":{"sppower_battery_serial_number":"SYNTHETICPACK1","sppower_battery_firmware_version":"0a00",
                                         "sppower_battery_cell_revision":"010a","sppower_battery_hardware_revision":"hidden-identifier"}},
          {"_name":"sppower_ac_charger_information","sppower_ac_charger_watts":"70","sppower_battery_charger_connected":"TRUE"}
        ]}
        """
        let battery = BatteryProbe(powerProfile: ProbeValue.json(Data(data.utf8)))
        let rows = battery.findings(model: "Mac16,12")
        XCTAssertEqual(battery.sample?.percent, 55)
        XCTAssertEqual(battery.sample?.charging, true)
        XCTAssertEqual(battery.sample?.onAC, true)
        XCTAssertEqual(rows["battery.adapterwatts"]?.value, "70 W")
        XCTAssertEqual(rows["battery.serial"]?.sensitive, true)
        XCTAssertEqual(rows["battery.health"]?.value, "86%")
        XCTAssertEqual(rows["battery.firmware"]?.value, "0a00")
        XCTAssertEqual(rows["battery.cellrevision"]?.value, "010a")
        XCTAssertNil(rows["battery.revision"])
        XCTAssertFalse(String(describing: rows.filter { !$0.sensitive }).contains("SYNTHETICPACK1"))
        XCTAssertFalse(String(describing: rows).contains("hidden-identifier"))
    }

    func testInstantaneousCurrentFailureModesAndNominalCapacity() {
        var battery = BatteryProbe(registry: ["InstantAmperage": -420, "Amperage": 0, "AppleRawMaxCapacity": 4610,
                                              "NominalChargeCapacity": 4800], source: ["Internal Failure": true])
        let rows = battery.findings(model: nil)
        XCTAssertEqual(rows["battery.current"]?.value, "-420 mA")
        XCTAssertEqual(rows["battery.averagecurrent"]?.value, "0 mA")
        XCTAssertEqual(rows["battery.nominal"]?.value, "4800 mAh")
        XCTAssertEqual(rows["battery.failure"]?.critical, true)
        battery.source = ["BatteryFailureModes": ["Cell Imbalance", "hidden-identifier"]]
        let faults = battery.findings(model: nil)
        XCTAssertEqual(faults["battery.failure"]?.value, "Cell Imbalance")
        XCTAssertFalse(String(describing: faults).contains("hidden-identifier"))
        battery.source = ["Is Present": false]
        XCTAssertNil(battery.sample)
    }

    func testIntelAbsoluteCapacityFallbackAndServiceIndicators() {
        let probe = BatteryProbe(registry: ["MaxCapacity": 3000, "CurrentCapacity": 1500, "DesignCapacity": 5000,
                                            "CycleCount": 1000, "Temperature": 4500, "ExternalConnected": true],
                                 source: ["BatteryHealth": "Service Recommended"],
                                 adapter: ["Watts": 60, "Model": "A0001", "SerialNumber": "SAMPLE9999"])
        let r = probe.findings(model: "MacBookPro15,1")
        XCTAssertEqual(probe.sample?.percent, 50)
        XCTAssertEqual(r["battery.health"]?.status, .warning)
        XCTAssertEqual(r["battery.cycles"]?.status, .warning)
        XCTAssertEqual(r["battery.condition"]?.status, .warning)
        XCTAssertEqual(r["battery.temperature"]?.critical, true)
        XCTAssertEqual(r["battery.adapterwatts"]?.value, "60 W")
        XCTAssertEqual(r["battery.adapterserial"]?.sensitive, true)
        XCTAssertEqual(r["battery.adapter"]?.value, "A0001")
    }

    func testSMBusDateRejectsImpossibleDaysAndUnknownEncodings() {
        func encoded(_ year: Int, _ month: Int, _ day: Int) -> Int { ((year - 1980) << 9) | (month << 5) | day }
        let year2025 = Date(timeIntervalSince1970: 1_735_689_600)
        XCTAssertEqual(BatteryProbe.manufactureDate(encoded(2024, 2, 29), now: year2025), "2024-02-29")
        XCTAssertNil(BatteryProbe.manufactureDate(encoded(2023, 2, 29), now: year2025))
        XCTAssertNil(BatteryProbe.manufactureDate(encoded(2026, 1, 1), now: year2025))
        XCTAssertNil(BatteryProbe.manufactureDate(0))
        XCTAssertNil(BatteryProbe.manufactureDate(UInt64.max))
    }

    func testMissingBatteryUnknownCyclesAndPlausibilityChecks() {
        XCTAssertNil(BatteryProbe().sample)
        XCTAssertNil(BatteryProbe(registry: ["BatteryInstalled": false]).sample)
        let probe = BatteryProbe(registry: ["CurrentCapacity": 120, "MaxCapacity": 100, "DesignCapacity": 0, "Temperature": 0])
        XCTAssertNil(probe.sample?.percent)
        XCTAssertNil(probe.sample?.temperatureC)
        let r = probe.findings(model: "MacBookAir10,1")
        XCTAssertEqual(r["battery.cycles"]?.status, .unsupported)
        XCTAssertEqual(r["battery.health"]?.status, .inconclusive)
        XCTAssertEqual(r["battery.condition"]?.status, .inconclusive)
        XCTAssertNil(r["battery.design"])
    }

    func testBatteryFaultAndInconsistentStates() {
        let probe = BatteryProbe(registry: ["ExternalConnected": false, "Amperage": 500, "Voltage": 12000],
                                 source: ["BatteryFailureModes": ["Charge Over-Temperature"], "BatteryHealthCondition": "Permanent Battery Failure"])
        let r = probe.findings(model: nil)
        XCTAssertEqual(r["battery.condition"]?.critical, true)
        XCTAssertEqual(r["battery.failure"]?.status, .failed)
        XCTAssertEqual(r["battery.consistency"]?.status, .warning)
    }
}

final class ProbeSecurityTests: XCTestCase {
    func testManagementCannotBeOverriddenByManualPasses() {
        let probe = SecurityProbe(enrollment: "Enrolled via DEP: Yes\nMDM enrollment: Yes (User Approved)\nMDM server: https://private.example.com/device",
                                  profiles: "testuser[1] attribute: profileIdentifier: secret.profile.name",
                                  profile: ["SPHardwareDataType": [["activation_lock_status": "activation_lock_enabled"]]])
        let results = probe.findings()
        for id in ["security.mdm", "security.ade", "security.activation"] {
            XCTAssertEqual(results[id]?.status, .failed)
            XCTAssertEqual(results[id]?.critical, true)
        }
        XCTAssertEqual(results["security.profiles"]?.status, .warning)
        for secret in ["private.example.com", "testuser", "secret.profile.name"] {
            XCTAssertFalse(String(describing: results).contains(secret))
        }
        var inspection = Inspection()
        inspection.phase = .completed
        inspection.measurements = results
        for item in ManualCatalog.items { inspection.manual[item.id] = ManualResponse(status: .passed) }
        let assessment = inspection.assessment()
        XCTAssertNil(assessment.score)
        XCTAssertFalse(assessment.critical.isEmpty)
        XCTAssertEqual(assessment.decision, "Do not pay")
    }

    func testNegativeEnrollmentNeverPurportsToProveOwnership() {
        let probe = SecurityProbe(enrollment: "Enrolled via DEP: No\nMDM enrollment: No",
                                  profiles: "There are no configuration profiles installed for user 'Synthetic'.",
                                  profile: ["SPHardwareDataType": [["activation_lock_status": "activation_lock_disabled"]],
                                            "SPiBridgeDataType": [["ibridge_secure_boot": "Full Security"]]],
                                  sip: "System Integrity Protection status: enabled.",
                                  signedVolume: "Authenticated Root status: enabled",
                                  gatekeeper: "assessments enabled", fileVault: "FileVault is On.")
        let r = probe.findings()
        for id in ["security.mdm", "security.ade", "security.activation", "security.profiles"] {
            XCTAssertEqual(r[id]?.status, .info)
            XCTAssertEqual(r[id]?.critical, false)
        }
        XCTAssertEqual(r["security.sip"]?.status, .passed)
        XCTAssertEqual(r["security.ssv"]?.status, .passed)
        XCTAssertEqual(r["security.gatekeeper"]?.status, .passed)
        XCTAssertEqual(r["security.filevault"]?.value, "On")
        XCTAssertEqual(r["security.boot"]?.value, "Full Security")
        XCTAssertFalse(String(describing: r).contains("Synthetic"))
        XCTAssertFalse(Assessment(phase: .completed, findings: r).outstandingOwnership.isEmpty)
    }

    func testUnrecognizedOutputNeverBecomesNo() {
        for text in [nil, "", "MDM enrollment: Not available", "MDM enrollment: No, but managed",
                     "MDM enrollment: No (User Approved)", "MDM enrollment: No\nMDM enrollment: Unclear",
                     "error MDM enrollment: No", "MDM enrollment: No\nMDM enrollment: No", "Inscription MDM : non"] as [String?] {
            let r = SecurityProbe(enrollment: text).findings()
            XCTAssertEqual(r["security.mdm"]?.status, .inconclusive)
            XCTAssertEqual(r["security.ade"]?.status, .inconclusive)
            XCTAssertEqual(r["security.activation"]?.status, .inconclusive)
            XCTAssertEqual(r["security.sip"]?.status, .inconclusive)
            XCTAssertEqual(r["security.gatekeeper"]?.status, .inconclusive)
            XCTAssertEqual(r["security.boot"]?.status, .inconclusive)
        }
    }

    func testConflictingPositiveAndDisabledProtections() {
        let probe = SecurityProbe(enrollment: "MDM enrollment: Yes\nMDM enrollment: No\nEnrolled via ADE: Yes",
                                  profile: ["SPiBridgeDataType": [["ibridge_secure_boot": "Reduced Security"]]],
                                  sip: "System Integrity Protection status: unknown (Custom Configuration).",
                                  signedVolume: "Authenticated Root status: disabled", gatekeeper: "assessments disabled")
        let r = probe.findings()
        XCTAssertEqual(r["security.mdm"]?.critical, true)
        XCTAssertEqual(r["security.ade"]?.critical, true)
        for key in ["security.sip", "security.ssv", "security.gatekeeper", "security.boot"] {
            XCTAssertEqual(r[key]?.status, .warning)
        }
    }

    func testConflictingManagementAndBootSignalsRequireReview() {
        let probe = SecurityProbe(enrollment: "MDM enrollment: No\nMDM server: https://hidden.invalid/account\nEnrolled via ADE: Yes (hidden-type)",
                                  profile: ["SPHardwareDataType": [["activation_lock_status": "disabled"], ["activation_lock_status": "enabled"]],
                                            "SPiBridgeDataType": [["ibridge_secure_boot": "Full Security"], ["ibridge_secure_boot": "Reduced Security"]]],
                                  sip: "System Integrity Protection status: enabled (unrecognized).")
        let rows = probe.findings()
        XCTAssertEqual(rows["security.mdm"]?.status, .inconclusive)
        XCTAssertEqual(rows["security.mdmserver"]?.critical, true)
        XCTAssertEqual(rows["security.ade"]?.critical, true)
        XCTAssertEqual(rows["security.activation"]?.critical, true)
        XCTAssertEqual(rows["security.sip"]?.status, .inconclusive)
        XCTAssertEqual(rows["security.boot"]?.status, .warning)
        XCTAssertFalse(String(describing: rows).contains("hidden"))
    }
}

final class ProbeStorageTests: XCTestCase {
    var disk: ProbeMap {
        ["DeviceIdentifier": "disk2", "Internal": true, "WholeDisk": true, "VirtualOrPhysical": "Physical",
         "SolidState": true, "RemovableMedia": false, "TotalSize": 500_277_790_720, "SMARTStatus": "Verified"]
    }

    func testInternalPhysicalFilterRejectsOtherDisksAndPartitionNames() {
        let list: ProbeMap = ["WholeDisks": ["disk2", "disk0s1", "/dev/disk1", "disk2", "disk2;echo", "disk4", "disk10000"]]
        XCTAssertEqual(StorageProbe.diskIDs(list), ["disk2", "disk4"])
        XCTAssertTrue(StorageProbe.isInternalPhysical(disk, requested: "disk2"))
        XCTAssertFalse(StorageProbe.isInternalPhysical(disk, requested: "disk0"))
        for (name, value) in ["Internal": false, "WholeDisk": false,
                              "VirtualOrPhysical": "Virtual", "RemovableMedia": true, "Ejectable": true] as ProbeMap {
            var modified = disk
            modified[name] = value
            XCTAssertFalse(StorageProbe.isInternalPhysical(modified, requested: "disk2"), name)
        }
        var invalid = disk
        invalid.removeValue(forKey: "Internal")
        XCTAssertFalse(StorageProbe.isInternalPhysical(invalid, requested: "disk2"))
    }

    func testAppleFabricUnknownKindNeedsIndependentWholeDiskEvidence() {
        let apple = disk.merging([
            "VirtualOrPhysical": "Unknown", "ParentWholeDisk": "disk2", "Content": "GUID_partition_scheme",
            "BusProtocol": "Apple Fabric", "Ejectable": false, "RemovableMediaOrExternalDevice": false
        ]) { _, new in new }
        XCTAssertFalse(StorageProbe.isInternalPhysical(apple, requested: "disk2"))
        XCTAssertTrue(StorageProbe.isInternalPhysical(apple, requested: "disk2", listedAsPhysical: true))
        let violations: ProbeMap = [
            "BusProtocol": "USB", "ParentWholeDisk": "disk0", "Content": "Apple_APFS", "VirtualOrPhysical": "Virtual",
            "WholeDisk": false, "SystemImage": true, "Internal": false, "Removable": true, "Ejectable": true,
            "RemovableMediaOrExternalDevice": true, "SolidState": false
        ]
        for (key, value) in violations {
            var suspect = apple
            suspect[key] = value
            XCTAssertFalse(StorageProbe.isInternalPhysical(suspect, requested: "disk2", listedAsPhysical: true), key)
        }
    }

    func testDiskutilNamedSMARTCountersInRealPlistShape() throws {
        var info = disk
        info["SMARTDeviceSpecificKeysMayVaryNotGuaranteed"] = [
            "AVAILABLE_SPARE": 99, "AVAILABLE_SPARE_THRESHOLD": 90, "PERCENTAGE_USED": 24,
            "DATA_UNITS_READ_0": 1_000_000, "DATA_UNITS_READ_1": 0, "POWER_ON_HOURS_0": 556,
            "POWER_ON_HOURS_1": 0, "MEDIA_ERRORS_0": 1, "MEDIA_ERRORS_1": 0, "TEMPERATURE": 311,
            "UNSAFE_SHUTDOWNS_0": 43, "UNSAFE_SHUTDOWNS_1": 0, "IGNORED": "do-not-copy"
        ] as ProbeMap
        let data = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        let rows = StorageProbe(info: ProbeValue.plist(data)).findings()
        XCTAssertEqual(rows["storage.wear"]?.value, "24%")
        XCTAssertEqual(rows["storage.read"]?.value, "0.512 TB")
        XCTAssertEqual(rows["storage.hours"]?.value, "556 h")
        XCTAssertEqual(rows["reliability.unsafe"]?.value, "43")
        XCTAssertEqual(rows["storage.temperature"]?.value, "37.9 °C")
        XCTAssertEqual(rows["storage.mediaerrors"]?.critical, true)
        XCTAssertTrue(ScanPlan.shouldStop(after: rows))
        XCTAssertNil(rows["storage.nvmecritical"], "A missing warning byte cannot become zero.")
        XCTAssertNil(rows["storage.written"])
        XCTAssertFalse(String(describing: rows).contains("do-not-copy"))
        XCTAssertEqual(Set(rows.map(\.id)).count, rows.count)
    }

    func testDiskutilIncompleteCountersAndAbsentMetricsNeverInventZero() {
        var info = disk
        info["SMARTDeviceSpecificKeysMayVaryNotGuaranteed"] = [
            "AVAILABLE_SPARE": 3, "AVAILABLE_SPARE_THRESHOLD": 5, "CRITICAL_WARNING": 4,
            "PERCENTAGE_USED": -1, "MEDIA_ERRORS_0": 0, "MEDIA_ERRORS_1": 3,
            "DATA_UNITS_READ_0": 678, "DATA_UNITS_WRITTEN_0": 0, "DATA_UNITS_WRITTEN_1": 1
        ]
        let rows = StorageProbe(info: info).findings()
        XCTAssertEqual(rows["storage.wear"]?.status, .unsupported)
        XCTAssertEqual(rows["storage.nvmecritical"]?.critical, true)
        XCTAssertEqual(rows["storage.spare"]?.critical, true)
        XCTAssertEqual(rows["storage.mediaerrors"]?.status, .inconclusive)
        XCTAssertNil(rows["storage.read"])
        XCTAssertNil(rows["storage.written"])
        info["SolidState"] = false
        XCTAssertNil(NVMeProbe(diskutil: info))
        info["SolidState"] = true
        info["SMARTDeviceSpecificKeysMayVaryNotGuaranteed"] = ["TEMPERATURE": 310]
        XCTAssertNil(NVMeProbe(diskutil: info))
    }

    func testCapacityAndSMARTStatusAreSeparateFromWear() {
        let r = StorageProbe(info: disk).findings()
        XCTAssertEqual(r["storage.capacity"]?.value, "500.3 GB")
        XCTAssertEqual(r["storage.smart"]?.status, .passed)
        XCTAssertEqual(r["storage.wear"]?.status, .unsupported)
        var failing = disk
        failing["SMARTStatus"] = "Failing"
        XCTAssertEqual(StorageProbe(info: failing).findings()["storage.smart"]?.critical, true)
        XCTAssertEqual(StorageProbe(info: [:]).findings()["storage.smart"]?.status, .unsupported)
    }

    func testAPFSVerificationEligibilityAndResult() {
        var info: ProbeMap = ["Internal": true, "FilesystemType": "apfs", "MountPoint": "/"]
        XCTAssertTrue(StorageProbe.canVerify(info))
        info["MountPoint"] = "/Volumes/Test"
        XCTAssertFalse(StorageProbe.canVerify(info))
        XCTAssertEqual(StorageProbe.verification(nil).status, .inconclusive)
        XCTAssertEqual(StorageProbe.verification("File system check exit code is 1").status, .inconclusive)
        XCTAssertEqual(StorageProbe.verification("File system check exit code is 1\nFile system check exit code is 0").status, .inconclusive)
        XCTAssertEqual(StorageProbe.verification("File system check exit code is 0\nFinished").status, .passed)
    }

    func testNVMeSyntheticLogAndByteOrder() throws {
        var bytes = [UInt8](repeating: 0, count: 512)
        bytes[1] = 50
        bytes[2] = 1
        bytes[3] = 99
        bytes[4] = 10
        bytes[5] = 12
        bytes[48] = 64
        bytes[49] = 66
        bytes[50] = 15
        bytes[128] = 23
        bytes[129] = 1
        bytes[144] = 4
        bytes[196] = 3
        let r = try XCTUnwrap(NVMeProbe(bytes)).findings()
        XCTAssertEqual(r["storage.wear"]?.value, "12%")
        XCTAssertEqual(r["storage.written"]?.value, "0.512 TB")
        XCTAssertEqual(r["storage.temperature"]?.value, "32.9 °C")
        XCTAssertEqual(r["storage.hours"]?.value, "279 h")
        XCTAssertEqual(r["storage.hotminutes"]?.value, "3 min")
        XCTAssertEqual(r["reliability.unsafe"]?.value, "4")
        XCTAssertEqual(r["storage.nvmecritical"]?.status, .passed)
        XCTAssertEqual(r["storage.mediaerrors"]?.value, "0")
    }

    func testNVMeFlagsAndOverflowDoNotBecomeZero() throws {
        var bytes = [UInt8](repeating: 0, count: 512)
        bytes[0] = 0b00001100
        bytes[3] = 5
        bytes[4] = 10
        bytes[5] = 150
        bytes[160] = 1
        let r = try XCTUnwrap(NVMeProbe(bytes)).findings()
        XCTAssertEqual(r["storage.mediaerrors"]?.critical, true)
        XCTAssertEqual(r["storage.nvmecritical"]?.status, .failed)
        XCTAssertEqual(r["storage.spare"]?.critical, true)
        XCTAssertEqual(r["storage.wear"]?.status, .warning)
        bytes[168] = 1
        XCTAssertEqual(NVMeProbe(bytes)?.findings()["storage.mediaerrors"]?.status, .inconclusive)
        XCTAssertNil(NVMeProbe([UInt8](repeating: 0, count: 512)))
        XCTAssertNil(NVMeProbe([UInt8](repeating: 255, count: 512)))
        XCTAssertNil(NVMeProbe(Array(bytes.dropLast())))
    }
}

final class ProbeEnvironmentTests: XCTestCase {
    func testPressureAndThermalLimits() {
        let r = ThermalProbe(pressure: "Serious", powerManagement: " CPU_Speed_Limit = 68\n CPU_Scheduler_Limit = 100",
                             sensors: [["type": "temperature", "current-value": 58 * 65536, "location": "CPU 0"],
                                       ["type": "temperature", "current-value": 65 * 65536, "location": "CPU 1"],
                                       ["type": "fanspeed", "current-value": 1920 * 65536]]).findings()
        XCTAssertEqual(r["thermal.pressure"]?.critical, true)
        XCTAssertEqual(r["thermal.speedlimit"]?.status, .warning)
        XCTAssertEqual(r["thermal.scheduler"]?.value, "100%")
        XCTAssertEqual(r["thermal.sensor.cpu"]?.value, "65.0 °C")
        XCTAssertEqual(r["thermal.sensor.gpu"]?.status, .unsupported)
        XCTAssertEqual(r["thermal.fans"]?.value, "1920 rpm")
        XCTAssertNil(r["thermal.cpu"], "Sensor IDs must not collide with benchmark thermal observations")
        XCTAssertEqual(ThermalProbe(pressure: "Nominal", cooling: "Fanless").findings()["thermal.fans"]?.status, .info)
        let hot = ThermalProbe(pressure: "Nominal", sensors: [["type": "temperature", "current-value": 105 * 65536, "location": "GPU 0"]])
        XCTAssertTrue(ScanPlan.shouldStop(after: hot.findings()))
    }

    func testConnectionMetadataContainsNoPeerNames() {
        let profile: ProbeMap = [
            "SPBluetoothDataType": [["controller_properties": ["controller_state": "attrib_on", "controller_address": "private-id"],
                                     "device_connected": [["private-peer": ["address": "private-id"]]]]],
            "SPUSBDataType": [["_name": "private-usb"]]
        ]
        let r = ConnectivityProbe(profile: profile, wifiOn: true, wifiRoute: true, wifiSignal: -50, wifiNoise: -95, wifiRate: 867).findings()
        XCTAssertEqual(r["peripherals.bluetooth"]?.value, "On")
        XCTAssertEqual(r["peripherals.connected"]?.value, "1")
        XCTAssertEqual(r["peripherals.rate"]?.value, "867.0 Mb/s")
        XCTAssertEqual(r["peripherals.rssi"]?.value, "-50 dBm")
        XCTAssertFalse(String(describing: r).contains("private-"))
        XCTAssertNil(ConnectivityProbe(wifiOn: false, wifiSignal: 0, wifiRate: 0).findings()["peripherals.rate"])
        XCTAssertEqual(r["peripherals.wifiassociation"]?.status, .inconclusive)
        var latest = ConnectivityProbe(profile: profile, wifiOn: true, wifiStation: true)
        latest.profile["SPUSBHostDataType"] = [["_name": "private-host"], ["_name": "private-controller"]]
        let modern = latest.findings()
        XCTAssertEqual(modern["peripherals.wifiassociation"]?.value, "Joined as a client")
        XCTAssertEqual(modern["peripherals.usb"]?.value, "2")
        XCTAssertFalse(String(describing: modern).contains("private-"))
    }

    func testReliabilityOnlyAcceptsExpectedMetadata() {
        XCTAssertEqual(ReliabilityProbe.Event(fileName: "Kernel_2026-01-01.panic"), .panic)
        XCTAssertEqual(ReliabilityProbe.Event(fileName: "panic-full-2026.ips"), .panic)
        XCTAssertEqual(ReliabilityProbe.Event(fileName: "Kernel-2026.gpuRestart"), .gpu)
        XCTAssertEqual(ReliabilityProbe.Event(fileName: "Sleep Wake Failure-2026.diag"), .wake)
        XCTAssertEqual(ReliabilityProbe.Event(fileName: "Kernel.shutdownStall"), .shutdown)
        XCTAssertNil(ReliabilityProbe.Event(fileName: "PersonalApp.ips"))
        XCTAssertNil(ReliabilityProbe.Event(fileName: "../report.panic"))
        let log = """
        {"eventMessage":"Previous shutdown cause: -128","other":"private-id"}
        {"eventMessage":"Previous shutdown cause: 5"}
        {"eventMessage":"Previous shutdown cause: 5 confirmed by private-id"}
        """
        XCTAssertEqual(ReliabilityProbe.shutdownCodes(log), [-128, 5])
        let r = ReliabilityProbe(counts: [.panic: 2], complete: false, logOutput: log).findings()
        XCTAssertEqual(r["reliability.panic"]?.status, .warning)
        XCTAssertEqual(r["reliability.wake"]?.status, .inconclusive)
        XCTAssertFalse(String(describing: r).contains("private-id"))
        XCTAssertFalse(r.contains { $0.status == .passed })
    }

    func testCancellationBeforeAcquisition() {
        for check in Check.allCases where !check.isWorkload {
            XCTAssertTrue(ProbeEngine.run(check, context: RunContext(isCancelled: { true })).isEmpty)
        }
    }

    func testForensicHistoryUsesOnlyCoarseAgeBuckets() {
        let now = Date(timeIntervalSince1970: 1_735_689_600)
        for days in [30, 90] {
            var probe = ReliabilityProbe(windowDays: days)
            for age in [1, 7, 8, 30, 65, 95] {
                XCTAssertTrue(probe.record(.panic, modified: now.addingTimeInterval(-86_400 * Double(age)), now: now))
            }
            XCTAssertFalse(probe.record(.panic, modified: now.addingTimeInterval(60), now: now))
            XCTAssertEqual(probe.counts[.panic], days == 30 ? 4 : 5)
            XCTAssertEqual(probe.recent[.panic], 2)
            let rows = probe.findings()
            XCTAssertTrue(rows["reliability.panic"]?.detail.contains("2 visible") == true)
            XCTAssertFalse(String(describing: rows).contains("2025-01-01"))
        }
    }

    func testVirtualMachineCannotValidateHostsOwnershipOrSpecification() {
        for probe in [HardwareProbe(machineID: "VirtualMac2,1"), HardwareProbe(machineID: "Mac14,2", runningAsGuest: true)] {
            let evidence = probe.findings()
            XCTAssertTrue(evidence["security.guest"]?.critical == true)
            XCTAssertEqual(Assessment(phase: .completed, findings: evidence).decision, "Do not pay")
            XCTAssertFalse(ScanPlan.shouldStop(after: evidence))
        }
        XCTAssertNil(HardwareProbe(machineID: "Mac14,2").findings()["security.guest"])
    }

    #if os(macOS)
    func testMacOSProcessDrainOutputBoundsTimeoutAndExit() {
        let probe = LocalProbe(context: RunContext())
        XCTAssertEqual(probe.output("/bin/echo", ["opaque; data"]), "opaque; data\n")
        XCTAssertEqual(probe.run("/usr/bin/head", ["-c", "160000", "/dev/zero"])?.count, 160000)
        XCTAssertNil(probe.run("/usr/bin/head", ["-c", "160000", "/dev/zero"], limit: 128))
        XCTAssertNil(probe.run("/bin/sleep", ["3"], seconds: 0.05))
        XCTAssertNil(probe.run("/usr/bin/false", []))
        XCTAssertNil(probe.run("/not/a/command", []))
    }

    func testMacOSHardwareProbeOnHostOrVirtualMachine() {
        let output = ProbeEngine.run(.hardware, context: RunContext())
        XCTAssertEqual(output["hardware.identifier"]?.status, .info)
        XCTAssertEqual(output["hardware.os"]?.status, .info)
        XCTAssertEqual(output["hardware.architecture"]?.status, .info)
        XCTAssertEqual(output["hardware.memory"]?.status, .info)
        XCTAssertEqual(Set(output.map(\.id)).count, output.count)
        if let serial = output["hardware.serial"] { XCTAssertTrue(serial.sensitive) }
    }
    #endif
}

final class ProbeComponentTests: XCTestCase {
    func testReportedMemoryStatusIsIndependentOfBenchmark() {
        let profile: ProbeMap = [
            "SPHardwareDataType": [["physical_memory": "16 GB"]],
            "SPMemoryDataType": [["_items": [
                ["dimm_type": "DDR4", "dimm_speed": "2400 MHz", "dimm_status": "OK", "dimm_serial_number": "do-not-return"],
                ["dimm_type": "DDR4", "dimm_speed": "2400 MHz", "dimm_status": "Error", "dimm_manufacturer": "Samsung"]
            ]]]
        ]
        let results = ComponentProbe(report: profile, physicalBytes: 8 * 1_073_741_824).memory()
        XCTAssertEqual(results["memory.module"]?.status, .failed)
        XCTAssertEqual(results["memory.module"]?.critical, true)
        XCTAssertEqual(results["memory.rated"]?.value, "2400 MHz")
        XCTAssertEqual(results["memory.type"]?.value, "DDR4")
        XCTAssertEqual(results["memory.manufacturer"]?.value, "Samsung")
        XCTAssertEqual(results["hardware.memorymatch"]?.status, .warning)
        XCTAssertFalse(String(describing: results).contains("do-not-return"))
    }

    func testUnifiedMemoryMayLackModuleHealth() {
        let profile: ProbeMap = ["SPMemoryDataType": [["dimm_type": "LPDDR5", "dimm_manufacturer": "Hynix"]]]
        let results = ComponentProbe(report: profile, physicalBytes: 16 * 1_073_741_824).memory()
        XCTAssertEqual(results["memory.module"]?.status, .unsupported)
        XCTAssertEqual(results["memory.type"]?.value, "LPDDR5")
        XCTAssertNil(results["hardware.memorymatch"])
    }

    func testDisplaySelectorsAvoidExternalScreensAndNames() {
        let screens = [["spdisplays_display_type": "spdisplays_display", "_spdisplays_pixels": "1280x720"],
                       ["spdisplays_display_type": "spdisplays_built-in-liquid-retina-xdr", "_spdisplays_pixels": "3024x1964",
                        "spdisplays_depth": "spdisplays_30BitColor", "_name": "do-not-return"]]
        let profile: ProbeMap = ["SPDisplaysDataType": [["spdisplays_ndrvs": screens]]]
        let results = ComponentProbe(report: profile, physicalBytes: 0).display()
        XCTAssertEqual(results["display.panel"]?.value, "3024x1964")
        XCTAssertEqual(results["display.type"]?.value, "Liquid Retina XDR")
        XCTAssertEqual(results["display.depth"]?.value, "30 bits")
        XCTAssertFalse(String(describing: results).contains("do-not-return"))
        let screen: ProbeMap = ["spdisplays_connection_type": "spdisplays_internal", "spdisplays_depth": "CGSThirtytwoBitColor"]
        let data: ProbeMap = ["SPDisplaysDataType": [["spdisplays_ndrvs": [screen]]]]
        XCTAssertEqual(ComponentProbe(report: data, physicalBytes: 0).display()["display.depth"]?.value, "32 bits")
    }

    func testBatteryUnitsDoNotMixAndServiceTakesPriority() {
        let battery = BatteryProbe(registry: ["Voltage": 12000, "CellVoltage": [4000, 3950, 4050], "ExternalConnected": true],
                                   source: ["Nominal Capacity": 800, "DesignCapacity": 1000, "Temperature": 31,
                                            "BatteryHealth": "Poor", "Hardware Serial Number": "DEMO001234"],
                                   adapter: ["AdapterVoltage": 20000, "Current": 3000, "SerialNumber": 12345678],
                                   powerProfile: ["SPPowerDataType": [["sppower_battery_health_info": ["sppower_battery_health": "Good"]]]])
        let results = battery.findings(model: "Mac14,2")
        XCTAssertEqual(results["battery.condition"]?.status, .warning)
        XCTAssertEqual(results["battery.health"]?.value, "80.0%")
        XCTAssertNil(results["battery.full"])
        XCTAssertNil(results["battery.design"])
        XCTAssertEqual(results["battery.temperature"]?.value, "31.0 °C")
        XCTAssertEqual(results["battery.cells"]?.value, "100 mV")
        XCTAssertEqual(results["battery.adapter.voltage"]?.value, "20000 mV")
        XCTAssertEqual(results["battery.adapter.current"]?.value, "3000 mA")
        XCTAssertEqual(results["battery.adapterserial"]?.sensitive, true)
        XCTAssertEqual(results["battery.serial"]?.sensitive, true)
    }

    func testSecurityCriticalDoesNotBlockSafeEvidenceCollection() {
        let security = SecurityProbe(enrollment: "MDM enrollment: Yes").findings()
        XCTAssertFalse(ScanPlan.shouldStop(after: security))
        let mismatch = HardwareProbe(report: ["SPHardwareDataType": [["serial_number": "DEMO100000"]]], serial: "DEMO200000").findings()
        XCTAssertTrue(mismatch["hardware.serialmatch"]?.critical == true)
        XCTAssertFalse(ScanPlan.shouldStop(after: mismatch))
        XCTAssertTrue(ScanPlan.shouldStop(after: ThermalProbe(pressure: "Critical").findings()))
    }
}

final class ProbeFactoryTests: XCTestCase {
    func testPublishedPairsAreMatchedTogether() throws {
        let sheet = try XCTUnwrap(FactorySpec.lookup("Mac15,6"))
        XCTAssertEqual(sheet.source, "https://support.apple.com/en-us/117736")
        func status(_ chip: String, _ cpu: Int, _ gpu: Int, _ memory: UInt64) -> Status? {
            sheet.comparison(chip: chip, cpu: cpu, gpu: gpu, bytes: memory << 30)["hardware.factory"]?.status
        }
        XCTAssertEqual(status("Apple M3 Pro", 11, 14, 18), .info)
        XCTAssertEqual(status("Apple M3 Max", 14, 30, 96), .info)
        XCTAssertEqual(status("Apple M3 Max", 16, 40, 128), .info)
        XCTAssertEqual(status("Apple M3 Max", 14, 40, 96), .warning)
        XCTAssertEqual(status("Apple M3 Max", 14, 30, 128), .warning)
        XCTAssertEqual(status("Apple M3", 11, 14, 18), .warning)
    }

    func testPartialObservationsCannotBecomeCompleteMatches() throws {
        let sheet = try XCTUnwrap(FactorySpec.lookup("MacBookAir10,1"))
        let partial = sheet.comparison(chip: "Apple M1", cpu: 8, gpu: nil, bytes: 8 << 30)
        XCTAssertEqual(partial["hardware.factory"]?.status, .inconclusive)
        XCTAssertNil(partial["hardware.gpu"])
        XCTAssertNil(FactorySpec.lookup("UnknownModel99,1"))
        XCTAssertNil(FactorySpec.lookup("MacBookPro15,2"))
    }

    func testChassisStorageOptionsAreSeparateFromSellerComparison() throws {
        let neo = try XCTUnwrap(FactorySpec.lookup("Mac17,5"))
        XCTAssertEqual(neo.storageCheck(bytes: 500_277_790_720).status, .info)
        XCTAssertEqual(neo.storageCheck(bytes: 1_000_000_000_000).status, .warning)
        let air = try XCTUnwrap(FactorySpec.lookup("MacBookAir10,1"))
        XCTAssertEqual(air.storageCheck(bytes: 121_000_000_000).status, .info)
        let baseM5 = try XCTUnwrap(FactorySpec.lookup("Mac17,2"))
        XCTAssertEqual(baseM5.storageCheck(bytes: 4_000_000_000_000).status, .info)
        XCTAssertEqual(baseM5.comparison(chip: "Apple M5", cpu: 10, gpu: 10, bytes: 32 << 30)["hardware.factory"]?.status, .info)
        let oled = try XCTUnwrap(FactorySpec.lookup("Mac17,10"))
        XCTAssertEqual(oled.storageCheck(bytes: 16_000_000_000_000).status, .info)
        XCTAssertEqual(oled.panel, "16.3-inch · 3472 × 2266")
    }

    func testCatalogRowsHaveConsistentIdentityAndTraceableSources() {
        let ids = ["MacBookAir10,1", "MacBookPro17,1"] + (1...4).map { "MacBookPro18,\($0)" }
            + (14...18).flatMap { major in (1...16).map { "Mac\(major),\($0)" } }
        var sources = Set<Int>()
        for id in ids {
            guard let spec = FactorySpec.lookup(id) else {
                XCTAssertNil(MacBookCatalog.family(id), id)
                continue
            }
            sources.insert(spec.article)
            XCTAssertNotNil(MacBookCatalog.model(id))
            XCTAssertFalse(spec.options.isEmpty)
            XCTAssertFalse(spec.storageGB.isEmpty)
            for option in spec.options {
                XCTAssertTrue(option.chip.hasPrefix("Apple " + (MacBookCatalog.family(id) ?? "?")), id)
                XCTAssertFalse(option.memory.isEmpty)
                XCTAssertGreaterThan(option.cpu, 0)
                XCTAssertGreaterThan(option.gpu, 0)
            }
        }
        XCTAssertGreaterThanOrEqual(sources.count, 28)
    }
}

#if os(macOS)
final class ProbeHostSmokeTests: XCTestCase {
    /// CI exercises genuine macOS utilities. A local developer explicitly opts in.
    /// The checks assert result shape and privacy, never a particular disk or lock state.
    func testReadOnlyQuickProbesOnMacOS() throws {
        let environment = ProcessInfo.processInfo.environment
        guard environment["GITHUB_ACTIONS"] == "true" || environment["MACCHECK_LOCAL_SMOKE"] == "1" else {
            throw XCTSkip("Use MACCHECK_LOCAL_SMOKE=1 with the owner's permission to run live Quick Scan probes.")
        }
        var observed = [Finding]()
        let checks = ScanPlan(mode: .quick, selection: Mode.quick.checks).checks
        for check in checks {
            guard !check.isWorkload, check != .filesystem else {
                XCTFail("Quick Scan must stay read-only")
                return
            }
            let findings = ProbeEngine.run(check, context: RunContext(mode: .quick, prior: observed))
            XCTAssertFalse(findings.isEmpty, check.title)
            XCTAssertTrue(findings.allSatisfy { !$0.id.isEmpty && !$0.title.isEmpty && !$0.value.isEmpty })
            observed += findings
        }
        XCTAssertEqual(Set(observed.map(\.id)).count, observed.count)
        for key in ["hardware.os", "hardware.memory", "thermal.pressure", "battery.lowpower"] {
            XCTAssertNotNil(observed[key], key)
        }
        for key in ["security.mdm", "security.ade", "security.activation"] {
            XCTAssertNotNil(observed[key], key)
            XCTAssertNotEqual(observed[key]?.status, .passed)
        }
        var inspection = Inspection()
        inspection.measurements = observed
        let shareable = inspection.findings()
        for privateField in observed.filter(\.sensitive) {
            XCTAssertFalse(shareable.contains { $0.value == privateField.value }, "Private identifier in public measurements")
        }
    }
}
#endif
