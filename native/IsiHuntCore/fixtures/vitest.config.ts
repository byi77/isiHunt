/**
 * Eigene Vitest-Konfiguration nur fuer die Swift-Referenzdaten (ADR-0043).
 *
 * Getrennt von `vitest.config.ts`, damit `npm run test` den Generator nie
 * mitfaehrt: Er schreibt Dateien unter `native/` und ist kein Regressionstest
 * des Web-Spiels. Alias `@` und `define` kommen wie dort aus der Vite-Config.
 *
 * Aufruf aus dem Repo-Wurzelverzeichnis:
 *   npx vitest run --config native/IsiHuntCore/fixtures/vitest.config.ts
 */

import { fileURLToPath, URL } from 'node:url';
import { defineConfig, mergeConfig } from 'vitest/config';

import viteConfig from '../../../vite.config';

export default mergeConfig(
  viteConfig,
  defineConfig({
    root: fileURLToPath(new URL('../../../', import.meta.url)),
    test: {
      // `jsdom` wie im Repo: `createDefaultSave` stammt aus SaveSystem, das
      // `window.localStorage` erwartet.
      environment: 'jsdom',
      include: ['native/IsiHuntCore/fixtures/**/*.fixtures.ts'],
    },
  }),
);
