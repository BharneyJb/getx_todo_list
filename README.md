# Pebbly

Finish big things one small step at a time. Pebbly is a Flutter app for Android built with GetX.

![Pebbly](store/graphics/feature-1024x500.png)

- A **task** is something bigger you want to finish, like "Move house".
- A **todo** is one small step towards a task, like "Book a van".

Each todo you do sets a stone on its task's stack. When the stack is full, the task is finished.

| Screen | What it's for |
| --- | --- |
| Today | Todos from every task, grouped by when they're due |
| Tasks | Every task and how far its stack has grown |
| You | Your streak, last seven days, pebble, daily goal and theme |

## Run it

You need Flutter 3.47 or later and Android SDK 37.

```sh
flutter pub get
flutter run
flutter test
```

To build a version people can try in a browser, run `tool/build_demo.sh`. It opens on sample tasks and starts again on every visit. Reminders only work in the Android app.

## How it's organised

- `lib/app/data`: what gets saved, plus storage and reminders
- `lib/app/controllers`: the rules for tasks, todos, streaks and the profile
- `lib/app/pages` and `lib/app/widgets`: the screens and what they're made of
- `tool/render_brand.dart`: draws the icon, splash and notification images

## Release it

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

5. **Upload to Play Console** using the text and images in `store/`.

The app ID, `com.bharneyjb.pebbly`, can't change after the first upload.

The typeface is Lexend, used under the SIL Open Font License.
