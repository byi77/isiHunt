/**
 * Haelt die Claude-Memory zwischen mehreren Rechnern gleich.
 *
 * ## Warum es dieses Skript gibt
 *
 * Claude Code legt seine Erinnerungen unter
 * `~/.claude/projects/<pfad-slug>/memory/` ab - ausserhalb des Repos, also
 * rechnerlokal. Wer an zwei Rechnern arbeitet, hat dort zwei auseinander
 * laufende Staende: eine Korrektur, die auf dem einen Rechner gelernt wurde,
 * fehlt auf dem anderen, und Claude wiederholt dort denselben Fehler.
 *
 * Die Dateien sind winzig (wenige Kilobyte) und aendern sich selten. Sie
 * gehoeren deshalb in dasselbe Git, das ohnehin zwischen den Rechnern laeuft -
 * kein Cloud-Client, kein Symlink, kein Hintergrundprozess.
 *
 * Der Ordner `~/.claude/projects/<slug>/` enthaelt daneben die
 * Sitzungstranskripte (`.jsonl`, dreistellige Megabyte). Die bleiben bewusst
 * draussen: Sie sind Historie, kein Wissen, und Claude schreibt waehrend
 * laufender Sitzungen hinein.
 *
 * ## Aufruf
 *
 *     npm run memory:save          Abgleich in beide Richtungen (vor dem Commit)
 *     npm run memory:load          dasselbe (nach dem Klonen / nach git pull)
 *     npm run memory:check         nur melden, nichts schreiben
 *
 * Exit-Code 0 = in Ordnung. Bei `--check` bedeutet 1: die Staende weichen ab.
 */

import {
  readFileSync,
  writeFileSync,
  readdirSync,
  mkdirSync,
  existsSync,
  statSync,
  rmSync,
} from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { homedir } from 'node:os';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');

/** Im Repo versioniert - reist mit jedem Klon mit. */
const IM_REPO = join(root, '.claude', 'memory');

/**
 * Claude bildet den Ordnernamen aus dem absoluten Projektpfad: Doppelpunkt und
 * Trennzeichen werden zu Bindestrichen (`C:\Git\isiHunt` -> `C--Git-isiHunt`).
 * Der Slug wird hier aus dem tatsaechlichen Pfad berechnet statt fest
 * verdrahtet, damit das Skript auch dann trifft, wenn das Repo woanders liegt.
 */
function slugFuer(pfad) {
  return pfad.replace(/[:\\/]/g, '-');
}

/**
 * Sucht den Memory-Ordner dieser Arbeitskopie.
 *
 * Windows unterscheidet die Gross-/Kleinschreibung des Laufwerksbuchstabens
 * nicht, Claude Code schreibt aber mal `C--Git-isiHunt` und mal
 * `c--Git-isiHunt` - je nachdem, wie die Sitzung gestartet wurde. Beide
 * Varianten werden geprueft; gefunden wird die, die existiert.
 */
function findeClaudeMemory() {
  const basis = join(homedir(), '.claude', 'projects');
  const kandidaten = [
    slugFuer(root),
    slugFuer(root.charAt(0).toUpperCase() + root.slice(1)),
    slugFuer(root.charAt(0).toLowerCase() + root.slice(1)),
  ];

  for (const kandidat of new Set(kandidaten)) {
    const pfad = join(basis, kandidat, 'memory');
    if (existsSync(pfad)) return pfad;
  }

  // Keiner existiert - den erstgenannten zurueckgeben, damit `load` ihn anlegen
  // kann. `save` faengt den leeren Fall separat ab.
  return join(basis, kandidaten[0], 'memory');
}

const IN_CLAUDE = findeClaudeMemory();

/** Liest einen Ordner als Map von Dateiname -> Inhalt. Fehlt er, ist er leer. */
function lies(ordner) {
  if (!existsSync(ordner)) return new Map();
  const dateien = readdirSync(ordner)
    .filter((n) => n.endsWith('.md'))
    .filter((n) => statSync(join(ordner, n)).isFile());
  return new Map(dateien.map((n) => [n, readFileSync(join(ordner, n), 'utf8')]));
}

/**
 * Stand des letzten Abgleichs auf diesem Rechner: Dateiname -> Inhalt.
 *
 * Liegt neben dem Memory-Ordner, nicht darin, und ist kein `.md` - Claude
 * liest ihn also nicht als Erinnerung, und er reist nicht ins Repo. Er muss
 * rechnerlokal sein, denn er beantwortet die Frage "was hat DIESER Rechner
 * zuletzt gesehen?".
 */
const STAND = join(dirname(IN_CLAUDE), 'memory-sync-stand.json');

function liesStand() {
  if (!existsSync(STAND)) return new Map();
  return new Map(Object.entries(JSON.parse(readFileSync(STAND, 'utf8'))));
}

/** Der Index ist eine Liste von Zeilen; zwei Staende lassen sich vereinen. */
const INDEX = 'MEMORY.md';

function vereineIndex(lokal, repo) {
  const zeilen = lokal.split('\n').filter((z) => z.trim() !== '');
  for (const z of repo.split('\n')) {
    if (z.trim() !== '' && !zeilen.includes(z)) zeilen.push(z);
  }
  return zeilen.join('\n') + '\n';
}

/**
 * Gleicht `~/.claude` und Repo in beide Richtungen ab - als Dreiwege-Abgleich
 * gegen den Stand des letzten Abgleichs.
 *
 * Warum nicht einfach eine Seite spiegeln: Das alte `save` kopierte
 * `~/.claude` ins Repo und loeschte dort alles, was lokal fehlte. Auf einem
 * Rechner, auf dem `memory:load` nie lief, der aber schon eine eigene
 * Erinnerung hatte, loeschte ein `/finish` so sechs Erinnerungen der anderen
 * Rechner (2026-12-10). Und ein `git pull` mit geaenderter Erinnerung wurde
 * vom naechsten `save` mit dem alten lokalen Stand ueberschrieben.
 *
 * Der Stand des letzten Abgleichs trennt die Faelle: Hat sich nur eine Seite
 * gegenueber dem Stand bewegt, gewinnt sie - auch eine Loeschung, damit eine
 * als falsch erkannte Erinnerung ueberall verschwindet. Haben sich beide
 * bewegt, wird der Index vereint; jede andere Datei ist ein Konflikt, und es
 * wird nichts geschrieben. Ohne Stand (erster Lauf) gilt "nie gesehen": Was
 * nur auf einer Seite liegt, wird auf die andere kopiert, nie geloescht.
 */
function gleicheAb(richtung) {
  const lokal = lies(IN_CLAUDE);
  const repo = lies(IM_REPO);
  const stand = liesStand();

  const ergebnis = new Map();
  const konflikte = [];
  const namen = new Set([...lokal.keys(), ...repo.keys(), ...stand.keys()]);

  for (const name of [...namen].sort()) {
    const l = lokal.get(name);
    const r = repo.get(name);
    const b = stand.get(name);
    if (l === r) {
      if (l !== undefined) ergebnis.set(name, l);
    } else if (l === b) {
      if (r !== undefined) ergebnis.set(name, r);
    } else if (r === b) {
      if (l !== undefined) ergebnis.set(name, l);
    } else if (name === INDEX && l !== undefined && r !== undefined) {
      ergebnis.set(name, vereineIndex(l, r));
    } else if (b === undefined && (l === undefined || r === undefined)) {
      // Ohne Stand ist "fehlt auf einer Seite" kein Loeschwunsch.
      ergebnis.set(name, l ?? r);
    } else {
      konflikte.push(name);
    }
  }

  if (konflikte.length > 0) {
    console.error(`${richtung}: abgebrochen, nichts geschrieben.`);
    console.error('Auf beiden Seiten seit dem letzten Abgleich geaendert:');
    for (const name of konflikte) console.error(`  ${name}`);
    console.error(`Von Hand angleichen (Repo: ${IM_REPO}, lokal: ${IN_CLAUDE}), dann erneut.`);
    process.exit(1);
  }

  const zaehler = { repo: 0, lokal: 0 };
  for (const [seite, ordner, vorher] of [
    ['repo', IM_REPO, repo],
    ['lokal', IN_CLAUDE, lokal],
  ]) {
    mkdirSync(ordner, { recursive: true });
    for (const [name, inhalt] of ergebnis) {
      if (vorher.get(name) === inhalt) continue;
      writeFileSync(join(ordner, name), inhalt, 'utf8');
      zaehler[seite]++;
    }
    for (const name of vorher.keys()) {
      if (ergebnis.has(name)) continue;
      rmSync(join(ordner, name));
      zaehler[seite]++;
    }
  }

  writeFileSync(STAND, JSON.stringify(Object.fromEntries(ergebnis), null, 2), 'utf8');

  if (zaehler.repo + zaehler.lokal === 0) {
    console.log(`${richtung}: unveraendert (${ergebnis.size} Dateien).`);
  } else {
    console.log(
      `${richtung}: ${zaehler.repo} Aenderung(en) im Repo, ${zaehler.lokal} in ~/.claude ` +
        `(${ergebnis.size} Dateien gesamt).`,
    );
  }
}

/** Meldet Abweichungen, ohne etwas zu schreiben. */
function pruefe() {
  const repo = lies(IM_REPO);
  const claude = lies(IN_CLAUDE);

  const namen = new Set([...repo.keys(), ...claude.keys()]);
  const abweichungen = [];

  for (const name of [...namen].sort()) {
    const a = repo.get(name);
    const b = claude.get(name);
    if (a === b) continue;
    if (a === undefined) abweichungen.push(`  nur in ~/.claude : ${name}`);
    else if (b === undefined) abweichungen.push(`  nur im Repo     : ${name}`);
    else abweichungen.push(`  unterschiedlich : ${name}`);
  }

  if (abweichungen.length === 0) {
    console.log(`Memory ist gleich (${repo.size} Dateien).`);
    return 0;
  }

  console.log('Memory weicht ab:');
  console.log(abweichungen.join('\n'));
  console.log('');
  console.log('  npm run memory:save   uebernimmt den Stand aus ~/.claude ins Repo');
  console.log('  npm run memory:load   uebernimmt den Stand aus dem Repo nach ~/.claude');
  return 1;
}

const modus = process.argv[2];

if (modus === '--check') {
  process.exit(pruefe());
} else if (modus === '--load' || modus === '--save') {
  // Beide Richtungen sind derselbe Abgleich: Er verliert in keiner Richtung
  // etwas, also gibt es keinen Grund mehr, sie zu unterscheiden. Die Namen
  // bleiben, weil /finish, /start und die Doku sie nennen.
  gleicheAb(modus === '--save' ? '~/.claude -> Repo' : 'Repo -> ~/.claude');
} else {
  console.error('Aufruf: sync-memory.mjs --save | --load | --check');
  process.exit(2);
}
