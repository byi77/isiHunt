#!/bin/sh
# Schreibt die Lizenztexte aller Swift-Pakete nach IsiHunt/Resources/Licenses.txt.
#
# Warum: MIT und Apache-2.0 verlangen, dass Lizenztext (und bei Apache die
# NOTICE) mit der App ausgeliefert wird. Die Optionen zeigen diese Datei an.
# Von Hand fahren, wenn sich Package.resolved aendert - nicht als Build-Phase,
# weil die Checkouts in DerivedData liegen und ein sauberer Build sie erst holt.
set -eu

HERE="$(cd "$(dirname "$0")/.." && pwd)"
RESOLVED="$HERE/IsiHunt.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
CHECKOUTS="${1:-$(ls -d "$HOME"/Library/Developer/Xcode/DerivedData/IsiHunt-*/SourcePackages/checkouts | head -1)}"
OUT="$HERE/IsiHunt/Resources/Licenses.txt"

{
    echo "isiHunt verwendet folgende Open-Source-Pakete. Ihre Lizenztexte stehen unten vollstaendig."
    echo
    for dir in "$CHECKOUTS"/*; do
        name="$(basename "$dir")"
        version="$(node -e "const p=JSON.parse(require('fs').readFileSync('$RESOLVED','utf8')).pins.find(x=>x.identity==='$name'.toLowerCase());process.stdout.write(p?p.state.version||p.state.revision:'')")"
        echo "========================================"
        echo "$name $version"
        echo "========================================"
        for f in LICENSE LICENSE.txt NOTICE.txt; do
            if [ -f "$dir/$f" ]; then
                cat "$dir/$f"
                echo
            fi
        done
    done
} > "$OUT"
echo "Geschrieben: $OUT"
