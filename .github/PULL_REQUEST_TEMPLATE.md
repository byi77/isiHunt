## Was aendert sich?

<!-- Ein bis drei Saetze. Was kann man danach, was vorher nicht ging? -->

## Warum?

<!-- Verweis auf Issue, Roadmap-Punkt oder Designentscheidung. -->

## Wie getestet?

- [ ] Auf einem echten iPhone gespielt (Modell: ______)
- [ ] `npm run verify:native` (swift test) gruen
- [ ] App-Build in Xcode ohne Warnungen

## Checkliste

- [ ] `npm run verify` ohne Fehler
- [ ] Neue Zahlen stehen in `native/IsiHuntCore/Sources/IsiHuntCore/Config/` bzw. `balance-data.json`, nicht im Spielcode
- [ ] Bewegung rechnet mit `delta`
- [ ] Betroffene Dokumentation im selben Commit aktualisiert
- [ ] `CHANGELOG.md` ergaenzt (bei nutzbaren Aenderungen)

<!-- Details zu allen Punkten: docs/CODE_STYLE.md -->
