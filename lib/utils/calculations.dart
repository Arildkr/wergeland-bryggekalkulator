import 'dart:math';

/// Konverterer specific gravity (SG) til Plato
double sgToPlato(double sg) {
  return 135.997 * sg * sg * sg -
      630.272 * sg * sg +
      1111.14 * sg -
      616.868;
}

/// Konverterer Plato til specific gravity (SG)
double platoToSG(double plato) {
  return 1 + (plato / (258.6 - (plato / 258.2 * 227.1)));
}

/// Beregner ABV fra OG og FG (SG-verdier).
/// Bruker Hall/Daniels nøyaktig formel.
double calculateABV(double ogSG, double fgSG) {
  if (ogSG <= fgSG || ogSG <= 1.0) return 0.0;
  return ((76.08 * (ogSG - fgSG)) / (1.775 - ogSG)) * (fgSG / 0.794);
}

/// Tilsynelatende gjæringsgrad (apparent attenuation) i prosent
double apparentAttenuation(double ogSG, double fgSG) {
  if (ogSG <= 1.0 || ogSG <= fgSG) return 0.0;
  return ((ogSG - fgSG) / (ogSG - 1.0)) * 100;
}

/// Reell gjæringsgrad (real attenuation) i prosent
double realAttenuation(double ogSG, double fgSG) {
  final ogPlato = sgToPlato(ogSG);
  final fgPlato = sgToPlato(fgSG);
  if (ogPlato <= 0) return 0.0;
  final realExtract = 0.1808 * ogPlato + 0.8192 * fgPlato;
  return ((ogPlato - realExtract) / ogPlato) * 100;
}

/// Kalorier (kcal) per 100 ml etter ASBC-metoden.
/// Bruker reell ekstrakt: tilsynelatende FG er for lav fordi alkohol er
/// lettere enn vann.
double caloriesPer100ml(double ogSG, double fgSG) {
  final abw = calculateABV(ogSG, fgSG) * 0.794 / fgSG;
  final realExtract = 0.1808 * sgToPlato(ogSG) + 0.8192 * sgToPlato(fgSG);
  final extractCal = max(0.0, 4.0 * (realExtract - 0.1));
  return (6.9 * abw + extractCal) * fgSG;
}

/// ABV-økning ved tilsatt sukker.
/// Yield = ml etanol per gram sukker, basert på Gay-Lussac og tetthet 0.789 g/ml.
/// Sukrose (C12H22O11): 0.608 ml/g (51.1% masseutbytte / 0.789)
/// Dextrose monohydrat (C6H12O6·H2O): 0.560 ml/g (lavere pga. 9% kristallvann)
double abvFromSugar({
  required String sugarType,
  required double batchLiters,
  required double sugarGrams,
}) {
  if (batchLiters <= 0 || sugarGrams <= 0) return 0.0;
  final yieldFactor = sugarType == 'dextrose' ? 0.560 : 0.608;
  final ethanolMl = sugarGrams * yieldFactor;
  return (ethanolMl / (batchLiters * 1000)) * 100;
}

/// Alkoholprosent etter at sprit er blandet i ølet.
/// Tar hensyn til at spriten også øker volumet. batchLiters = før tilsetning.
double abvAfterSpirit({
  required double beerAbvPercent,
  required double spiritLiters,
  required double spiritAbvPercent,
  required double batchLiters,
}) {
  if (batchLiters <= 0 || spiritLiters <= 0) return beerAbvPercent;
  return (batchLiters * beerAbvPercent + spiritLiters * spiritAbvPercent) /
      (batchLiters + spiritLiters);
}

/// Meskevann i liter
double mashWater(double maltKg, {double ratio = 2.5}) {
  return maltKg * ratio;
}

/// Skyllevann i liter.
/// batchLiters = ønsket volum i gjæringstank (etter kok og kjøling).
/// evaporationLiters = fordampning under kok.
/// trubLoss = tap til humlerester og proteinutfelling i bunnen av kjelen.
/// Krymping (~4%) ved kjøling er allerede innbakt i preBoilTarget.
double spargeWater(
  double batchLiters,
  double maltKg, {
  double ratio = 2.5,
  double absorptionPerKg = 0.8,
  double evaporationLiters = 0.0,
  double trubLoss = 1.5,
}) {
  final mash = mashWater(maltKg, ratio: ratio);
  final absorption = maltKg * absorptionPerKg;
  // Pre-boil volum (varm vørter i kjelen): kompenserer for 4% krymping + trub-tap
  final preBoilTarget = (batchLiters + trubLoss) * 1.04 + evaporationLiters;
  final sparge = preBoilTarget - mash + absorption;
  return sparge < 0 ? 0.0 : sparge;
}

/// Totalt vannbehov i liter
double totalWater(
  double batchLiters,
  double maltKg, {
  double ratio = 2.5,
  double absorptionPerKg = 0.8,
  double evaporationLiters = 0.0,
  double trubLoss = 1.5,
}) {
  return mashWater(maltKg, ratio: ratio) +
      spargeWater(batchLiters, maltKg,
          ratio: ratio,
          absorptionPerKg: absorptionPerKg,
          evaporationLiters: evaporationLiters,
          trubLoss: trubLoss);
}

// ─── Refraktometer ───────────────────────────────────────────────────────────

/// Konverterer refraktometer-avlesning (Brix) til OG (SG).
/// Brix ≈ Plato for praktiske formål.
double brixToSG(double brix) => platoToSG(brix);

/// Korrigerer refraktometer FG-avlesning (Brix) for alkohol.
/// Bruker Sean Terrills formel — standard i hjemmebrygging.
/// Krever OG i Brix og FG-avlesning i Brix.
double refractometerFGtoSG(double ogBrix, double fgBrix) {
  return 1.0000
      - 0.0044993 * ogBrix
      + 0.011774 * fgBrix
      + 0.00027581 * ogBrix * ogBrix
      - 0.0012717 * fgBrix * fgBrix
      - 0.0000072800 * ogBrix * ogBrix * ogBrix
      + 0.000063293 * fgBrix * fgBrix * fgBrix;
}

// ─── Hydrometer-temperaturkorreksjon ─────────────────────────────────────────

/// Korrigerer hydrometer-avlesning for temperatur.
/// Hydrometre er kalibrert for 20 °C.
/// Returnerer korrigert SG.
double hydrometerTempCorrection(double measuredSG, double tempC) {
  return measuredSG *
      _hydrometerFactor(tempC) /
      _hydrometerFactor(hydrometerCalibrationC);
}

const double hydrometerCalibrationC = 20.0;

/// Standard korreksjonspolynom. Koeffisientene gjelder grader Fahrenheit.
double _hydrometerFactor(double tempC) {
  final f = celsiusToFahrenheit(tempC);
  return 1.00130346
      - 0.000134722124 * f
      + 0.00000204052596 * f * f
      - 0.00000000232820948 * f * f * f;
}

// ─── Strike water ─────────────────────────────────────────────────────────────

/// Beregner nødvendig strikevanntemperatur (°C).
/// r = vann/malt-ratio (L/kg), T_mash = ønsket mesketemperatur,
/// T_grain = kornets temperatur (romtemperatur).
double strikeWaterTemp({
  required double ratio,
  required double targetMashTemp,
  required double grainTemp,
}) {
  // 0,41 gjelder L/kg. (0,2 er konstanten for quart/pund.)
  return (0.41 / ratio) * (targetMashTemp - grainTemp) + targetMashTemp;
}

// ─── Vørter-justering ─────────────────────────────────────────────────────────

/// Beregner gram DME (spraymalt) som trengs for å nå mål-OG.
/// Ignorerer volumendring fra DME (liten effekt).
/// DME: ~383 gravity units per kg per liter.
double dmeNeededGrams({
  required double currentOG,
  required double targetOG,
  required double volumeLiters,
}) {
  if (targetOG <= currentOG) return 0.0;
  final deficitGU = (targetOG - currentOG) * 1000 * volumeLiters;
  return deficitGU / 0.383;
}

/// Beregner gram sukker (sukrose) som trengs for å nå mål-OG.
double sugarNeededGrams({
  required double currentOG,
  required double targetOG,
  required double volumeLiters,
}) {
  if (targetOG <= currentOG) return 0.0;
  final deficitGU = (targetOG - currentOG) * 1000 * volumeLiters;
  return deficitGU / 0.385;
}

// ─── IBU (Tinseth) ────────────────────────────────────────────────────────────

/// Utnyttelsesgrad for humle etter Tinseth-formelen.
/// wortSG = pre-boil SG, timeMins = tid i kok (minutter).
double hopUtilization(double wortSG, double timeMins) {
  final bigness = 1.65 * pow(0.000125, wortSG - 1);
  final boilFactor = (1 - exp(-0.04 * timeMins)) / 4.15;
  return bigness * boilFactor;
}

/// IBU-bidrag fra én humletilsetning.
/// grams = humlevekt (g), aa = alfasyre (0–100), timeMins = tid i kok,
/// wortSG = snittet under koking ([averageBoilSG]),
/// volumeLiters = volumet etter kok.
double ibuContribution({
  required double grams,
  required double aa,
  required double timeMins,
  required double wortSG,
  required double volumeLiters,
}) {
  if (grams <= 0 || aa <= 0 || volumeLiters <= 0) return 0.0;
  final u = hopUtilization(wortSG, timeMins);
  // gram * 1000 = mg, og IBU = mg isomerisert alfasyre per liter
  return (aa / 100) * u * grams * 1000 / volumeLiters;
}

/// Snittet av SG ved kokestart og kokeslutt, som Tinseth-formelen skal ha.
/// Ekstrakten er den samme hele veien, så SG før kok følger av fordampningen.
double averageBoilSG({
  required double ogSG,
  required double postBoilLiters,
  required double evaporationLiters,
}) {
  if (postBoilLiters <= 0) return ogSG;
  final preBoil =
      (ogSG - 1) * postBoilLiters / (postBoilLiters + evaporationLiters);
  return 1 + (preBoil + (ogSG - 1)) / 2;
}

// ─── Karbonering ─────────────────────────────────────────────────────────────

/// Resterende CO2 fra gjæring basert på gjæringstemperatur.
/// Returnerer CO2 i volumes. Bruker Fahrenheit-basert polynom.
double residualCO2(double tempC) {
  final f = tempC * 9 / 5 + 32;
  return 3.0378 - 0.050062 * f + 0.00026555 * f * f;
}

/// Beregner nødvendig trykk (PSI) for likevektskarbonering (set & forget).
/// tempC = kjøleskapstemperatur, volumes = ønsket CO2-mengde.
double forcedCarbPSI(double tempC, double volumes) {
  final f = tempC * 9 / 5 + 32;
  return -16.6999
      - 0.0101059 * f
      + 0.00116512 * f * f
      + 0.173354 * f * volumes
      + 4.24267 * volumes
      - 0.0684226 * volumes * volumes;
}

double forcedCarbBar(double tempC, double volumes) =>
    forcedCarbPSI(tempC, volumes) * 0.0689476;

/// Justert trykk (PSI) for kortere karboneringstid.
/// Eksponentielt fall: minimalt ekstra trykk fra 10–14 dager,
/// stiger bratt under 5 dager (burst-karbonering).
double timedCarbPSI(double tempC, double volumes, int days) {
  final eqPSI = forcedCarbPSI(tempC, volumes).clamp(0.0, 99.0);
  // extra = 25 * e^(-0.45 * days): ≈0 PSI ved 10–14 dager, ~16 PSI ved 1 dag
  final extra = 25.0 * exp(-0.45 * days);
  return (eqPSI + extra).clamp(0.0, 45.0);
}

double timedCarbBar(double tempC, double volumes, int days) =>
    timedCarbPSI(tempC, volumes, days) * 0.0689476;

/// Gram sukrose (vanlig sukker) for primingkarbonering.
double primingSucroseGrams({
  required double targetVolumes,
  required double fermentTempC,
  required double batchLiters,
}) {
  final needed = (targetVolumes - residualCO2(fermentTempC)).clamp(0.0, 10.0);
  return needed * batchLiters * 4.0;
}

/// Gram dextrose (druesukker/corn sugar) for primingkarbonering.
double primingDextroseGrams({
  required double targetVolumes,
  required double fermentTempC,
  required double batchLiters,
}) {
  final needed = (targetVolumes - residualCO2(fermentTempC)).clamp(0.0, 10.0);
  return needed * batchLiters * 4.5;
}

// ─── Pitch rate ──────────────────────────────────────────────────────────────

/// Nødvendige gjærceller i milliarder (B).
/// pitchRate: 0.75 M/mL/°P for ale, 1.5 for lager, 0.35 for kveik
double pitchCellsBillions(double ogSG, double volumeL,
    {double pitchRate = 0.75}) {
  final plato = sgToPlato(ogSG);
  if (plato <= 0 || volumeL <= 0) return 0;
  return plato * volumeL * 1000 * pitchRate / 1000;
}

// ─── Whirlpool / Hop Stand IBU ────────────────────────────────────────────────

/// Temperatur-faktor for isomerisering under whirlpool (0–1).
/// Basert på Malowicki & Shellhammer (2006) — eksponentiell Arrhenius-kinetikk.
/// Raten faller eksponentielt, ikke lineært: 85°C ≈ 15%, 90°C ≈ 30%, 95°C ≈ 55%.
/// Under 71°C: ingen praktisk isomerisering.
double whirlpoolTempFactor(double tempC) {
  if (tempC >= 99) return 1.0;
  if (tempC < 71) return 0.0;
  return exp(0.12 * (tempC - 99)).clamp(0.0, 1.0);
}

/// IBU-bidrag fra whirlpool/hop stand (Tinseth med temperaturjustert effektiv tid).
double whirlpoolIbu({
  required double grams,
  required double aa,
  required double wortSG,
  required double volumeLiters,
  required double tempC,
  required double standMinutes,
}) {
  if (grams <= 0 || aa <= 0 || volumeLiters <= 0) return 0.0;
  final effectiveMins = standMinutes * whirlpoolTempFactor(tempC);
  if (effectiveMins < 1) return 0.0;
  final util = hopUtilization(wortSG, effectiveMins);
  return (aa / 100.0 * util * grams * 1000) / volumeLiters;
}

// ─── Vannjustering / saltprofil ───────────────────────────────────────────────

class WaterProfile {
  final double ca;   // kalsium mg/L
  final double mg;   // magnesium mg/L
  final double na;   // natrium mg/L
  final double cl;   // klorid mg/L
  final double so4;  // sulfat mg/L
  final double hco3; // bikarbonat mg/L

  const WaterProfile(
      {this.ca = 0,
      this.mg = 0,
      this.na = 0,
      this.cl = 0,
      this.so4 = 0,
      this.hco3 = 0});
}

/// Saltmengder (gram) som løfter [source] mot [target].
/// Cl dekkes av CaCl2, resten av Ca av gips og resten av SO4 av bittersalt.
/// Natron hever pH i mesken og brukes bare når [useBicarbonate] er satt.
({double gypsumG, double cacl2G, double mgso4G, double nahco3G}) saltRecipe({
  required double volumeL,
  required WaterProfile target,
  WaterProfile source = const WaterProfile(),
  bool useBicarbonate = false,
}) {
  double missing(double want, double have) => max(0.0, want - have);
  // rund til nærmeste 0.5g
  double round(double g) => (g * 2).round() / 2.0;

  final cacl2 = missing(target.cl, source.cl) * volumeL / 482.3;
  final ca = source.ca + cacl2 * 272.6 / volumeL;
  // Gips stopper ved sulfatmålet, selv om det da blir litt lite kalsium
  final gypsum = min(missing(target.ca, ca) * volumeL / 232.8,
      missing(target.so4, source.so4) * volumeL / 558.0);
  final so4 = source.so4 + gypsum * 558.0 / volumeL;
  // Begrens bittersalt slik at Mg ikke overstiger 20 ppm
  final mgso4 = min(missing(target.so4, so4) * volumeL / 389.8,
      missing(20, source.mg) * volumeL / 98.6);
  final nahco3 = useBicarbonate
      ? missing(target.hco3, source.hco3) * volumeL / 726.3
      : 0.0;
  return (
    gypsumG: round(gypsum),
    cacl2G: round(cacl2),
    mgso4G: round(mgso4),
    nahco3G: round(nahco3),
  );
}

/// Beregner ioneprofil fra saltmengder (gram) og volum (liter),
/// lagt til det som alt er i vannet ([source]).
/// Salter i hydratisert form (kjøpeform).
/// CaSO4·2H2O (gips), CaCl2·2H2O, MgSO4·7H2O (bittersalt), NaHCO3 (natronbikarbonat)
WaterProfile calcWaterProfile({
  required double volumeL,
  double gypsumG = 0,
  double cacl2G = 0,
  double mgso4G = 0,
  double nahco3G = 0,
  WaterProfile source = const WaterProfile(),
}) {
  if (volumeL <= 0) return source;
  return WaterProfile(
    ca: source.ca + (gypsumG * 232.8 + cacl2G * 272.6) / volumeL,
    mg: source.mg + (mgso4G  * 98.6) / volumeL,
    na: source.na + (nahco3G * 273.7) / volumeL,
    cl: source.cl + (cacl2G  * 482.3) / volumeL,
    so4: source.so4 + (gypsumG * 558.0 + mgso4G * 389.8) / volumeL,
    hco3: source.hco3 + (nahco3G * 726.3) / volumeL,
  );
}

// ─── Enhetskonvertering ───────────────────────────────────────────────────────

double litersToGallons(double l) => l * 0.264172;
double gallonsToLiters(double gal) => gal * 3.78541;
double kgToLbs(double kg) => kg * 2.20462;
double lbsToKg(double lbs) => lbs * 0.453592;
double gramsToOz(double g) => g * 0.035274;
double ozToGrams(double oz) => oz * 28.3495;
double celsiusToFahrenheit(double c) => c * 9 / 5 + 32;
double fahrenheitToCelsius(double f) => (f - 32) * 5 / 9;
