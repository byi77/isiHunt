/**
 * Erzeugt die App-Icons fuer Manifest, iOS-Home-Bildschirm und Favicon.
 *
 * Warum ein eigenes Skript statt fertiger Bilddateien: Das Spiel zeichnet auch
 * seine Spieltexturen prozedural (src/ui/textures.ts). Die Icons folgen
 * derselben Linie - dieselbe kompakte Schiffsform, dieselben Farben, und wer das Motiv
 * aendert, aendert eine Zahl statt fuenf Bilddateien.
 *
 * Warum ein PNG-Encoder von Hand: Icons brauchen echte PNG-Dateien (iOS
 * akzeptiert fuer `apple-touch-icon` kein SVG). Eine Bildbibliothek nur dafuer
 * ins Projekt zu holen, waere fuer vier Dateien unverhaeltnismaessig - PNG mit
 * Filter 0 ist wenig mehr als "zlib ueber die Bildzeilen".
 *
 * Aufruf:  npm run icons
 */

import { deflateSync } from 'node:zlib';
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join, relative, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT_DIR = join(dirname(fileURLToPath(import.meta.url)), '..');
const OUTPUT_DIR = join(ROOT_DIR, 'public');

/** Muss zu Palette.backdrop und Palette.gold in src/ui/theme.ts passen. */
const BACKDROP = [0x0b, 0x10, 0x20];
const GOLD = [0xff, 0xd4, 0x79];
const WHITE = [0xff, 0xff, 0xff];
const ENGINE = [0x55, 0xd9, 0xff];

/**
 * Anteil der Bildbreite, den das Schiff einnimmt.
 *
 * Bewusst klein: Android schneidet "maskable" Icons zu einem Kreis oder
 * Squircle zu und garantiert nur die inneren 80 % der Flaeche. Ein groesserer
 * Schiff verlaere seine Silhouette.
 */
const SHIP_RADIUS_RATIO = 0.3;

const ICONS = [
  { file: 'icon-192.png', size: 192 },
  { file: 'icon-512.png', size: 512 },
  // iOS ignoriert das Manifest und liest apple-touch-icon; 180 px ist die
  // Groesse, die aktuelle iPhones erwarten.
  { file: 'apple-touch-icon.png', size: 180 },
  { file: 'favicon.png', size: 64 },
  // Icon der nativen App (ADR-0015). Ohne Alpha-Kanal: App Store Connect
  // lehnt das 1024er Icon schon wegen eines vorhandenen Alpha-Kanals ab,
  // auch wenn jeder Bildpunkt deckend ist.
  {
    file: join(ROOT_DIR, 'ios/App/App/Assets.xcassets/AppIcon.appiconset/AppIcon-512@2x.png'),
    size: 1024,
    opaque: true,
  },
  // Dasselbe Motiv fuer die Swift-App (ADR-0043). Eigene Datei statt eines
  // Verweises auf den Capacitor-Katalog: Die Swift-App soll ohne den
  // Capacitor-Ordner bauen, und TestFlight prueft dieselbe Alpha-Regel.
  {
    file: join(
      ROOT_DIR,
      'native/IsiHunt/IsiHunt/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png',
    ),
    size: 1024,
    opaque: true,
  },
];

// Startbild der nativen App. Das Capacitor-Template liefert dort sein eigenes
// Logo; eine Flaeche in BACKDROP geht nahtlos in den ersten Phaser-Frame ueber.
const SPLASH_DIR = join(ROOT_DIR, 'ios/App/App/Assets.xcassets/Splash.imageset');
const SPLASH_SIZE = 2732;
const SPLASHES = ['splash-2732x2732.png', 'splash-2732x2732-1.png', 'splash-2732x2732-2.png'];

// --- PNG-Kodierung ----------------------------------------------------------

const CRC_TABLE = (() => {
  const table = new Int32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    table[n] = c;
  }
  return table;
})();

function crc32(buffer) {
  let c = -1;
  for (const byte of buffer) c = CRC_TABLE[(c ^ byte) & 0xff] ^ (c >>> 8);
  return (c ^ -1) >>> 0;
}

function chunk(type, data) {
  const length = Buffer.alloc(4);
  length.writeUInt32BE(data.length, 0);

  const typeBuffer = Buffer.from(type, 'ascii');
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(Buffer.concat([typeBuffer, data])), 0);

  return Buffer.concat([length, typeBuffer, data, crc]);
}

function encodePng(size, pixels, opaque = false) {
  const header = Buffer.alloc(13);
  header.writeUInt32BE(size, 0);
  header.writeUInt32BE(size, 4);
  header[8] = 8; // 8 Bit je Kanal
  header[9] = opaque ? 2 : 6; // RGB oder RGBA
  header[10] = 0; // Deflate
  header[11] = 0; // Standardfilter
  header[12] = 0; // kein Interlacing

  // Jede Bildzeile bekommt ein fuehrendes Filter-Byte. Filter 0 = "keiner":
  // kostet etwas Kompression, spart die gesamte Filterlogik.
  const channels = opaque ? 3 : 4;
  const stride = size * channels;
  const raw = Buffer.alloc((stride + 1) * size);
  for (let y = 0; y < size; y++) {
    const target = y * (stride + 1);
    raw[target] = 0;
    for (let x = 0; x < size; x++) {
      for (let c = 0; c < channels; c++) {
        raw[target + 1 + x * channels + c] = pixels[(y * size + x) * 4 + c];
      }
    }
  }

  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk('IHDR', header),
    chunk('IDAT', deflateSync(raw, { level: 9 })),
    chunk('IEND', Buffer.alloc(0)),
  ]);
}

// --- Zeichnen ---------------------------------------------------------------

/** Normierte Punktliste fuer das kompakte, nach oben fliegende Schiff. */
function shipPolygon(center, radius, points) {
  return points.map(([x, y]) => [center + x * radius, center + y * radius]);
}

function isInside(polygon, x, y) {
  let inside = false;
  for (let i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
    const [xi, yi] = polygon[i];
    const [xj, yj] = polygon[j];
    if (yi > y !== yj > y && x < ((xj - xi) * (y - yi)) / (yj - yi) + xi) inside = !inside;
  }
  return inside;
}

function mix(a, b, t) {
  return [
    Math.round(a[0] + (b[0] - a[0]) * t),
    Math.round(a[1] + (b[1] - a[1]) * t),
    Math.round(a[2] + (b[2] - a[2]) * t),
  ];
}

function drawIcon(size, opaque) {
  const pixels = new Uint8Array(size * size * 4);
  const center = size / 2;
  const radius = size * SHIP_RADIUS_RATIO;
  const hull = shipPolygon(center, radius, [
    [0, -1],
    [0.3, -0.2],
    [0.27, 0.52],
    [0.1, 0.38],
    [0, 0.88],
    [-0.1, 0.38],
    [-0.27, 0.52],
    [-0.3, -0.2],
  ]);
  const cockpit = shipPolygon(center, radius, [
    [0, -0.62],
    [0.12, -0.24],
    [0, 0.12],
    [-0.12, -0.24],
  ]);
  const exhaust = shipPolygon(center, radius, [
    [-0.08, 0.42],
    [0.08, 0.42],
    [0, 1.1],
  ]);

  // Kantenglaettung durch Ueberabtastung: 3x3 Proben je Bildpunkt. Ohne das
  // saehen die Zacken bei 64 px wie eine Treppe aus.
  const samples = 3;
  const step = 1 / (samples + 1);

  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      let r = 0;
      let g = 0;
      let b = 0;

      for (let sy = 1; sy <= samples; sy++) {
        for (let sx = 1; sx <= samples; sx++) {
          const px = x + sx * step;
          const py = y + sy * step;
          const distance = Math.hypot(px - center, py - center) / center;

          // Grundflaeche mit weichem Lichtschein zur Mitte hin.
          const glow = Math.max(0, 1 - distance) ** 2;
          let color = mix(BACKDROP, GOLD, glow * 0.22);

          if (isInside(exhaust, px, py)) {
            color = mix(ENGINE, WHITE, 0.35);
          } else if (isInside(cockpit, px, py)) {
            color = mix(GOLD, WHITE, 0.45);
          } else if (isInside(hull, px, py)) {
            color = GOLD;
          }

          r += color[0];
          g += color[1];
          b += color[2];
        }
      }

      const count = samples * samples;
      const offset = (y * size + x) * 4;
      pixels[offset] = Math.round(r / count);
      pixels[offset + 1] = Math.round(g / count);
      pixels[offset + 2] = Math.round(b / count);
      // Durchgehend deckend: iOS legt hinter transparente Icons Schwarz.
      pixels[offset + 3] = 255;
    }
  }

  return encodePng(size, pixels, opaque);
}

// --- Ausfuehrung ------------------------------------------------------------

mkdirSync(OUTPUT_DIR, { recursive: true });

for (const icon of ICONS) {
  const png = drawIcon(icon.size, icon.opaque === true);
  const target = resolve(OUTPUT_DIR, icon.file);
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, png);
  console.log(
    `${relative(ROOT_DIR, target).padEnd(22)} ${icon.size}x${icon.size}  ${png.length} Bytes`,
  );
}

const splashPixels = new Uint8Array(SPLASH_SIZE * SPLASH_SIZE * 4);
for (let i = 0; i < splashPixels.length; i += 4) splashPixels.set([...BACKDROP, 255], i);
const splash = encodePng(SPLASH_SIZE, splashPixels, true);
for (const file of SPLASHES) {
  const target = join(SPLASH_DIR, file);
  writeFileSync(target, splash);
  console.log(
    `${relative(ROOT_DIR, target).padEnd(22)} ${SPLASH_SIZE}x${SPLASH_SIZE}  ${splash.length} Bytes`,
  );
}
