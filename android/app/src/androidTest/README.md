# Android launch test

LaunchTest opens the main activity and checks that a new install shows the tour.
Run it from android with the command below on a connected test device.

Set ANDROID_SERIAL to your test device first (`adb devices` lists them). Without it the task stops: a device test
with no serial runs on every phone adb sees, a personal phone too, and uninstalls the app there after.

```powershell
$env:ANDROID_SERIAL = 'emulator-5554'
.\gradlew.bat :app:connectedDebugAndroidTest
```
