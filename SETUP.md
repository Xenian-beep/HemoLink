# HemoLink setup

Needed: Git, Node 22, Java 25 (for emulators), Flutter, Android Studio.

```
npm install -g firebase-tools
dart pub global activate flutterfire_cli
firebase login
```

## Create and connect Firebase
From the project root:
```
node scripts/firebase_setup.js
```
If the ID `hemolink-codepulse` is taken: `node scripts/firebase_setup.js your-other-id`.

Then, in the Firebase console:
1. Authentication > Sign-in method > enable **Phone**, and add a test phone number.
2. Project settings > Android app > add your debug SHA-1 and SHA-256 (`cd app/android` then `./gradlew signingReport`), then run `flutterfire configure` again inside `app`.
3. After your first sign-in, create Firestore collection `admins` with a document whose ID is your user UID.

Cloud Functions deployment needs the Blaze plan. Set a budget alert. The base project's AI assistant also needs paid API keys and is out of scope.

## Run locally (no Blaze needed)
```
cd functions && npm install && cd ..
firebase emulators:start
node scripts/seed_emulator.js        # second terminal
cd app && flutter run --dart-define=USE_EMULATORS=true
```
The app still needs `app/lib/firebase_options.dart`. Without a Firebase project yet, copy it from `firebase_options.dart.example`.

## Tests
```
cd tests && npm install && npm test
cd ../app && flutter analyze && flutter test
```
