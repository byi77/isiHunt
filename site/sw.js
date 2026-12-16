/*
 * Abschalt-Service-Worker (ADR-0050, Schritt 7 des Web-Rueckbaus).
 *
 * Die Web-Version hat sich als Offline-App-Shell installiert und lieferte
 * Spielseite und Bundle cache-first aus. Ohne diesen Ersatz liefe ein einmal
 * installiertes Spiel auf dem Geraet weiter - gegen einen Server, der ab jetzt
 * nicht mehr abwaertskompatibel bleiben muss.
 *
 * Der Browser prueft `sw.js` bei jedem Seitenaufruf auf Aenderungen (die alte
 * Registrierung nutzt `updateViaCache: 'none'`). Diese Fassung loescht alle
 * Caches, meldet sich ab und laedt offene Fenster neu - danach kommt die
 * Hinweisseite direkt vom Server.
 */

self.addEventListener('install', () => {
  self.skipWaiting();
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    (async () => {
      const keys = await caches.keys();
      await Promise.all(keys.map((key) => caches.delete(key)));
      await self.registration.unregister();
      const fenster = await self.clients.matchAll({ type: 'window' });
      for (const client of fenster) client.navigate(client.url);
    })(),
  );
});
