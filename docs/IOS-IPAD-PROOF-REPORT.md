# Delay Due iPad proof

The verdict and model gate proofs now capture the main screen and crop to the first app window. The crop converts the window frame from points to pixels at the screen scale to keep the centered iPhone window intact on iPad. A full-screen window uses the original capture. The proof still checks the verdict amount with the Offline chip and the gate answer with the On this device chip.

Both proofs skip on a simulator unless `PHONE_FAKE=1` is set in the test runner. Set `TEST_RUNNER_PHONE_FAKE=1` on `xcodebuild test` to exercise the scripted paths. Physical devices run the real model by default.

The proof file type-checked for both device and simulator with Xcode 27.2. The SDK reports a deprecation warning for `UIScreen.main.scale`, which supplies the display scale to the test runner outside the app's window scene.

The simulator build-for-testing attempt wrote its [build log](../../build-ip-delay-due/build.log) to the requested derived-data directory. Xcode stopped during Swift package manifest evaluation because the session denied its child sandbox. CoreSimulator is also inaccessible in this session. The simulator lane and physical iPad run still need to verify the UI and attachments.
