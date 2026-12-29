# Pebbly

Finish big things one small step at a time. Pebbly is a Flutter app for Android and iPhone built with GetX.

![Pebbly](store/graphics/feature-1024x500.png)

- A **task** is something bigger you want to finish, like "Move house".
- A **todo** is one small step towards a task, like "Book a van".

A task can have a deadline, a priority and a category, and the most pressing tasks come first. A todo can repeat daily, weekly or monthly, with reminders at the times you choose. **Plan it for me** picks days and times for todos that don't have one. Reminders ring for about half a minute, or chime once if you prefer. On Android they fill the screen if the phone is locked, and your pebble hops on top of a small stack of stones if you're using another app. On an iPhone they are notifications with your pebble as the picture, because iOS doesn't let apps do either. An hour later, a check-in asks if the todo is done, needs more time or should move to tomorrow.

Each todo you do sets a stone on its task's stack. When the stack is full, the task is finished.

| Screen | What it's for |
| --- | --- |
| Today | Todos from every task, grouped by when they're due |
| Tasks | Every task and how far its stack has grown |
| Progress | What you did each week or month, by category, plus habits and streaks |
| You | Your pebble, daily goal, notifications and theme |

## Run it

You need Flutter 3.47 or later, with Android SDK 37 for Android, or a Mac with Xcode 26 or later for iPhone.

```sh
flutter pub get
flutter run
flutter test
cd android && ./gradlew :app:testDebugUnitTest
```

The last line tests the Kotlin code behind reminders, once the app has been built.

On each pull request, GitHub also answers reminders in Android emulators, with the app closed in every way it can be. `tool/test_android_reminders.py` does the tapping.

To run it on an iPhone, open `ios/Runner.xcworkspace` in Xcode once and choose your team under Signing & Capabilities. Then connect the phone and use `flutter run --release`. With a free Apple Account the app stops opening after 7 days, until you run it again. GitHub builds and tests the iPhone app on every pull request.

To build a version people can try in a browser, run `tool/build_demo.sh`. It opens on sample tasks and starts again on every visit. Reminders can be seen there, but only the phone apps send them.

## How it's organised

- `lib/app/data`: what gets saved, plus storage, reminders and the planner
- `lib/app/controllers`: the rules for tasks, todos, streaks and the profile
- `lib/app/pages` and `lib/app/widgets`: the screens and what they're made of
- `android/app/src/main/kotlin`: delivers reminders while the app is closed, with its own pop-up
- `ios/Runner`: gives an iPhone its next 64 reminders, which is all it holds for an app. The rest follow when the app is opened
- `tool/render_brand.dart`: draws the icon, splash and notification images
- `tool/make_sounds.py`: makes the two reminder sounds

## Release it on Google Play

1. **Create an upload key** and keep a backup somewhere safe:

   ```sh
   keytool -genkey -v -keystore android/upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```

2. **Create `android/key.properties`.** Git ignores this file and the key.

   ```properties
   storeFile=upload.jks
   storePassword=...
   keyAlias=upload
   keyPassword=...
   ```

3. **Build it** with `flutter build appbundle`. For each new upload, raise the number after `+` in `pubspec.yaml`.

4. **Publish the privacy policy** in `assets/privacy_policy.md` at a public web address.

5. **Upload to Play Console** using the text and images in `store/`. Fill in the full-screen intent declaration too, as explained in `store/listing.md`.

The app ID, `com.bharneyjb.pebbly`, can't change after the first upload.

The typeface is Lexend, used under the SIL Open Font License.
