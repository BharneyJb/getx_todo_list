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


def save_todos(id, at):
    """Saves three todos, and a reminder at a minute of today for one."""
    today = datetime.date.fromisoformat(shell("date +%Y-%m-%d"))

    def todo(todo_id, title, **more):
        if todo_id == id:
            more["times"] = [at]
        return {"id": todo_id, "title": title, "done": False,
                "due": f"{today}", **more}

    def task(id, title, *todos):
        return {
            "id": id, "title": title, "icon": 5, "color": "#ff3056f5",
            "todos": list(todos),
        }

    tasks = [
        task(901, "Launch my portfolio", todo(1001, "Record a demo"),
             todo(1004, "Ask for feedback")),
        task(902, "Get fit", todo(1002, "Take a walk",
                                  repeat={"unit": "day", "every": 1})),
        task(903, "Read more", todo(1003, "Finish the book")),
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


def next_minute():
    """A minute of today, with enough time before it to open and close the app."""
    hour, minute, second = map(int, shell("date +%H:%M:%S").split(":"))
    return hour * 60 + minute + (1 if second < 25 else 2)


def wait_for(minute):
    while True:
        hour, now, second = map(int, shell("date +%H:%M:%S").split(":"))
        left = (minute - hour * 60 - now) * 60 - second
        if left <= 0:
            return
        time.sleep(min(left, 5))


def deliver(id, title):
    """Has a reminder go off although the app was never opened."""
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
    """Taps the stone to the left of the white one in the pop-up."""
    for _ in range(10):
        picture = screenshot()
        width, height = picture.size
        x = round(width * 0.55)
        white = [y for y in range(height // 12, height // 2)
                 if min(picture.getpixel((x, y))) > 245]
        if len(white) > height * 0.015:
            report(f"{name}-popup", picture)
            shell(f"input tap {round(width * 0.14)} {white[len(white) // 3]}")
            return True
        time.sleep(1)
    report(f"{name}-popup", picture)
    return False


def tap_notification(id):
    """Opens the app as the Done button of a standard notification does."""
    shell(f"am start -a {APP}.REMINDER_done -c android.intent.category.LAUNCHER "
          f"-f 0x10000000 -n {APP}/.MainActivity --ei todoId {id}")


def opened():
    """Whether the app got past the splash screen, which has no text on it."""
    shell("rm -f /sdcard/ui.xml; uiautomator dump /sdcard/ui.xml", check=False)
    text = shell("cat /sdcard/ui.xml", check=False)
    # Finishing a task covers the rest of the app with a message.
    return APP in text and ("Progress" in text or "is done" in text)


def locked(locks, starts):
    """Yields a name and a function for each start that is hidden at first."""
    for lock in locks:
        for how in ["never opened", "back", "killed", "home"]:
            for action in ["done", "ring"]:
                def start(how=how, action=action, lock=lock):
                    close_app(how)
                    if lock == "asleep":
                        shell("input keyevent SLEEP")
                        time.sleep(3)
                    else:
                        shell("input keyevent SLEEP")
                        time.sleep(2)
                        shell("input keyevent WAKEUP")
                        time.sleep(1)
                    shell(f"am start -a {APP}.REMINDER_{action} "
                          "-c android.intent.category.LAUNCHER -f 0x10000000 "
                          f"-n {APP}/.MainActivity --ei todoId 1001")
                    time.sleep(6)
                    report(f"{lock}-{how}-{action}-before", screenshot())
                    unlock()
                yield f"{lock}-{how}-{action}".replace(" ", "-"), start
    for wait in starts:
        for how in ["never opened", "back", "killed"]:
            def start(how=how, wait=wait):
                close_app(how)
                tap_notification(1001)
                time.sleep(wait)
                shell("input keyevent HOME")
                time.sleep(4)
                shell(f"monkey -p {APP} -c android.intent.category.LAUNCHER 1")
            yield f"left-after-{wait}s-{how}".replace(" ", "-"), start


def unlock():
    shell("input keyevent WAKEUP")
    time.sleep(1)
    shell("wm dismiss-keyguard", check=False)
    time.sleep(2)
    shell("input text 1234")
    shell("input keyevent ENTER")
    time.sleep(2)


def check(name, failed, show=False):
    """Waits for the app to open, and says why if it doesn't."""
    start = time.time()
    time.sleep(2)
    while not (ok := opened()) and time.time() - start < SPLASH_WAIT:
        time.sleep(2)
    print(f"{'ok  ' if ok else 'FAIL'} {name} {time.time() - start:.0f}s", flush=True)
    if ok and not show:
        return
    report(name, screenshot())
    if ok:
        return
    failed.append(name)
    print(shell("logcat -d -v brief flutter:V AndroidRuntime:E "
                "DEBUG:V WindowManager:W libc:F *:S | tail -60"))
    print(shell("dumpsys activity activities | grep -A12 "
                f"'Hist .*{APP}' | head -30", check=False))
    # Where each thread is waiting.
    shell(f"kill -3 $(pidof {APP})", check=False)
    time.sleep(3)
    print(shell("cat $(ls -t /data/anr/* | head -1) | "
                "grep -A25 '\"main\"' | head -40", check=False))
    print(shell(f"debuggerd -b $(pidof {APP}) | head -150", check=False), flush=True)


def explore(failed):
    shell("locksettings set-pin 1234", check=False)
    for name, start in locked(["awake", "asleep"], [0.1, 0.4, 0.8, 1.5]):
        shell(f"am force-stop {APP}")
        unlock()
        shell("logcat -c", check=False)
        shell("input keyevent HOME")
        save_todos(1001, 1)
        start()
        check(name, failed, show=True)
    shell("locksettings clear --old 1234", check=False)


def main():
    adb("root")
    time.sleep(3)
    adb("wait-for-device")
    adb("install", "-r", "-g", sys.argv[1])
    shell(f"appops set {APP} SYSTEM_ALERT_WINDOW allow")
    shell(f"appops set {APP} SCHEDULE_EXACT_ALARM allow", check=False)
    failed = []
    explore(failed)
    if len(sys.argv) > 2:
        raise SystemExit(f"{len(failed)} failed: {', '.join(failed)}")
    for how in ["never opened", "home", "back", "killed"]:
        for via in ["popup", "notification"]:
            for id, title in [(1001, "Record a demo"), (1002, "Take a walk"),
                              (1003, "Finish the book")]:
                name = f"{how}-{via}-{id}".replace(" ", "-")
                shell(f"am force-stop {APP}")
                shell("logcat -c", check=False)
                shell("input keyevent HOME")
                minute = next_minute() if via == "popup" else 1
                save_todos(id, minute)
                close_app(how)
                # Settings and other system apps would hide the pop-up.
                shell("input keyevent HOME")
                time.sleep(1)
                if via == "notification":
                    tap_notification(id)
                else:
                    if how == "never opened":
                        deliver(id, title)
                    else:
                        wait_for(minute)
                    if not tap_done(name):
                        print(f"NO POP-UP {name}", flush=True)
                        failed.append(f"{name} (no pop-up)")
                        print(shell("logcat -d -v brief AndroidRuntime:E *:S"))
                        continue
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
                                "DEBUG:V WindowManager:W libc:F *:S | tail -80"))
                    print(shell(f"dumpsys activity {APP}/.MainActivity | head -40"),
                          flush=True)
                elif id == 1001:
                    report(name, screenshot())
    if failed:
        raise SystemExit(f"{len(failed)} failed: {', '.join(failed)}")


if __name__ == "__main__":
    main()
