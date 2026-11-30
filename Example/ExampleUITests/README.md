# Native hosted UI screenshot evidence

The tests use the existing Example app and public SDK configuration with synthetic
records. The 22 light/dark scene and date-picker snapshot tests do not submit forms.
`test_fullStandardFlow` records consent, saves synthetic names and prefilled ID details,
uploads DEBUG-generated card/no-face frames, submits to the fixture, closes status,
and asserts the Example's completed callback and fixture upload order. These tests
make no claim about real identity verification or biometric providers. No API keys,
real identity images, database, or external provider calls are used.

From the repository root, start the loopback fixture in a separate process session.
`nohup` alone can remain in the command runner's process group and be terminated
when that group ends. This form detaches the session and redirects all standard IO:

```sh
python3 - <<'PY'
from pathlib import Path
import subprocess
script = Path('mobile/scripts/ui_reference_server.py').resolve()
with open('/tmp/identified-ui-fixture-8341.log', 'ab', buffering=0) as log:
    process = subprocess.Popen(
        ['nohup', 'python3', '-u', str(script)],
        stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT,
        start_new_session=True, close_fds=True,
    )
Path('/tmp/identified-ui-fixture-8341.pid').write_text(str(process.pid) + '\n')
print('Fixture PID:', process.pid)
PY
```

Do not start another copy if port 8341 already has the intended fixture listener.
After startup, verify it in a separate command invocation before starting Xcode:

```sh
lsof -nP -iTCP:8341 -sTCP:LISTEN
curl --fail --show-error --max-time 5 \
  -H 'Authorization: Bearer ui-entry' \
  http://127.0.0.1:8341/api/v1/sessions/current
python3 -m unittest discover -s mobile/scripts -p test_ui_reference_server.py -v
```

Bearer `ui-{scene}` selects entry, consent, checklist, name, id, documents, selfie,
address, review, or status. Each full-flow run creates its own
`ui-flow-standard-<UUID>` token; `GET /__fixture__/<token>` exposes its synthetic
metadata, upload type/role order, and submitted flag. Restarting the server clears
in-memory flow records; keep it running throughout an Xcode run.

Run serially with other builds using the shared DerivedData:

```sh
xcodebuild test \
  -project mobile/ios/Example/IdentifiedExample.xcodeproj \
  -scheme IdentifiedExample -configuration Debug \
  -destination 'platform=iOS Simulator,id=16520F16-77B1-4106-82C3-C0D258682F79' \
  -derivedDataPath "$HOME/Library/Developer/Xcode/DerivedData/shared" \
  -parallel-testing-enabled NO \
  -only-testing:ExampleUITests/HostedUiScreenshotTests \
  -resultBundlePath /tmp/identified-native-ui.xcresult \
  CODE_SIGNING_ALLOWED=NO
xcrun xcresulttool export attachments \
  --path /tmp/identified-native-ui.xcresult \
  --output-path /tmp/identified-native-ui-attachments
```

Choose unused result-bundle and export paths for each run. To run only the standard flow, use
`-only-testing:ExampleUITests/HostedUiScreenshotTests/test_fullStandardFlow`.
Use `test_interruptedCaptureRetries` on the same class to exercise ID and selfie
upload retries and a temporary biometric service failure with synthetic frames.
Attachments include `flow-standard-card-front-preview.png`,
`flow-standard-card-back-preview.png`, `flow-standard-selfie-preview.png`,
`flow-standard-review-accepted-captures.png`, and `flow-standard-status.png`.
Scanning attachments are retained only when naturally visible; their absence is
not a failure. The export manifest maps attachment names to exported files.

Run again with an available compact iPhone simulator and a separate result bundle
for narrow viewport evidence. The DEBUG-only
`-IdentifiedExampleAppearance light|dark` argument uses public
`Appearance.colorScheme`; Release ignores it. The full flow adds
`-IdentifiedFixtureCamera YES` and leaves prefilled DOB unchanged.

Android's `HostedUiScreenshotTest.kt` uses a strict on-device MockWebServer with
frozen copies of the scene records. These screenshot tests need no host server,
adb reverse, camera permission, or HTTP mutations. Other capture and
`FlowIntegrationTest` tests are separate; this README does not assert their source
is unchanged. FLAG_SECURE is cleared only inside the synthetic screenshot test.
The back/close test asserts the public cancellation result and GET-only navigation.

From `mobile/android`, select an emulator explicitly and enable Gradle's additional
output export. The instrumentation argument is a **device** directory, not a host
path. Gradle copies its contents to host build outputs before uninstalling the test
APK. Do not depend on a later adb pull from app-owned storage after uninstall.

```sh
ANDROID_SERIAL=emulator-5554 ./gradlew :identified-sdk:connectedDebugAndroidTest \
  --no-configuration-cache \
  -Pandroid.enableAdditionalTestOutput=true \
  -Pandroid.testInstrumentationRunnerArguments.class=cc.identified.sdk.HostedUiScreenshotTest \
  -Pandroid.testInstrumentationRunnerArguments.additionalTestOutputDir=/sdcard/Android/media/cc.identified.sdk.test/additional_test_output
find identified-sdk/build/outputs -type f -name '*.png'
```

Retain the PNGs from Gradle's host additional-output directory immediately after
the run, before another build cleans/replaces outputs. Verify all 22 expected names:
`light-{scene}.png`, `dark-{scene}.png`, and `{scheme}-id-datepicker.png`.
When running instrumentation directly without Gradle export, retrieve the files
before uninstalling the test APK. Without an output argument the test writes under
its first external media directory in `hosted-ui-screenshots`; that fallback does
not itself establish Gradle host export. The capture helper waits for Compose and
instrumentation idle plus 500 ms of real compositor time before full-display capture.

Inspect the resulting PNGs against `mobile/.ui-evidence/web` (and viewport-specific
web references). A passing test or 22 existing files alone does not establish pixel
parity, artifact freshness, or successful host export for a new run. Builds and
runtime verification are serialized by the parent.
