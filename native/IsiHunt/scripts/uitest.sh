#!/bin/sh
# UI-Tests der nativen App im Simulator, Aufruf ueber `npm run ios:uitest`.
#
# Spielt Solo, Tageslauf, Endlos, Bot-Duell, Online-Duell (Demo-Bots) und
# alle Menueseiten gegen die Demo-Server des Debug-Builds - nichts davon
# schreibt auf den echten Server. Autopilot und Zeitraffer setzen die Tests
# selbst (IsiHuntUITests/IsiHuntUITestCase.swift).
#
#   npm run ios:uitest                          alle Tests
#   npm run ios:uitest -- OnlineDuelUITests     eine Testklasse
#   npm run ios:uitest -- RunFlowUITests/testBotDuel
#
# Geraet: ISIHUNT_SIM=<Name oder UDID>, sonst "iPhone 17". Ergebnisse und
# Bildschirmfotos landen im .xcresult unter $TMPDIR/isihunt-uitest.

set -eu

ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
PROJECT="$ROOT/native/IsiHunt/IsiHunt.xcodeproj"
OUT="${TMPDIR:-/tmp}/isihunt-uitest"
DEVICE="${ISIHUNT_SIM:-iPhone 17}"
# Gleiche Namen gibt es je iOS-Version mehrfach; eine UDID ist dann die
# einzige eindeutige Wahl und braucht `id=` statt `name=`.
case "$DEVICE" in
    ????????-????-????-????-????????????) DESTINATION="platform=iOS Simulator,id=$DEVICE" ;;
    *) DESTINATION="platform=iOS Simulator,name=$DEVICE" ;;
esac

# Die Kommandozeilenwerkzeuge allein haben weder xcodebuild noch simctl.
if [ -z "${DEVELOPER_DIR:-}" ] && [ -d /Applications/Xcode.app ]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

ONLY=""
for test in "$@"; do
    ONLY="$ONLY -only-testing:IsiHuntUITests/$test"
done

rm -rf "$OUT/result.xcresult"
mkdir -p "$OUT"

# shellcheck disable=SC2086 # ONLY soll in einzelne Argumente zerfallen.
xcodebuild test \
    -project "$PROJECT" \
    -scheme IsiHunt \
    -configuration Debug \
    -destination "$DESTINATION" \
    -resultBundlePath "$OUT/result.xcresult" \
    $ONLY \
    | grep -E "Test (Case|Suite)|error:|failed|passed|\*\* TEST" || true

echo "Ergebnis: $OUT/result.xcresult"
# grep schluckt den Exit-Code von xcodebuild - das Ergebnisbuendel entscheidet.
xcrun xcresulttool get test-results summary --path "$OUT/result.xcresult" \
    | node -e "let s='';process.stdin.on('data',d=>s+=d).on('end',()=>{const r=JSON.parse(s);console.log('Ergebnis: '+r.result+' - '+r.passedTests+' bestanden, '+r.failedTests+' fehlgeschlagen, '+r.skippedTests+' uebersprungen');process.exit(r.result==='Passed'?0:1)})"
