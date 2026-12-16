"""Exercise a fresh HollyBike debug APK on a disposable Android emulator."""
from pathlib import Path
import os
import re
import subprocess
import sys
import time
import uuid
import xml.etree.ElementTree as ET


SDK = Path(os.environ["ANDROID_HOME"])
ADB = SDK / "platform-tools" / ("adb.exe" if os.name == "nt" else "adb")
SERIAL = "emulator-5584"
APP = "com.hollybike.hollybike"
APK = Path("packages/app/build/app/outputs/flutter-apk/app-debug.apk").absolute()


def adb(*args, timeout=30):
    return subprocess.check_output(
        [ADB, "-s", SERIAL, *map(str, args)], text=True, encoding="utf-8",
        errors="replace", timeout=timeout,
    ).strip()


def shell(*args):
    return adb("shell", *args)


def screen():
    for _ in range(5):
        dump = shell("uiautomator", "dump", "/sdcard/hb-screen.xml")
        if "dumped to" in dump:
            return list(ET.fromstring(shell("cat", "/sdcard/hb-screen.xml")).iter("node"))
    raise RuntimeError("Could not read the Android accessibility tree")


def label(node):
    return (node.get("text") or node.get("content-desc", "")).strip()


def find(pattern):
    for _ in range(5):
        for node in screen():
            if re.search(pattern, label(node)):
                return node
    print("Visible controls:", [label(n)[:80] for n in screen() if label(n)][:16], flush=True)
    raise RuntimeError("Android control not found: " + pattern)


def tap(node):
    left, top, right, bottom = map(int, re.findall(r"\d+", node.get("bounds")))
    shell("input", "tap", (left + right) // 2, (top + bottom) // 2)
    time.sleep(0.5)


def test_ride():
    adb("reverse", "tcp:18087", "tcp:18087")
    shell("wm", "dismiss-keyguard")
    if "Success" not in adb("install", APK, timeout=120):
        raise RuntimeError("APK installation failed")
    shell("am", "start", "-W", "-n", APP + "/.MainActivity")
    find("^Se connecter$")
    for index, value in enumerate(["127.0.0.1:18087", "admin1@hollybike.chbrx.com", "test"]):
        for _ in range(3):
            fields = [node for node in screen() if node.get("class") == "android.widget.EditText"]
            if len(fields) != 3:
                raise RuntimeError("Expected three login fields")
            node = fields[index]
            if index < 2 and node.get("text") == value:
                break
            tap(node)
            time.sleep(1)
            shell("input", "keyevent", "123", *(["67"] * 48))
            shell("input", "text", value)
            time.sleep(0.5)
            if "mInputShown=true" in shell("dumpsys", "input_method"):
                shell("input", "keyevent", "4")
            time.sleep(0.8)
            if index == 2:
                break
    find(r"^127\.0\.0\.1:18087$")
    tap(find("^Se connecter$"))
    tap(find("Test GPS Android"))
    row = find("Partager ma position")
    video = os.getenv("HB_E2E_VIDEO")
    if video:
        if Path(video).exists() or not Path(video).parent.is_dir():
            raise ValueError("Provide a new video path in an existing directory")
        recorder = subprocess.Popen([ADB, "-s", SERIAL, "shell", "screenrecord", "--size",
            "540x1200", "--bit-rate", "2500000", "--time-limit", "120", "/sdcard/ride.mp4"])
        time.sleep(2)
    # The switch and its label have separate semantics nodes.
    _, top, _, bottom = map(int, re.findall(r"\d+", row.get("bounds")))
    shell("input", "tap", 926, (top + bottom) // 2)
    find("HollyBike collecte")
    tap(find("^Partager$"))
    tap(find("^Allow$"))
    tap(find("^While using the app$"))
    find("Votre position est partagée")
    if "isForeground=true" not in shell("dumpsys", "activity", "services", APP):
        raise RuntimeError("Tracking service did not start")
    shell("appops", "set", "com.android.shell", "android:mock_location", "allow")
    providers = ["cmd", "location", "providers"]
    shell(*providers, "add-test-provider", "gps", "--requiresSatellite")
    shell(*providers, "set-test-provider-enabled", "gps", "true")
    for index in range(5):
        if index == 1:
            shell("input", "keyevent", "3")
        shell(*providers, "set-test-provider-location", "gps", "--location",
              f"{45.192 + index * 0.0002:.5f},{5.724 + index * 0.0001:.5f}", "--accuracy", "4")
        time.sleep(6)
    shell("cmd", "statusbar", "expand-notifications")
    tap(find("^Terminer le parcours$"))
    tap(find("^Terminer$"))
    time.sleep(3)
    if "isForeground=true" in shell("dumpsys", "activity", "services", APP):
        raise RuntimeError("Tracking service still active")
    if video:
        if recorder.poll() is None:
            shell("pkill", "-INT", "screenrecord")
        recorder.wait(timeout=12)
        adb("pull", "/sdcard/ride.mp4", video)
    print("PASS Android login, consent, background tracking and notification stop")


def main():
    if SERIAL in subprocess.check_output([ADB, "devices"], text=True):
        raise RuntimeError("Emulator port already in use")
    if not APK.is_file():
        raise RuntimeError("Build a debug APK before running the Android scenario")
    home = Path(sys.argv[1]) / "avd"
    home.mkdir()
    os.environ["ANDROID_AVD_HOME"] = str(home)
    name = "HBE2E" + uuid.uuid4().hex[:8]
    win = os.name == "nt"
    manager = SDK / "cmdline-tools/latest/bin" / ("avdmanager.bat" if win else "avdmanager")
    emulator = SDK / "emulator" / ("emulator.exe" if win else "emulator")
    api = sys.argv[2]
    image = "android-37.0;google_apis_ps16k" if api == "37" else "android-36;google_apis"
    subprocess.run([manager, "create", "avd", "-n", name, "-k",
                    f"system-images;{image};x86_64", "-d", "pixel_6"],
                   input="no\n", text=True, check=True)
    process = subprocess.Popen([emulator, "-avd", name, "-port", "5584", "-no-window",
        "-no-snapshot", "-no-boot-anim", "-no-audio", "-gpu", "host", "-feature", "-Vulkan",
        "-cores", "2", "-memory", "3072", "-camera-back", "none", "-camera-front", "none"],
        stdout=subprocess.DEVNULL, creationflags=subprocess.CREATE_NO_WINDOW if win else 0)
    try:
        adb("wait-for-device", timeout=150)
        if name != adb("emu", "avd", "name").splitlines()[0]:
            raise RuntimeError("Unexpected emulator")
        for _ in range(90):
            if shell("getprop", "sys.boot_completed") == "1":
                break
            time.sleep(2)
        if shell("getprop", "ro.build.version.sdk") != api:
            raise RuntimeError("Unexpected Android version")
        page = shell("getconf", "PAGE_SIZE")
        if api == "37" and page != "16384":
            raise RuntimeError("Expected 16 KB pages")
        print("Android API", api, "page size", page, flush=True)
        test_ride()
    finally:
        if process.poll() is None:
            try:
                if adb("emu", "avd", "name").splitlines()[0] == name:
                    adb("emu", "kill")
                process.wait(timeout=20)
            except (subprocess.SubprocessError, IndexError):
                process.terminate()
                process.wait(timeout=10)


if __name__ == "__main__":
    main()
