# Friends Downtown AI

A Flutter restaurant app with English and Roman Urdu chat and food recognition for 18 dishes. The Android client talks to a local Node.js menu server and Python inference service over ADB.

| Feature | Implementation |
| --- | --- |
| Food recognition | EfficientNet exported to ONNX, 160 × 160 RGB input |
| Ingredient suggestions | Dish profiles and a confirmation step for uncertain predictions |
| Restaurant questions | TF-IDF and LinearSVC with menu and opening hours from the demo database |

Ingredient suggestions describe common recipes. Confirm allergens and actual ingredients with kitchen staff.

## Project layout

- **mobile/** contains the Flutter app, tests, menu assets and Android project.
- **work/usb/server/** contains the Node.js restaurant API and menu.
- **work/usb/ai/** contains the Python service, ONNX classifier, ingredient profiles and trained chatbot.
- **friends_start.py** launches the local demo from the repository root.

## Windows demo

Use Node.js 24 or later, Python 3.13, Flutter and Android SDK Platform Tools. Only load the bundled joblib model from a trusted copy.

```powershell
cd Friends-Downtown-AI
py -3.13 -m pip install numpy pillow scikit-learn==1.6.1 joblib onnxruntime
py -3.13 friends_start.py --local-only
```

The local check loads the models, requests the menu and exits. For the phone demo, connect an authorized Android device with ADB. The launcher targets TECNO_CN5c by default. Change the device model in work/usb/ai/live.py for another handset. Run `py -3.13 friends_start.py` and leave the terminal open.

## Android build

Add your own Firebase configuration at mobile/android/app/google-services.json for com.example.freind_resturent. In a second terminal from the repository root run

```powershell
cd mobile
flutter pub get
flutter run --debug --dart-define=FRIENDS_CUSTOM_AI=true --dart-define=API_BASE=http://127.0.0.1:8787 --dart-define=ALLOW_LOCAL_HTTP=true
```

The demo uses an in-memory database that resets on restart. Credentials, signing keys, local databases and build outputs are excluded.

