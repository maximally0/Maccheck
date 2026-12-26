#!/usr/bin/env python3
"""Test the distributed shell file against isolated, explicitly synthetic command output.

Fixtures exist only in a temporary test copy. The distributed script never
accepts a fixture argument, path to a command, environment override or raw log.
"""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import zipfile

SCRIPT = Path(__file__).resolve().parents[1] / "maccheck-cli.sh"
VIRTUAL = """
uname() { if [ "$1" = "-m" ]; then echo arm64; else echo Darwin; fi; }
sw_vers() { if [ "$1" = "-productVersion" ]; then echo 15.0; else echo 24D71; fi; }
mock_system_profiler() { echo 'fixture'; }
mock_ioreg() {
    echo '    "CycleCount" = 202'
    echo '    "AppleRawMaxCapacity" = 4150'
    echo '    "DesignCapacity" = 5000'
    echo '    "Temperature" = 3019'
    echo '    "BatterySerialNumber" = "PRIVATE123"'
    echo '    "Voltage" = 12001'
}
mock_sysctl() {
    case "$2" in
        hw.model) echo 'Mac15,12' ;;
        hw.physicalcpu|hw.logicalcpu) echo 8 ;;
        machdep.cpu.brand_string) echo "Apple M3" ;;
        hw.memsize) echo 17179869184 ;;
        hw.perflevel0.name) echo "Performance" ;;
        hw.perflevel0.physicalcpu) echo 4 ;;
        *) return 1 ;;
    esac
}
mock_diskutil() { echo 'fixture'; }
mock_spctl() { echo 'assessments enabled'; }
mock_csrutil() { echo 'System Integrity Protection status: enabled.'; }
mock_profiles() {
    echo "Enrolled via DEP: Yes"
    echo "MDM enrollment: Yes (User Approved)"
    echo "MDM server: https://example.net/PRIVATE123"
    echo 'MDM enrollment: No'
}
mock_plutil() {
    cat >/dev/null
    case "$2" in
        WholeDisks.0|DeviceIdentifier) echo disk2 ;;
        Internal|WholeDisk|SolidState) echo true ;;
        ParentWholeDisk) echo disk2 ;;
        RemovableMedia|Ejectable) echo false ;;
        BusProtocol) echo 'Apple Fabric' ;;
        Content) echo GUID_partition_scheme ;;
        VirtualOrPhysical) echo Physical ;;
        TotalSize) echo 500344100000 ;;
        SMARTStatus) echo Verified ;;
        *.sppci_cores) echo 10 ;;
        *.sppower_battery_health) echo Normal ;;
        *.sppower_battery_health_maximum_capacity) echo '97%' ;;
        *.activation_lock_status) echo activation_lock_enabled ;;
        *.model_number) echo "<script>PRIVATE123</script>" ;;
        *) return 1 ;;
    esac
}
"""

def check_fixture(kind):
    with tempfile.TemporaryDirectory(prefix="maccheck fixture ") as temp:
        root = Path(temp)
        test_script = root / "test.sh"
        commands = ["system_profiler", "ioreg", "sysctl", "diskutil", "profiles", "plutil", "csrutil", "spctl"]
        src = SCRIPT.read_text()
        for name in commands:
            for folder in ("/usr/sbin", "/usr/bin"):
                src = src.replace(f"{folder}/{name}", f"mock_{name}")
        src = src.replace("/private/tmp/maccheck.", str(root / "maccheck.").replace(" ", r"\ "))
        overrides = VIRTUAL
        if kind == "missing":
            overrides += "".join(f"\nmock_{name}() {{ return 1; }}\n" for name in commands)
        if kind in ("fabric", "external"):
            overrides = overrides.replace("echo Physical", "echo Unknown")
        if kind == "external":
            overrides = overrides.replace("Apple Fabric", "USB")
        if kind in ("guest", "clear", "ade"):
            overrides += """
mock_profiles() {
    echo "MDM enrollment: No"
    echo "Enrolled via Automated Device Enrollment: No"
}
"""
            overrides = overrides.replace("echo activation_lock_enabled", "echo activation_lock_disabled")
            # Model how a missing plutil key can still write stdout on failure.
            overrides = overrides.replace("WholeDisks.0|DeviceIdentifier)", "WholeDisks.1) echo 'Missing key'; return 1 ;;\n        WholeDisks.0|DeviceIdentifier)")
            if kind == "guest":
                overrides = overrides.replace("hw.physicalcpu|hw.logicalcpu)", "kern.hv_vmm_present) echo 1 ;;\n        hw.physicalcpu|hw.logicalcpu)")
            if kind == "ade":
                overrides = overrides.replace("Enrolled via Automated Device Enrollment: No", "Enrolled via ADE: Yes")
        src = src.replace("usage() {", overrides + "\nusage() {")
        test_script.write_text(src)
        result = subprocess.run(["/bin/bash", str(test_script), str(root)], capture_output=True,
                                check=True, text=True, timeout=25, env={"HOME": temp})
        assert "PRIVATE123" not in result.stdout
        outputs = list(root.glob("MacCheck-CLI-*.zip"))
        assert len(outputs) == 1
        assert set(root.iterdir()) == {test_script, outputs[0]}, "temporary work must be cleaned up"
        with zipfile.ZipFile(outputs[0]) as archive:
            assert archive.testzip() is None
            assert set(archive.namelist()) == {f"maccheck-report/{name}" for name in [
                "summary.txt", "report.md", "report.json", "report.html", "ai-analysis-prompt.md"]}
            for filename in archive.namelist():
                text = archive.read(filename).decode()
                assert "PRIVATE123" not in text and "example.net" not in text
            data = json.loads(archive.read("maccheck-report/report.json"))
            assert data["manualChecksVerified"] is False
            fields = {row["title"]: row for row in data["findings"]}
            assert len(fields) == len(data["findings"])
            if kind == "missing":
                assert "pending" in data["decision"]
                assert fields["MDM enrollment"]["status"] == "Inconclusive"
                assert fields["SMART status"]["value"] == "Unavailable"
            elif kind in ("guest", "clear", "ade"):
                assert fields["Internal disk"]["value"] == "500.3 GB"
                assert fields["MDM enrollment"]["value"] == "No local enrollment reported"
                if kind == "clear":
                    assert fields["Enrolled via DEP"]["value"] == "No local enrollment reported"
                    assert "pending" in data["decision"]
                else:
                    assert fields["Virtual machine" if kind == "guest" else "Enrolled via DEP"]["status"] == "STOP"
                    assert "Do not pay" in data["decision"]
            else:
                assert "Do not pay" in data["decision"]
                for key in ["MDM enrollment", "Enrolled via DEP", "Activation Lock"]:
                    assert fields[key]["status"] == "STOP", key
                for key, expected in {
                    "Model identifier": "Mac15,12", "Cycle count": "202", "Full charge capacity": "4150 mAh",
                    "Raw full divided by design": "83.0%", "Installed memory": "16.00 GB",
                    "Internal disk": "Unavailable" if kind == "external" else "500.3 GB",
                    "Reported maximum capacity": "97%",
                    "SMART status": "Unavailable" if kind == "external" else "Verified",
                    "Sales model number": "Unavailable"
                }.items():
                    assert fields[key]["value"] == expected, (key, fields[key])
        print(f"CLI fixture passed: {kind}")

if __name__ == "__main__":
    subprocess.run(["/bin/bash", "-n", str(SCRIPT)], check=True)
    check_fixture("managed")
    check_fixture("missing")
    check_fixture("fabric")
    check_fixture("external")
    check_fixture("clear")
    check_fixture("guest")
    check_fixture("ade")
