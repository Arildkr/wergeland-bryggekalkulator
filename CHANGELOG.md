# Versjonslogg — Wergeland bryggekalkulator

## 1.0.1 — Feilretting

### Kalkulatorer
- IBU: viste 100 ganger for lave verdier
- Strikevann: brukte konstanten for quart/pund og ga flere grader for kaldt vann
- Hydrometer: temperaturkorreksjonen regnet Celsius som Fahrenheit
- Refraktometer: OG ble feil i resultat og batch-logg når SG var valgt.
  Batcher som alt er lagret med feil OG, rettes automatisk
- Refraktometer: bytte mellom SG og °Plato ødela verdiene
- Kalorier: bruker nå reell ekstrakt (var rundt 13 % for lavt)
- Sprit: tar hensyn til ølets styrke og at spriten øker volumet
- Nullstill flytter nå også hjulene i ABV-kalkulatoren

### Bryggedagstimer
- Går etter klokka, og stemmer også når skjermen har vært av
- Varsler planlegges i Android og kommer selv om appen er lukket
- Bryggedagen huskes hvis appen lukkes
- «Humle (60 min)» varsles med 60 minutter igjen også ved lengre kok
- Egne tilsetninger beholdes når koketiden endres
- Spør før en pågående timer nullstilles

### Annet
- Home Assistant (MQTT) manglet nettilgang i utgitt versjon
- Én uleselig batch tar ikke lenger med seg hele loggen
- Appen heter nå «Bryggekalkulator» på hjemskjermen

## 1.0.0 (2026-03-29) — Første utgivelse

### Kalkulatorer
- ABV-kalkulator med OG/FG via trommelhjul (ingen tastatur nødvendig)
- Støtte for SG og °Plato — byttes globalt
- Refraktometerstøtte med Terrill-korrigering av FG
- Viser tilsynelatende og reell gjæringsgrad, Plato-ekstrakt
- Kalorikalkulator per porsjon (100 ml / 0,33 / 0,44 / 0,5 L)
- Meskevannskalkulator med justerbar ratio (2,0–4,0 L/kg)
- Sukkertilsetning — alkohol fra sukrose eller dextrose
- Spritfortynning — beregn ABV fra ren sprit i batchvolum

### Nødhjelp
- Vørterjustering: beregn DME eller sukker for å nå ønsket OG
- Strikevanntemperatur: riktig innmeskingstemperatur basert på ratio og korntemp
- Hydrometertempkorreksjon: korrigerer SG-avlesning ved varm vørter (ASBC-polynom)

### Enhetskonverterer
- Volum: liter ↔ gallon (US)
- Vekt: kg ↔ lbs og g ↔ oz
- Temperatur: °C ↔ °F
- Sammenleggbare referansetabeller for vanlige mengder

### Bryggedagstimer
- Konfigurerbart koketid (30–120 min)
- Automatiske humletilsetninger ved 60, 15 og 5 min
- Tilpassbare hendelsesnavn (trykk for å endre)
- Whirlpool-fase etter kok — manuell start, separat nedtelling
- Lokal varsel (push-notifikasjon) ved hver hendelse
- MQTT-integrasjon mot Home Assistant

### Batch-logg
- Lagre OG, FG og ABV direkte fra ABV-kalkulatoren
- Automatisk batchnummer med valgfri startnummer
- Rediger navn og notater, sveip for å slette

### Generelt
- Mørkt ambertema tilpasset bryggingsmiljø
- Trommelhjul-input — ingen tastatur nødvendig noe sted
- Trykk-presets for vanlige mengder på alle stepper-felter
