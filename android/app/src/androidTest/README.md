# Android launch test

LaunchTest opens the main activity and checks that a new install shows the tour.
Run it from android with the command below on a connected test device.

Set ANDROID_SERIAL to your test device first (`adb devices` lists them). Without it the task stops: a device test
with no serial runs on every phone adb sees, a personal phone too, and uninstalls the app there after.

```powershell
$env:ANDROID_SERIAL = 'emulator-5554'
.\gradlew.bat :app:connectedDebugAndroidTest
```

A run that ran no test fails and names the adb port. The test engine asks the adb server on port 5037 for the
device, even when ANDROID_ADB_SERVER_PORT names another port, so a device that only another adb server lists gives 0
tests. The Gradle run works only with the device on the 5037 server and ANDROID_ADB_SERVER_PORT unset: with it set
to another port while the device is on 5037, the build stops with "Connected device with serial ... not found".
With the device on another adb server, install both APKs and run the test with adb on that port. `install -r` keeps the app's saved data, so
clear it first: LaunchTest needs a new install and fails on an emulator that has run the app before.

```powershell
adb -P 25037 -s emulator-5570 install -r -t app\build\outputs\apk\debug\app-debug.apk
adb -P 25037 -s emulator-5570 install -r -t app\build\outputs\apk\androidTest\debug\app-debug-androidTest.apk
adb -P 25037 -s emulator-5570 shell pm clear com.midknightltd.delaydue
adb -P 25037 -s emulator-5570 shell am instrument -w -r com.midknightltd.delaydue.test/androidx.test.runner.AndroidJUnitRunner
```
