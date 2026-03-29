// ABV Kalkulator
let ogDigits = [1, 0, 5, 0]; // Startverdi for OG: 1.050
let fgDigits = [1, 0, 1, 0]; // Startverdi for FG: 1.010

document.addEventListener("DOMContentLoaded", () => {
  for (let i = 0; i < 4; i++) {
    document.getElementById(`og-digit-${i + 1}`).innerText = ogDigits[i];
    document.getElementById(`fg-digit-${i + 1}`).innerText = fgDigits[i];
  }
});

function adjustOGDigit(index, amount) {
  ogDigits[index] += amount;
  if (ogDigits[index] < 0) ogDigits[index] = 9;
  if (ogDigits[index] > 9) ogDigits[index] = 0;
  document.getElementById(`og-digit-${index + 1}`).innerText = ogDigits[index];
}

function adjustFGDigit(index, amount) {
  fgDigits[index] += amount;
  if (fgDigits[index] < 0) fgDigits[index] = 9;
  if (fgDigits[index] > 9) fgDigits[index] = 0;
  document.getElementById(`fg-digit-${index + 1}`).innerText = fgDigits[index];
}

function calculateABV() {
  const og = parseFloat(`1.${ogDigits[1]}${ogDigits[2]}${ogDigits[3]}`);
  const fg = parseFloat(`1.${fgDigits[1]}${fgDigits[2]}${fgDigits[3]}`);

  if (isNaN(og) || isNaN(fg)) {
    document.getElementById('abv-result').innerText = "Vennligst fyll inn gyldige verdier.";
    return;
  }

  // Mer nøyaktig formel for ABV
  const abv = ((76.08 * (og - fg)) / (1.775 - og)) * (fg / 0.794);
  document.getElementById('abv-result').innerText = `Alkoholprosent (ABV): ${abv.toFixed(2)}%`;
}

// ABV-økning ved tilsatt sukker (med valg for sukrose eller dextrose)
function calculateABVIncrease() {
  const batchSize = parseFloat(document.getElementById('batch-size').value);
  const sugarAmount = parseFloat(document.getElementById('sugar-amount').value);
  const sugarType = document.getElementById('sugar-type').value;

  if (isNaN(batchSize) || isNaN(sugarAmount)) {
    document.getElementById('sugar-result').innerText = "Vennligst fyll inn gyldige verdier.";
    return;
  }

  // Utbyttefaktor basert på sukkertype
  const yieldFactor = sugarType === 'dextrose' ? 0.51 : 0.46;

  // Beregn ABV-økning
  const ethanolGrams = sugarAmount * yieldFactor; // Etanol produsert i gram
  const ethanolVolume = ethanolGrams / 0.789; // Volum etanol i ml
  const abvIncrease = ((ethanolVolume / (batchSize * 1000)) * 100).toFixed(2); // ABV-økning i %

  document.getElementById('sugar-result').innerText = `ABV-økning: ${abvIncrease}%`;
}

// ABV-økning ved tilsatt sprit
function calculateSpiritABV() {
  const spiritAmount = parseFloat(document.getElementById('spirit-amount').value);
  const spiritABV = parseFloat(document.getElementById('spirit-abv').value);
  const batchSize = parseFloat(document.getElementById('batch-size-spirit').value);

  if (isNaN(spiritAmount) || isNaN(spiritABV) || isNaN(batchSize)) {
    document.getElementById('spirit-result').innerText = "Vennligst fyll inn gyldige verdier.";
    return;
  }

  const abvIncrease = ((spiritAmount * spiritABV) / batchSize).toFixed(2);
  document.getElementById('spirit-result').innerText = `ABV-økning: ${abvIncrease}%`;
}

// Meskevann og skyllevann Kalkulator
function calculateMashWater() {
  const maltAmount = parseFloat(document.getElementById('malt-amount').value);
  const batchSize = parseFloat(document.getElementById('batch-size-mash').value);

  if (isNaN(maltAmount) || isNaN(batchSize)) {
    document.getElementById('mash-result').innerText = "Vennligst fyll inn gyldige verdier.";
    return;
  }

  const mashWater = (maltAmount * 2.5).toFixed(1);
  const spargeWater = (batchSize - mashWater).toFixed(1);
  document.getElementById('mash-result').innerText = `Meskevann: ${mashWater} liter, Skyllevann: ${spargeWater} liter`;
}

// Registrer service worker
if ('serviceWorker' in navigator) {
  navigator.serviceWorker.register('/service-worker.js')
    .then((registration) => {
      console.log('Service Worker registrert:', registration);
    })
    .catch((error) => {
      console.log('Service Worker-registrering feilet:', error);
    });
}