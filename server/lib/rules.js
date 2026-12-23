// Règles métier N23 : formules VIP, commissions de parrainage, retraits.
// Les montants sont en FCFA (XOF), en nombres entiers.

export const CURRENCY = 'XOF';

/** Formules VIP. `commission` = gain du parrain au 1er achat du filleul. */
export const PLANS = {
  week: { id: 'week', title: 'VIP Hebdomadaire', days: 7, amount: 1500, commission: 500 },
  month: { id: 'month', title: 'VIP Mensuel', days: 30, amount: 5000, commission: 1000 },
};

/** Montant minimum d'un retrait. */
export const MIN_WITHDRAWAL = 2000;

/**
 * Pays (zone XOF) et réseaux mobile money acceptés pour les retraits.
 * Codes `method` exacts de la documentation SasPay (page « formats »).
 */
export const PAYOUT_COUNTRIES = {
  BF: { name: 'Burkina Faso', dial: '226', methods: { orange_bf: 'Orange Money', moov_bf: 'Moov Money' } },
  CI: {
    name: "Côte d'Ivoire",
    dial: '225',
    methods: { orange_ci: 'Orange Money', mtn_ci: 'MTN MoMo', moov_ci: 'Moov Money', wave_ci: 'Wave' },
  },
  SN: {
    name: 'Sénégal',
    dial: '221',
    methods: { orange_sn: 'Orange Money', wave_sn: 'Wave', freemoney_sn: 'Free Money', wizall_sn: 'Wizall' },
  },
  ML: { name: 'Mali', dial: '223', methods: { orange_ml: 'Orange Money', moov_ml: 'Moov Money', mobi_cash_ml: 'Mobi Cash' } },
  TG: { name: 'Togo', dial: '228', methods: { moov_tg: 'Moov Money', togocel: 'Togocel Money' } },
  BJ: { name: 'Bénin', dial: '229', methods: { mtn_bj: 'MTN MoMo', moov_bj: 'Moov Money', celtiis_bj: 'Celtiis Cash' } },
};

/** 1500 -> "1500.00" (SasPay exige des montants en chaîne décimale). */
export function toDecimal(amount) {
  if (!Number.isInteger(amount) || amount <= 0) throw new Error(`Montant invalide : ${amount}`);
  return `${amount}.00`;
}

/** Valide une demande de retrait. Renvoie un message d'erreur, ou null. */
export function validateWithdrawal({ amount, country, method, msisdn, fullName }, balance) {
  if (!Number.isInteger(amount)) return 'Montant invalide.';
  if (amount < MIN_WITHDRAWAL) return `Le retrait minimum est de ${MIN_WITHDRAWAL} FCFA.`;
  if (amount > balance) return 'Solde insuffisant.';
  const c = PAYOUT_COUNTRIES[country];
  if (!c) return 'Pays non pris en charge.';
  if (!c.methods[method]) return 'Réseau mobile money non pris en charge pour ce pays.';
  if (typeof msisdn !== 'string' || !/^\d{8,10}$/.test(msisdn)) {
    return 'Numéro invalide : indiquez le numéro local, sans indicatif (8 à 10 chiffres).';
  }
  if (typeof fullName !== 'string' || fullName.trim().length < 3) return 'Indiquez le nom du titulaire du compte.';
  return null;
}

/** Normalise un numéro : garde les chiffres et retire l'indicatif du pays. */
export function normalizeMsisdn(raw, country) {
  let digits = String(raw ?? '').replace(/\D/g, '');
  const dial = PAYOUT_COUNTRIES[country]?.dial;
  if (dial) {
    if (digits.startsWith('00' + dial)) digits = digits.slice(2 + dial.length);
    else if (digits.startsWith(dial) && digits.length > dial.length + 7) digits = digits.slice(dial.length);
  }
  return digits;
}

// Codes de parrainage : 6 caractères, sans 0/O/1/I pour éviter les confusions.
const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

export function randomCode(length, randomInt) {
  let out = '';
  for (let i = 0; i < length; i++) out += CODE_ALPHABET[randomInt(CODE_ALPHABET.length)];
  return out;
}

export function normalizeReferralCode(input) {
  return String(input ?? '').toUpperCase().replace(/[^A-Z0-9]/g, '');
}
