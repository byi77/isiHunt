#!/bin/sh
# Traegt die Repo-Version aus package.json als Build-Nummer (CFBundleVersion)
# in die Info.plist der gebauten App ein (Build-Phase "Build-Nummer aus
# package.json"). Die App zeigt sie in den Optionen und auf dem
# Konto-Bildschirm (`AppVersion.swift`).
#
# Warum: Ein Fehlerbericht ohne Versionsnummer ist wertlos (CLAUDE.md Regel 9).
# Die Nummer zaehlt der pre-commit-Hook in package.json hoch; Web und App
# tragen so dieselbe Nummer fuer denselben Commit. Ohne diese Phase stuende in
# jedem Entwickler-Build auf dem iPhone die feste "1" aus dem Projekt.
#
# Warum in die Info.plist des Produkts: aus demselben Grund wie
# generate-backend-config.sh - sie entsteht bei jedem Build neu, nichts landet
# im Repository, signiert wird erst nach allen Phasen.
#
# Fuer das TestFlight-Archiv zusaetzlich `CURRENT_PROJECT_VERSION=<version>`
# an xcodebuild geben, damit auch die Archiv-Metadaten dieselbe Nummer tragen.
# Weicht ein ausdruecklich gesetzter Wert von package.json ab, bricht der Build
# ab: zwei verschiedene Nummern fuer einen Build waeren schlimmer als keine.
#
# Aufruf: stamp-build-version.sh <package.json> <Info.plist> <Stempel>

set -eu

PACKAGE="$1"
PLIST="$2"
STAMP="$3"
BUDDY=/usr/libexec/PlistBuddy
# Der Wert im Projekt (project.pbxproj), solange niemand ihn ueberschreibt.
PROJECT_DEFAULT=1

# plutil liest JSON; kein node noetig, das in Xcodes Umgebung oft fehlt.
VERSION="$(plutil -extract version raw -o - "$PACKAGE" 2>/dev/null || true)"

# CFBundleVersion: hoechstens drei durch Punkte getrennte Ganzzahlen.
if ! printf '%s' "$VERSION" | grep -Eq '^[0-9]+(\.[0-9]+){0,2}$'; then
    echo "error: Version in $PACKAGE fehlt oder passt nicht zu CFBundleVersion: '$VERSION'"
    exit 1
fi

OVERRIDE="${CURRENT_PROJECT_VERSION:-$PROJECT_DEFAULT}"
if [ "$OVERRIDE" != "$PROJECT_DEFAULT" ] && [ "$OVERRIDE" != "$VERSION" ]; then
    echo "error: CURRENT_PROJECT_VERSION=$OVERRIDE weicht von package.json ($VERSION) ab."
    exit 1
fi

"$BUDDY" -c "Set :CFBundleVersion $VERSION" "$PLIST" >/dev/null 2>&1 \
    || "$BUDDY" -c "Add :CFBundleVersion string $VERSION" "$PLIST" >/dev/null

mkdir -p "$(dirname "$STAMP")"
touch "$STAMP"
echo "note: Build-Nummer $VERSION aus package.json eingetragen."
