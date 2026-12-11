#!/bin/sh
# Archiv + Upload zu App Store Connect,
# Aufruf ueber `npm run ios:testflight`.
#
# Baut ein Release-Archiv und laedt es zu App Store Connect hoch. Die
# Build-Nummer ist die Repo-Version (package.json), damit ein Fehlerbericht aus
# TestFlight auf genau einen Commit zeigt (CLAUDE.md Regel 9).
#
# Zugang - eine von zwei Varianten:
#   A) Xcode-Konto: in Xcode > Settings > Accounts angemeldet. Reicht fuer
#      manuelle Laeufe auf diesem Mac; xcodebuild nutzt es mit
#      -allowProvisioningUpdates.
#   B) App-Store-Connect-API-Schluessel (Users and Access > Integrations):
#      ASC_KEY_ID, ASC_ISSUER_ID und der Pfad zur .p8-Datei in ASC_KEY_PATH.
#      Noetig fuer CI oder einen Mac ohne angemeldetes Xcode. Die .p8 nie ins
#      Repo.

set -eu

ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
PROJECT="$ROOT/native/IsiHunt/IsiHunt.xcodeproj"
OUT="${TMPDIR:-/tmp}/isihunt-testflight"
VERSION="$(node -p "require('$ROOT/package.json').version")"

# Ein schmutziger Baum laege unter einer Nummer, die einen anderen Stand meint.
if [ -n "$(git -C "$ROOT" status --porcelain)" ]; then
    echo "Arbeitsbaum nicht sauber - erst committen (Version +1)." >&2
    exit 1
fi

AUTH=""
if [ -n "${ASC_KEY_ID:-}" ]; then
    AUTH="-authenticationKeyPath $ASC_KEY_PATH -authenticationKeyID $ASC_KEY_ID -authenticationKeyIssuerID $ASC_ISSUER_ID"
fi

rm -rf "$OUT" && mkdir -p "$OUT"
cat > "$OUT/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>upload</string>
  <key>teamID</key><string>2ML2A7586J</string>
  <key>signingStyle</key><string>automatic</string>
  <key>uploadSymbols</key><true/>
  <key>manageAppVersionAndBuildNumber</key><false/>
  <key>testFlightInternalTestingOnly</key><false/>
</dict></plist>
EOF

# shellcheck disable=SC2086
xcodebuild archive -project "$PROJECT" -scheme IsiHunt -configuration Release \
    -destination 'generic/platform=iOS' -archivePath "$OUT/IsiHunt.xcarchive" \
    -allowProvisioningUpdates $AUTH CURRENT_PROJECT_VERSION="$VERSION"

# shellcheck disable=SC2086
xcodebuild -exportArchive -archivePath "$OUT/IsiHunt.xcarchive" \
    -exportOptionsPlist "$OUT/ExportOptions.plist" -exportPath "$OUT/export" \
    -allowProvisioningUpdates $AUTH

echo "Hochgeladen: Build $VERSION. Verarbeitung in App Store Connect abwarten."
