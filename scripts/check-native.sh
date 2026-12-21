#!/usr/bin/env bash
# Build-only by default. Pass one explicit, unlocked QA target to install and run Hypium.
set -euo pipefail
cd "$(dirname "$0")/.."
bash ../HAR/prepare-profile.sh
studio="${DEVECO_HOME:-/Applications/DevEco-Studio.app/Contents}"
export DEVECO_SDK_HOME="${DEVECO_SDK_HOME:-$studio/sdk}"
if [[ ! -d "$DEVECO_SDK_HOME/openharmony" && -d "$studio/sdk/default" && ! -d "$DEVECO_SDK_HOME/default" ]]; then export DEVECO_SDK_HOME="$studio/sdk"; fi
export JAVA_HOME="${JAVA_HOME:-$studio/jbr/Contents/Home}"
export PATH="$studio/tools/node/bin:$studio/sdk/default/openharmony/toolchains:$PATH"
work=$(mktemp -d "${TMPDIR:-/tmp}/weilan-native.XXXXXXXX")
echo "Local reports: $work"
# Fixture capture replaces the test entry temporarily. Discard its incremental ArkTS outputs.
"$studio/tools/hvigor/bin/hvigorw" --mode module -p module=entry@default -p product=default clean > "$work/clean.log" 2>&1
for module in default ohosTest; do
  "$studio/tools/hvigor/bin/hvigorw" --mode module -p "module=entry@$module" -p product=default assembleHap > "$work/$module.log" 2>&1
  grep 'BUILD SUCCESSFUL' "$work/$module.log"
done
if [[ -z "${1:-}" ]]; then exit 0; fi
device="$1"
hdc list targets | tr -d '\r' | grep -Fxq -- "$device"
for module in default ohosTest; do
  hap="entry/build/default/outputs/$module/entry-$module-signed.hap"
  test -f "$hap"
  shasum -a 256 "$hap" >> "$work/packages.sha256"
  hdc -t "$device" install -r "$hap" > "$work/$module.install"
  grep 'install bundle successfully' "$work/$module.install"
done
hdc -t "$device" shell aa test -b com.example.weibo -m entry_test -s unittest OpenHarmonyTestRunner \
  -s timeout 60000 -w 120000 > "$work/hypium.log"
awk '
  /OHOS_REPORT_STATUS: numtests=/ { split($0, fields, "="); total = fields[2]+0 }
  /OHOS_REPORT_RESULT: stream=Tests run:/ {
    print
    gsub(/,/, "")
    ok = (NF == 12 && $4+0 > 0 && $4+0 == total && $6 == 0 && $8 == 0 && $10+0 == total && $12+0 == 0)
  }
  /TestFinished-ResultCode: 0/ { done = 1 }
  END { exit !(ok && done) }
' "$work/hypium.log"
