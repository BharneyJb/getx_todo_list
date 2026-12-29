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
REPORT = f"{DATA}/files/startup_problem.txt"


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
          # The app has been stopped, and wouldn't hear this otherwise.
          f"-f 0x20 -n {APP}/.ReminderReceiver")
    time.sleep(8)


def tap_done(name):
    """Taps the stone to the left of the white one in the pop-up."""
    before = None
    for _ in range(12):
        picture = screenshot()
        width, height = picture.size
        x = round(width * 0.55)
        white = [y for y in range(height // 12, height // 2)
                 if min(picture.getpixel((x, y))) > 245]
        now = white[len(white) // 3] if len(white) > height * 0.015 else None
        # The stones fall into place first.
        if now and now == before:
            report(f"{name}-popup", picture)
            shell(f"input tap {round(width * 0.14)} {now}")
            return True
        before = now
        time.sleep(0.5)
    report(f"{name}-popup", picture)
    return False


def tap_notification(id):
    """Opens the app as the Done button of a standard notification does."""
    open_from_reminder(id, "done")


def open_from_reminder(id, action):
    shell(f"am start -a {APP}.REMINDER_{action} "
          "-c android.intent.category.LAUNCHER -f 0x10000000 "
          f"-n {APP}/.MainActivity --ei todoId {id}")


def on_screen():
    """The words on screen. The splash screen has none."""
    shell("rm -f /sdcard/ui.xml; uiautomator dump /sdcard/ui.xml", check=False)
    return shell("cat /sdcard/ui.xml", check=False)


def unlock():
    shell("input keyevent WAKEUP")
    time.sleep(1)
    shell("wm dismiss-keyguard", check=False)
    time.sleep(1)
    shell("input text 1234; input keyevent ENTER")
    time.sleep(2)


def expect(name, words, failed, longest=25):
    """Waits for words to appear, and shows what happened if they don't."""
    start = time.time()
    ok = False
    while not ok and time.time() - start < longest:
        time.sleep(2)
        ok = words in on_screen()
    print(f"{'ok  ' if ok else 'FAIL'} {name} {time.time() - start:.0f}s", flush=True)
    report(name, screenshot())
    if ok:
        return
    failed.append(name)
    print(shell("logcat -d -v brief flutter:V AndroidRuntime:E DEBUG:V "
                "ActivityTaskManager:W *:S | tail -60"))
    print(shell(f"cat {REPORT}", check=False), flush=True)


def start_afresh(id=1001, at=1):
    shell(f"am force-stop {APP}")
    shell("logcat -c", check=False)
    shell("input keyevent HOME")
    save_todos(id, at)


def test_popup(failed):
    for how in ["never opened", "home", "back", "killed"]:
        name = f"popup-{how}".replace(" ", "-")
        minute = next_minute()
        start_afresh(at=minute)
        close_app(how)
        # Settings and other system apps would hide the pop-up.
        shell("input keyevent HOME")
        if how == "never opened":
            deliver(1001, "Record a demo")
        else:
            wait_for(minute)
        if tap_done(name):
            expect(name, "Done today", failed)
        else:
            failed.append(f"{name} (no pop-up)")


def test_lock_screen(failed):
    shell("locksettings set-pin 1234")
    for how in ["never opened", "back", "killed", "home"]:
        for action, words in [("done", "Done today"), ("ring", "Not now")]:
            start_afresh()
            close_app(how)
            shell("input keyevent SLEEP")
            time.sleep(3)
            open_from_reminder(1001, action)
            time.sleep(5)
            unlock()
            expect(f"locked-{how}-{action}".replace(" ", "-"), words, failed)
    shell("locksettings clear --old 1234")
    unlock()


def test_stuck(failed):
    """Breaks the saved data, which leaves the app on its splash screen."""
    saved = f"{DATA}/app_flutter/GetStorage.gs"
    start_afresh()
    shell(f"rm -f {REPORT}; mv {saved} {saved}.good && mkdir {saved}")
    tap_notification(1001)
    time.sleep(7)
    shell(f"rmdir {saved} && mv {saved}.good {saved}")
    expect("stuck-once", "Done today", failed, longest=40)
    print(shell(f"head -c 1500 {REPORT}", check=False))
    if "Impeller" in shell("logcat -d flutter:V *:S | tail -1"):
        failed.append("stuck-once (kept the same way of drawing)")
    shell(f"am force-stop {APP}; rm {saved}* && mkdir {saved}")
    shell(f"monkey -p {APP} -c android.intent.category.LAUNCHER 1")
    expect("stuck-twice", "couldn’t open", failed, longest=50)
    # The splash screen would hide a message from the app itself.
    if "RestartActivity" not in shell("dumpsys activity activities | grep -i resumed"):
        failed.append("stuck-twice (message hidden)")
    shell(f"rmdir {saved}; rm {DATA}/shared_prefs/startup.xml")


def main():
    adb("root")
    time.sleep(3)
    adb("wait-for-device")
    adb("install", "-r", "-g", sys.argv[1])
    shell(f"appops set {APP} SYSTEM_ALERT_WINDOW allow")
    shell(f"appops set {APP} SCHEDULE_EXACT_ALARM allow", check=False)
    failed = []
    test_stuck(failed)
    test_popup(failed)
    test_lock_screen(failed)
    if failed:
        raise SystemExit(f"{len(failed)} failed: {', '.join(failed)}")


if __name__ == "__main__":
    main()
