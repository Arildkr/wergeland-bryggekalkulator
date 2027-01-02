# Versjonslogg — Wergeland bryggekalkulator

## 1.2.0 — Ett brygg gjennom hele appen

- Lag et brygg, så henter vann, humle, gjær og karbonering tallene derfra.
  Kalkulatorene virker fortsatt uten brygg
- Humlen fra brygget kommer rett inn i timeren, også det som skal i whirlpool
- Gjæringslogg: målinger av SG og temperatur med kurve, og beskjed når SG har
  stått stille i to dager
- Sikkerhetskopi: lagre bryggloggen til en fil og hent den inn igjen
- Norske ord i stedet for engelske, også i kalender og klokke
- Nødhjelp: målt og ønsket OG var merket «FG»

---

## 1.1.4 — Varsellinje og Home Assistant

- Varsellinje med nedtelling og klokkeslett for tilsetningene mens timeren går
- Eget ikon for varslene i statuslinjen
- Home Assistant: hendelser sendes også når skjermen er av
- Home Assistant: kobler til igjen av seg selv, og med en gang appen åpnes
- Home Assistant: hendelser under et kort brudd sendes når kontakten er tilbake
- Home Assistant: æ, ø og å kommer riktig fram

---

## 1.1.3 — Forbedringer

- IBU: spør nå etter volum etter kok, OG og fordampning, og regner selv ut
  styrken under kokingen. Før ble IBU for lav hvis man oppga volumet før kok
- BU:GU regnes fra OG, ikke fra SG før kok
- Vannjustering: foreslår ikke lenger natron i lyse øl, der det hever pH i mesken
- Vannjustering: kan starte fra springvann. Verdiene huskes til neste gang
- Vannjustering: gips gir ikke lenger mer sulfat enn stilen skal ha
  (pilsner fikk nesten tre ganger for mye)
- Trykk på et tall for å skrive det inn, med komma eller punktum

---

## 1.1.2 — Feilretting

### Kalkulatorer
- IBU: bitterhet fra kokehumle viste 100 ganger for lave verdier
- Strikevann: brukte konstanten for quart/pund og ga flere grader for kaldt vann
- Hydrometer: temperaturkorreksjonen regnet Celsius som Fahrenheit
- Batcher som versjon 1.0.0 lagret med feil OG fra refraktometer, rettes automatisk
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

---

## 1.1.1 (2026-03-31) — Feilrettinger

### Feilrettinger
- Whirlpool IBU: eksponentiell Arrhenius-kinetikk (Malowicki & Shellhammer) erstatter lineær modell — 85°C gir nå ~15% av kokeeffekt i stedet for 50%
- Refraktometer i SG-modus: SG-verdier konverteres nå korrekt til Brix internt før Terrill-korreksjon
- Refraktometer: enhetsbytte (SG/°Plato) trigget ikke lenger feil konvertering av verdiene

---

## 1.1.0 (2026-03-31) — Nye kalkulatorer og forbedringer

### Nye kalkulatorer
- **IBU-kalkulator** — Tinseth-formel, BU:GU-ratio, visuell bitterhetsskala og stilreferanse
- **Whirlpool / Hop Stand IBU** — temperaturjustert isomerisering (71–99 °C) som del av IBU-kalkulatoren
- **Karbonering** — trykk-karbonering (PSI/BAR) med temperatur og tid, sukkerpriming per batch og flaske
- **Gjær-pitch rate** — nødvendige gjærceller for ale, lager og kveik; antall tørrgjær- og flytende gjærpakker
- **Vannjustering** — stilbasert saltoppskrift (gips, CaCl₂, bittersalt, NaHCO₃) med ioneprofil og SO₄:Cl-balanse

### Forbedringer — kalkulatorer
- Vannkalkulator: kokefordampning, kornabsorpsjon (justerbar 0,5–1,2 L/kg), trub-tap og temperaturkrymping (4%) inkludert i pre-boil volum
- Sukkerkalkulator: korrigerte utbyttefaktorer (sukrose 61 %, dextrose 56 %)
- Alle volumfelter: maks 200 liter, presets 20/25/30/40/50/65/100 L
- Maltmengde: maks 60 kg, presets opp til 25 kg

### Forbedringer — ABV-kalkulator
- Refraktometer fungerer nå korrekt i SG-modus — skriv inn SG direkte fra refraktometeret
- Terrill-korreksjon brukes riktig uansett valgt enhet

### Forbedringer — timer
- Koketid: fritt valg mellom forhåndsvalg (30–90 min) og egendefinert tid (1–300 min)
- Whirlpool-varighet: tilsvarende egendefinert valg (1–120 min)
- Whirlpool er nå valgfri — toggle i setup-fasen
- Whirlpool-varighet kan settes i setup-fasen (før koking starter)

### Forbedringer — batch-logg
- Ølstil og gjærstamme kan lagres per batch
- Vises i batch-listen og detaljvisning

### MQTT
- Automatisk gjenkobling ved frakobling (10 sekunders forsinkelse)

### Adaptivt ikon
- Runde ikoner støttet på Android 8+ (mipmap-anydpi-v26)

---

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
