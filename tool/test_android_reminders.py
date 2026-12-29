"""Answers reminders in an emulator and checks that the app opens each time.

Usage: python3 tool/test_android_reminders.py app-release.apk

Needs Pillow, and an emulator that allows `adb root` (one without Google Play).
The app is closed in every way it can be before a reminder arrives, because
each starts it differently. This catches an app that never gets past its splash
screen, which tests in Dart can't see.
"""

import base64
import datetime
import io
import json
import subprocess
import sys
import time

from PIL import Image

APP = "com.bharneyjb.pebbly"
DATA = f"/data/data/{APP}"
SPLASH_WAIT = 25


def adb(*command, check=True, data=None):
    result = subprocess.run(
        ["adb", *command], capture_output=True, check=False, input=data
    )
    if check and result.returncode:
        raise SystemExit(f"adb {command} failed: {result.stderr.decode()}")
    return result.stdout


def shell(command, check=True):
    return adb("shell", command, check=check).decode(errors="replace").strip()


def write(path, text):
    """Writes a file as if the app had."""
    owner = shell(f"stat -c %u:%g {DATA}")
    folder = path.rsplit("/", 1)[0]
    shell(f"mkdir -p {folder}")
    adb("shell", f"cat > {path}", data=text.encode())
    shell(f"chown -R {owner} {folder} && restorecon -R {folder}")


def screenshot():
    return Image.open(io.BytesIO(adb("exec-out", "screencap", "-p"))).convert("RGB")


def report(name, picture):
    """Prints a small picture, for reading where artifacts can't be downloaded."""
    small = picture.copy()
    small.thumbnail((700, 700))
    out = io.BytesIO()
    small.save(out, "JPEG", quality=55)
    print(f"PICTURE {name} {base64.b64encode(out.getvalue()).decode()}", flush=True)


def save_todos():
    today = datetime.date.fromisoformat(shell("date +%Y-%m-%d"))

    def todo(id, title, **more):
        return {"id": id, "title": title, "done": False, "due": f"{today}", **more}

    def task(id, title, *todos):
        return {
            "id": id, "title": title, "icon": 5, "color": "#ff3056f5",
            "todos": list(todos),
        }

    tasks = [
        task(901, "Launch my portfolio", todo(1001, "Record a demo", times=[1]),
             todo(1004, "Ask for feedback")),
        task(902, "Get fit", todo(1002, "Take a walk", times=[1],
                                  repeat={"unit": "day", "every": 1})),
        task(903, "Read more", todo(1003, "Finish the book", times=[1])),
    ]
    profile = {"name": "Ada", "stone": 0, "face": "bright", "dailyGoal": 3,
               "themeMode": "dark", "onboarded": True}
    write(f"{DATA}/app_flutter/GetStorage.gs", json.dumps({
        "tasks": json.dumps(tasks), "profile": json.dumps(profile),
        "activity": "{}",
    }))


def close_app(how):
    if how == "never opened":
        shell(f"am force-stop {APP}")
        return
    shell(f"monkey -p {APP} -c android.intent.category.LAUNCHER 1")
    time.sleep(8)
    if how == "back":
        shell("input keyevent BACK")
    else:
        shell("input keyevent HOME")
    time.sleep(3)
    if how == "killed":
        # As Android does when it needs the memory. It stays in recent apps.
        shell(f"am kill {APP}")
        time.sleep(2)
        shell(f"kill -9 $(pidof {APP})", check=False)
        time.sleep(1)


def deliver(id, title):
    """Has a reminder go off through Android's alarms, like a real one."""
    due = int(shell("date +%s")) * 1000 + 4000
    reminder = {
        "id": id, "color": -13608203, "ring": False, "message": False,
        "alarms": [{"time": due, "title": title, "body": "A step", "ask": True}],
    }
    text = json.dumps(reminder).replace('"', "&quot;")
    write(f"{DATA}/shared_prefs/alarms.xml",
          "<?xml version='1.0' encoding='utf-8' standalone='yes' ?>\n"
          f'<map><string name="{id}">{text}</string></map>')
    shell(f"am broadcast -a android.intent.action.MY_PACKAGE_REPLACED "
          f"-n {APP}/.ReminderReceiver")
    time.sleep(8)


def tap_done(name):
    """Taps the dark stone in the pop-up."""
    picture = screenshot()
    report(f"{name}-popup", picture)
    width, height = picture.size
    # Reads down the middle of the left button.
    x = round(width * 0.14)
    dark = [y for y in range(height // 12, height // 2)
            if max(picture.getpixel((x, y))) < 45]
    if len(dark) < 40:
        return False
    shell(f"input tap {x} {dark[len(dark) // 2]}")
    return True


def tap_notification(id):
    """Opens the app as the Done button of a standard notification does."""
    shell(f"am start -a {APP}.REMINDER_done -c android.intent.category.LAUNCHER "
          f"-f 0x10000000 -n {APP}/.MainActivity --ei todoId {id}")


def opened():
    """Whether the app got past the splash screen, which has no text on it."""
    shell("rm -f /sdcard/ui.xml; uiautomator dump /sdcard/ui.xml", check=False)
    return "Progress" in shell("cat /sdcard/ui.xml", check=False)


def main():
    adb("root")
    time.sleep(3)
    adb("wait-for-device")
    adb("install", "-r", "-g", sys.argv[1])
    shell(f"appops set {APP} SYSTEM_ALERT_WINDOW allow")
    shell(f"appops set {APP} SCHEDULE_EXACT_ALARM allow", check=False)
    failed = []
    for how in ["never opened", "home", "back", "killed"]:
        for via in ["popup", "notification"]:
            for id, title in [(1001, "Record a demo"), (1002, "Take a walk"),
                              (1003, "Finish the book")]:
                name = f"{how}-{via}-{id}".replace(" ", "-")
                shell(f"am force-stop {APP}")
                shell("logcat -c", check=False)
                save_todos()
                close_app(how)
                shell("am start -a android.settings.SETTINGS")
                time.sleep(2)
                if via == "popup":
                    # A running app only reads its alarms once, so this one is
                    # sent to a new process unless the app was left open.
                    deliver(id, title)
                    if not tap_done(name):
                        print(f"NO POP-UP {name}", flush=True)
                        tap_notification(id)
                else:
                    tap_notification(id)
                start = time.time()
                time.sleep(2)
                while not (ok := opened()) and time.time() - start < SPLASH_WAIT:
                    time.sleep(2)
                print(f"{'ok  ' if ok else 'FAIL'} {name} "
                      f"{time.time() - start:.0f}s", flush=True)
                if not ok:
                    failed.append(name)
                    report(name, screenshot())
                    print(shell("logcat -d -v brief flutter:V AndroidRuntime:E "
                                "ActivityManager:W DEBUG:V *:S | tail -60"))
                    print(shell(f"dumpsys activity {APP}/.MainActivity | head -40"),
                          flush=True)
                elif id == 1001:
                    report(name, screenshot())
    if failed:
        raise SystemExit(f"{len(failed)} never opened: {', '.join(failed)}")


if __name__ == "__main__":
    main()
