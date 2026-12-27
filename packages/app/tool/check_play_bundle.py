"""Verify the signed Android release artifact using the JDK and bundletool."""

import argparse
import base64
import hashlib
import re
import struct
import subprocess
import xml.etree.ElementTree as ET
import zipfile


# SHA-256 of upload_cert.der from Play Console for com.hollybike.hollybike.
# Update only after an approved upload key rotation. This is a public pin.
UPLOAD_SHA256 = "c0768b174daf6425c2db844c7ec0ef1eaa846d4107692e76b0030088ddddbdcd"


def require(condition, message):
    if not condition:
        raise SystemExit(message)


def verify_upload_signer(certificate_output):
    signers = re.findall(r"^Signer #\d+:", certificate_output, re.MULTILINE)
    require(len(signers) == 1, "Expected exactly one Android upload signer")
    cert = re.search(r"-----BEGIN CERTIFICATE-----(.*?)-----END CERTIFICATE-----",
                     certificate_output, re.DOTALL)
    require(cert, "Could not read the public upload certificate")
    der = base64.b64decode("".join(cert.group(1).split()), validate=True)
    require(hashlib.sha256(der).hexdigest() == UPLOAD_SHA256,
            "The bundle signer differs from the Play Console upload certificate")


def verify_elf(name, data):
    require(data[:6] == b"\x7fELF\x02\x01", f"{name}: expected little-endian ELF64")
    offset, = struct.unpack_from("<Q", data, 32)
    size, count = struct.unpack_from("<HH", data, 54)
    loads = 0
    for i in range(count):
        kind, _, pos, addr, _, _, _, align = struct.unpack_from(
            "<IIQQQQQQ", data, offset + i * size
        )
        if kind == 1:  # PT_LOAD
            loads += 1
            require(align >= 16384 and (pos - addr) % 16384 == 0,
                    f"{name}: segment {i} is not aligned for 16 KB pages")
    require(loads, f"{name}: missing load segments")


def check_android_auto(root):
    """Check the merged base manifest, including the host discovery filter."""
    android = "{http://schemas.android.com/apk/res/android}"
    name = android + "name"
    app = root.find("application")
    metadata = {entry.get(name): entry for entry in app.findall("meta-data")}
    descriptor = metadata.get("com.google.android.gms.car.application")
    require(descriptor is not None and descriptor.get(android + "resource"),
            "Missing Android Auto app descriptor")
    level = metadata.get("androidx.car.app.minCarApiLevel")
    require(level is not None and level.get(android + "value"),
            "Missing Android Auto minimum API level")
    permissions = {entry.get(name) for entry in root.findall("uses-permission")}
    require({"androidx.car.app.NAVIGATION_TEMPLATES", "androidx.car.app.ACCESS_SURFACE"}
            <= permissions, "Missing Android Auto navigation permissions")
    for service in app.findall("service"):
        if (service.get(android + "exported") != "true" or
                service.get(android + "enabled") == "false"):
            continue
        for intent in service.findall("intent-filter"):
            actions = {entry.get(name) for entry in intent.findall("action")}
            categories = {entry.get(name) for entry in intent.findall("category")}
            if ("androidx.car.app.CarAppService" in actions and
                    "androidx.car.app.category.NAVIGATION" in categories):
                return
    raise SystemExit("Missing exported Android Auto navigation service")


def check_manifest(xml):
    root = ET.fromstring(xml)
    android = "{http://schemas.android.com/apk/res/android}"
    require(root.get("package") == "com.hollybike.hollybike", "Unexpected app ID")
    target = int(root.find("uses-sdk").get(android + "targetSdkVersion"))
    require(target >= 37, f"Unexpected target SDK {target}")
    app = root.find("application")
    require(app.get(android + "debuggable", "false") == "false", "Debug build")
    check_android_auto(root)
    require(any(s.get(android + "name", "").endswith(".TrackingForegroundService")
                and s.get(android + "foregroundServiceType") in {"location", "0x00000008"}
                for s in app.findall("service")), "Missing location service type")
    blocked = {
        "ACCESS_BACKGROUND_LOCATION", "ACCESS_MEDIA_LOCATION", "READ_EXTERNAL_STORAGE",
        "WRITE_EXTERNAL_STORAGE", "MANAGE_EXTERNAL_STORAGE", "READ_MEDIA_IMAGES",
        "READ_MEDIA_VIDEO", "READ_MEDIA_AUDIO", "READ_CALENDAR", "WRITE_CALENDAR",
        "CAMERA", "QUERY_ALL_PACKAGES", "REQUEST_INSTALL_PACKAGES", "AD_ID",
    }
    permissions = {p.get(android + "name").split(".")[-1] for p in root
                   if p.tag.startswith("uses-permission")}
    require(not permissions & blocked, f"Review merged permissions: {permissions & blocked}")
    print(f"Target SDK {target}, versionCode {root.get(android + 'versionCode')}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("bundle")
    parser.add_argument("bundletool")
    args = parser.parse_args()

    def run(*command):
        return subprocess.check_output(command, text=True, encoding="utf-8", errors="replace")

    def bundletool(*options):
        return run("java", "-jar", args.bundletool, *options, "--bundle=" + args.bundle)

    signature = run("jarsigner", "-J-Duser.language=en", "-verify", args.bundle)
    require("jar verified." in signature and "unsigned entries" not in signature,
            "Missing or incomplete bundle signature")
    verify_upload_signer(run("keytool", "-J-Duser.language=en", "-printcert", "-rfc",
                             "-jarfile", args.bundle))
    bundletool("validate")
    check_manifest(bundletool("dump", "manifest", "--module=base"))
    require("PAGE_ALIGNMENT_16K" in bundletool("dump", "config"),
            "Bundle does not request 16 KB ZIP alignment")
    with zipfile.ZipFile(args.bundle) as bundle:
        libraries = [p for p in bundle.namelist() if p.endswith(".so")
                     and ("/lib/arm64-v8a/" in p or "/lib/x86_64/" in p)]
        require(any("/arm64-v8a/" in p for p in libraries), "Missing ARM64 libraries")
        for name in libraries:
            verify_elf(name, bundle.read(name))
    print(f"Verified Play upload signer, signature, manifest and 16 KB alignment for {len(libraries)} libraries")


if __name__ == "__main__":
    main()
