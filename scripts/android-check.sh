#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
sdk_dir="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
export ANDROID_HOME="$sdk_dir"
export JAVA_HOME="${JAVA_HOME:-/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home}"
export ANDROID_AVD_HOME="${ANDROID_AVD_HOME:-$repo_dir/android/.avd}"
adb="$sdk_dir/platform-tools/adb"
emulator="$sdk_dir/emulator/emulator"

# Use the disposable invitation fixture for a local stack. The inner pass performs the build.
if [[ "${1:-}" != --fixture-ready ]] && grep -Eq '^supabase.url=http://10\.0\.2\.2:56321/?$' "$repo_dir/android/local.properties" 2>/dev/null; then
    exec python3 -B "$repo_dir/scripts/android-onboarding-local.py"
fi
python3 -B "$repo_dir/scripts/android-generate-text.py" --check
python3 -B "$repo_dir/scripts/android-interface-audit.py"
cd "$repo_dir/android"
./gradlew :app:assembleDebug :app:testDebugUnitTest :app:lintDebug

if ! "$adb" devices | grep -q 'emulator-.*device$'; then
    "$emulator" -avd exit-android -no-window -no-audio -no-snapshot -gpu swiftshader_indirect > "$repo_dir/android/.avd/emulator.log" 2>&1 &
    emulator_pid=$!
    trap 'kill "$emulator_pid" 2>/dev/null || true' EXIT
fi
"$adb" wait-for-device
for _ in $(seq 1 120); do
    if [ "$("$adb" shell getprop sys.boot_completed | tr -d '\r')" = 1 ]; then break; fi
    sleep 2
done
if [ "$("$adb" shell getprop sys.boot_completed | tr -d '\r')" != 1 ]; then
    echo 'Android emulator did not boot' >&2
    exit 1
fi
./gradlew :app:connectedDebugAndroidTest
"$adb" install -r app/build/outputs/apk/debug/app-debug.apk >/dev/null
"$adb" shell am start -n sh.dreamcloud.exit/.MainActivity >/dev/null
"$adb" shell dumpsys activity activities | grep -q 'sh.dreamcloud.exit/.MainActivity'
echo 'Android checks passed.'
