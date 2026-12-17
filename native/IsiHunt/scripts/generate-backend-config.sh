#!/bin/sh
# Traegt den Supabase-Zugang aus der .env.production des Web-Spiels in die
# Info.plist der gebauten App ein (Phase 4a, Build-Phase "Backend-Zugang aus
# .env.production"). Die App liest ihn in `BackendEnvironment.swift`.
#
# Warum aus der .env.production und nicht aus einer eigenen Datei der App:
# Web und App sprechen mit demselben Supabase-Projekt und denselben Konten.
# Eine zweite Kopie von URL und Schluessel waere eine zweite Wahrheit, die beim
# naechsten Schluesselwechsel still veraltet - die App spraeche dann ins Leere,
# waehrend das Web laeuft. So liest der Build dieselbe Datei wie `vite build`.
#
# Warum in die Info.plist des Produkts und nicht als xcconfig oder als
# generierte Swift-Datei:
# - xcconfig: "//" beginnt dort einen Kommentar, eine URL liesse sich nur
#   verbogen schreiben; ausserdem waere es wieder eine zweite Datei.
# - Swift-Datei im Build-Ordner: Xcode kompiliert Ausgaben einer Skriptphase
#   nicht mit (gemessen: "cannot find 'BackendEnvironment' in scope"). Im
#   Quellordner muesste sie per .gitignore vor dem Einchecken geschuetzt
#   werden und fehlte beim allerersten Build.
# Die Info.plist im Produkt entsteht bei jedem Build neu, nichts davon landet
# im Repository. Signiert wird erst nach allen Phasen.
#
# Der Schluessel ist der oeffentliche `publishable`-Schluessel (er steckt
# ohnehin im Web-Bundle). Trotzdem gibt dieses Skript ihn nie aus - Build-Logs
# landen gern in Fehlerberichten.
#
# Aufruf: generate-backend-config.sh <.env.production> <Info.plist> <Stempel>

set -eu

ENV_FILE="$1"
PLIST="$2"
STAMP="$3"
BUDDY=/usr/libexec/PlistBuddy

read_value() {
    # Letzte Zuweisung gewinnt wie bei dotenv; Leerraum und Anfuehrungszeichen weg.
    grep -E "^[[:space:]]*$1[[:space:]]*=" "$ENV_FILE" 2>/dev/null \
        | tail -n 1 \
        | sed -E "s/^[^=]*=[[:space:]]*//; s/[[:space:]]+$//; s/^\"(.*)\"$/\\1/; s/^'(.*)'$/\\1/"
}

URL_VALUE=""
KEY_VALUE=""
GOOGLE_ID=""
if [ -f "$ENV_FILE" ]; then
    URL_VALUE="$(read_value VITE_SUPABASE_URL)"
    KEY_VALUE="$(read_value VITE_SUPABASE_ANON_KEY)"
    GOOGLE_ID="$(read_value GOOGLE_IOS_CLIENT_ID)"
else
    echo "warning: $ENV_FILE fehlt - die App startet ohne Online-Dienst."
fi

# Ein Tippfehler in der .env soll den Build anhalten, statt eine kaputte
# Adresse auszuliefern.
case "$URL_VALUE" in
    "") ;;
    https://*) ;;
    *) echo "error: VITE_SUPABASE_URL muss mit https:// beginnen."; exit 1 ;;
esac
if printf '%s' "$URL_VALUE$KEY_VALUE" | grep -q '[^A-Za-z0-9._:/-]'; then
    echo "error: VITE_SUPABASE_URL oder VITE_SUPABASE_ANON_KEY enthaelt unerwartete Zeichen."
    exit 1
fi
if [ -z "$URL_VALUE" ] || [ -z "$KEY_VALUE" ]; then
    echo "warning: Supabase-Zugang unvollstaendig - die App startet ohne Online-Dienst."
fi

set_entry() {
    "$BUDDY" -c "Delete :$1" "$PLIST" >/dev/null 2>&1 || true
    "$BUDDY" -c "Add :$1 string $2" "$PLIST" >/dev/null
}

set_entry IsiHuntBackendURL "$URL_VALUE"
set_entry IsiHuntBackendKey "$KEY_VALUE"

# Google-Anmeldung (SOCIAL_LOGIN_PLAN.md Schritt 4): Das SDK liest die
# Client-ID als `GIDClientID` und verlangt die umgekehrte Client-ID als
# URL-Schema - sonst bricht es mit einer Ausnahme ab. Beide entstehen aus
# einem Wert, damit sie nie auseinanderlaufen. Ohne Wert bleibt beides weg,
# und die App blendet den Google-Knopf aus.
"$BUDDY" -c "Delete :GIDClientID" "$PLIST" >/dev/null 2>&1 || true
"$BUDDY" -c "Delete :CFBundleURLTypes" "$PLIST" >/dev/null 2>&1 || true
case "$GOOGLE_ID" in
    "") ;;
    *.apps.googleusercontent.com)
        if printf '%s' "$GOOGLE_ID" | grep -q '[^A-Za-z0-9.-]'; then
            echo "error: GOOGLE_IOS_CLIENT_ID enthaelt unerwartete Zeichen."
            exit 1
        fi
        # 123-abc.apps.googleusercontent.com -> com.googleusercontent.apps.123-abc
        SCHEME="com.googleusercontent.apps.${GOOGLE_ID%.apps.googleusercontent.com}"
        "$BUDDY" -c "Add :GIDClientID string $GOOGLE_ID" "$PLIST" >/dev/null
        "$BUDDY" -c "Add :CFBundleURLTypes array" \
            -c "Add :CFBundleURLTypes:0 dict" \
            -c "Add :CFBundleURLTypes:0:CFBundleURLSchemes array" \
            -c "Add :CFBundleURLTypes:0:CFBundleURLSchemes:0 string $SCHEME" "$PLIST" >/dev/null
        ;;
    *) echo "error: GOOGLE_IOS_CLIENT_ID muss auf .apps.googleusercontent.com enden."; exit 1 ;;
esac

mkdir -p "$(dirname "$STAMP")"
touch "$STAMP"
echo "note: Backend-Zugang eingetragen (URL gesetzt: $([ -n "$URL_VALUE" ] && echo ja || echo nein), Schluessel gesetzt: $([ -n "$KEY_VALUE" ] && echo ja || echo nein), Google-Client-ID gesetzt: $([ -n "$GOOGLE_ID" ] && echo ja || echo nein))."
