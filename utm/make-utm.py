#!/usr/bin/env python3
"""Build NexaOS.utm: a UTM virtual machine for iPhone/iPad (and Mac) that boots the NexaOS ISO.

Usage: python3 utm/make-utm.py [output-dir]   (needs qemu-img)
Produces <output-dir>/NexaOS.utm and NexaOS.utm.zip.
"""
import os, plistlib, random, shutil, subprocess, sys, uuid

out = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else "out")
pkg = os.path.join(out, "NexaOS.utm")
data = os.path.join(pkg, "Data")
DISK = "NexaOS.qcow2"
DISK_GB = 25

shutil.rmtree(pkg, ignore_errors=True)
os.makedirs(data)
subprocess.run(["qemu-img", "create", "-q", "-f", "qcow2", os.path.join(data, DISK), f"{DISK_GB}G"], check=True)

mac = "02:" + ":".join(f"{random.randint(0, 255):02X}" for _ in range(5))  # locally administered
config = {
    "ConfigurationVersion": 4,
    "Backend": "QEMU",
    "Information": {
        "Name": "NexaOS",
        "UUID": str(uuid.uuid4()).upper(),
        "Icon": "linux",
        "IconCustom": False,
        "Notes": "NexaOS (x86_64). Tap the CD icon and pick nexaos-amd64.iso, then start the VM.",
    },
    "System": {
        "Architecture": "x86_64",
        "Target": "q35",
        "CPU": "default",
        "CPUFlagsAdd": [],
        "CPUFlagsRemove": [],
        "CPUCount": 2,
        "ForceMulticore": False,
        "MemorySize": 2048,        # MiB; leaves 6 GB of the phone's 8 GB for iOS and UTM itself
        "JITCacheSize": 0,         # 0 = UTM's default
    },
    "QEMU": {
        "DebugLog": False,
        "UEFIBoot": False,         # BIOS boot; the ISO is hybrid, and this needs no EFI vars file
        "RNGDevice": True,
        "BalloonDevice": False,
        "TPMDevice": False,
        "Hypervisor": False,       # iOS apps can't use the hypervisor
        "RTCLocalTime": False,
        "PS2Controller": False,
        "AdditionalArguments": [],
    },
    "Input": {"UsbBusSupport": "2.0", "UsbSharing": False, "MaximumUsbShare": 3},
    "Sharing": {"DirectoryShareMode": "None", "DirectoryShareReadOnly": False, "ClipboardSharing": False},
    "Display": [{
        "Hardware": "virtio-vga",
        "DynamicResolution": True,
        "UpscalingFilter": "Linear",
        "DownscalingFilter": "Linear",
        "NativeResolution": False,
    }],
    "Drive": [
        # Empty CD drive: no ImageName means "choose the ISO from Files in UTM".
        {"ImageType": "CD", "Interface": "IDE", "InterfaceVersion": 1,
         "Identifier": str(uuid.uuid4()).upper(), "ReadOnly": True},
        {"ImageName": DISK, "ImageType": "Disk", "Interface": "VirtIO", "InterfaceVersion": 1,
         "Identifier": str(uuid.uuid4()).upper(), "ReadOnly": False},
    ],
    "Network": [{
        "Mode": "Emulated",
        "Hardware": "e1000",
        "MacAddress": mac,
        "IsolateFromHost": False,
        "PortForward": [],
    }],
    "Serial": [],
    "Sound": [{"Hardware": "intel-hda"}],
}
with open(os.path.join(pkg, "config.plist"), "wb") as f:
    plistlib.dump(config, f)

zip_path = os.path.join(out, "NexaOS.utm.zip")
if os.path.exists(zip_path):
    os.remove(zip_path)
subprocess.run(["zip", "-qr", "-X", zip_path, "NexaOS.utm"], cwd=out, check=True)
print(pkg)
print(zip_path)
