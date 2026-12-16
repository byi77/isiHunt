/**
 * Prueft, ob der aktuelle Stand wirklich beim Spieler angekommen ist.
 *
 * ## Warum es dieses Skript gibt
 *
 * Vier Runden Fehlersuche liefen gegen einen Stand, den das Testgeraet nie
 * geladen hatte: lokal v0.1.1, auf dem Handy v0.1.0. Jede Rueckmeldung
 * beschrieb korrekt den alten Code und schickte die Suche in eine neue falsche
 * Richtung.
 *
 * Die Ursache war nicht ein einzelner Fehler, sondern eine Kette ohne
 * Rueckmeldung:
 *
 *     Aenderung -> commit -> push -> Actions -> Pages -> Handy
 *
 * Jedes Glied kann reissen, und keines meldet sich von selbst. Dieses Skript
 * schliesst die Kette: Es fragt den Server, welche Version dort liegt, und
 * vergleicht sie mit der lokalen.
 *
 * ## Aufruf
 *
 *     npm run deploy:check          einmal pruefen
 *     npm run deploy:wait           warten, bis der Deploy durch ist
 *
 * Exit-Code 0 = live und aktuell. Alles andere = nicht ausgeliefert.
 */

import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const { version: lokal } = JSON.parse(readFileSync(join(root, 'package.json'), 'utf8'));

const SEITE = process.env.DEPLOY_URL ?? 'https://byi77.github.io/isiHunt/';
const WARTEN = process.argv.includes('--wait');
const MAX_VERSUCHE = WARTEN ? 40 : 1;
const PAUSE_MS = 15_000;

/** Laedt eine Datei ohne Cache - sonst prueft man den eigenen Zwischenspeicher. */
async function hole(url) {
  const antwort = await fetch(`${url}${url.includes('?') ? '&' : '?'}_=${Date.now()}`, {
    headers: { 'Cache-Control': 'no-cache', Pragma: 'no-cache' },
  });
  if (!antwort.ok) throw new Error(`HTTP ${antwort.status} fuer ${url}`);
  return antwort.text();
}

/**
 * Liest die ausgelieferte Version.
 *
 * Seit ADR-0050 liefert Pages nur noch `site/` aus (Rechtstexte, Hinweis,
 * Abschalt-Service-Worker). Der Deploy schreibt die Version daneben in
 * `version.json`; ohne Spiel-Bundle gibt es keinen anderen Ort, an dem sie
 * stehen koennte. Geholt wird ohne Cache, damit nicht der eigene
 * Zwischenspeicher antwortet.
 *
 * Die Datenschutzseite wird mitgeprueft: Sie ist der Grund, warum es diesen
 * Deploy ueberhaupt noch gibt - die App verlinkt sie.
 */
async function liveVersion() {
  const json = await hole(new URL('version.json', SEITE).href);
  const version = JSON.parse(json).version;
  if (typeof version !== 'string') throw new Error('version.json ohne Versionsnummer.');
  await hole(new URL('datenschutz.html', SEITE).href);
  return { version, bundle: 'version.json + datenschutz.html' };
}

for (let versuch = 1; versuch <= MAX_VERSUCHE; versuch++) {
  try {
    const { version, bundle } = await liveVersion();

    if (version === lokal) {
      console.log(`OK  live v${version} == lokal v${lokal}  (${bundle})`);
      process.exit(0);
    }

    console.log(
      `[${versuch}/${MAX_VERSUCHE}] live v${version}, lokal v${lokal} - noch nicht ausgeliefert`,
    );
  } catch (fehler) {
    console.log(`[${versuch}/${MAX_VERSUCHE}] ${fehler.message}`);
  }

  if (versuch < MAX_VERSUCHE) await new Promise((r) => setTimeout(r, PAUSE_MS));
}

console.error('');
console.error(`  NICHT AUSGELIEFERT: lokal v${lokal} liegt nicht auf ${SEITE}`);
console.error('');
console.error('  Pruefreihenfolge:');
console.error('    1. git status          - ist alles committet?');
console.error('    2. git log origin/main - ist der Commit gepusht?');
console.error('    3. gh run list         - sind CI UND Deploy gruen?');
console.error('');
console.error('  Solange das nicht stimmt, ist jede Rueckmeldung vom Geraet wertlos.');
console.error('  Hintergrund: docs/CODE_STYLE.md 1.9');
console.error('');
process.exit(1);
