// Reference: Muse public catalog 8b0ae6e, reconciled with Ale on 24 Dec.
// Draft commercial contract only. Never authorize a workspace or create a
// charge from client-supplied plan/extension choices. Prices are cents MXN.
export const AREA_IDS = Object.freeze(["small", "exotic", "production"]);
export const OFFER_FIRST_CUSTOMERS = 100;
export const GIB = 1024 ** 3;
export const PLANS = Object.freeze({
  individual: Object.freeze({
    name: "Individual", launch: 5000, regular: 9900,
    areas: 1, patientLimit: 500, storageBytes: GIB, team: false,
  }),
  individual_complete: Object.freeze({
    name: "Individual Completo", launch: 10000, regular: 19900,
    areas: 3, patientLimit: 5000, storageBytes: 2 * GIB, team: false,
  }),
  clinic: Object.freeze({
    name: "Clínica", launch: 30000, regular: 49900,
    areas: 3, patientLimit: 50000, storageBytes: 10 * GIB, team: true,
    // Preserve existing backend clinic quotas; they are not a new public claim.
  }),
});
export const EXTENSIONS = Object.freeze({
  extra_area: Object.freeze({
    plans: Object.freeze(["individual"]), price: 5000, additionalAreas: 1,
    additionalPatients: 0, additionalStorage: 0,
  }),
  storage_1gb: Object.freeze({
    plans: Object.freeze(["individual", "individual_complete"]), price: 3000,
    additionalAreas: 0, additionalPatients: 0, additionalStorage: GIB,
  }),
  individual_plus: Object.freeze({
    plans: Object.freeze(["individual"]), price: null, // pending Ale's bundle price
    additionalAreas: 1, additionalPatients: 0, additionalStorage: GIB,
    includes: Object.freeze(["extra_area", "storage_1gb"]),
  }),
  patients_500: Object.freeze({
    plans: Object.freeze(["individual"]), price: 3000, additionalAreas: 0,
    additionalPatients: 500, additionalStorage: 0,
  }),
});
export function offerPrice(code, period, tier = "regular") {
  const plan = Object.hasOwn(PLANS, code) ? PLANS[code] : null;
  if (!plan || !["monthly", "annual"].includes(period) ||
      !["regular", "launch"].includes(tier)) throw Error("unknown_offer");
  // Use the annual factor of 10 already displayed by the app. The launch tier
  // is reference only; eligibility must be issued atomically by a server.
  return plan[tier] * (period === "annual" ? 10 : 1);
}
export function compatibleWorkspace(planCode, kind) {
  return (kind === "personal" &&
    ["individual", "individual_complete"].includes(planCode)) ||
    (kind === "clinic" && planCode === "clinic");
}
// A synthetic projection for quoting/tests, NOT a grant. Until decisions on
// quantities and bundle pricing are settled, each known extension is one unit.
export function projectOffer(planCode, extensionCodes = [], chosenAreas = []) {
  const plan = Object.hasOwn(PLANS, planCode) ? PLANS[planCode] : null;
  if (!plan || !Array.isArray(extensionCodes) || !Array.isArray(chosenAreas) ||
      new Set(extensionCodes).size !== extensionCodes.length ||
      new Set(chosenAreas).size !== chosenAreas.length) throw Error("invalid_offer");
  // Bundle or individual components, never both for the same allowance.
  if (extensionCodes.includes("individual_plus") &&
      (extensionCodes.includes("extra_area") || extensionCodes.includes("storage_1gb"))) {
    throw Error("overlapping_extension");
  }
  let areas = plan.areas, patientLimit = plan.patientLimit, storageBytes = plan.storageBytes;
  for (const code of extensionCodes) {
    const extension = Object.hasOwn(EXTENSIONS, code) ? EXTENSIONS[code] : null;
    if (!extension || !extension.plans.includes(planCode)) throw Error("incompatible_extension");
    areas += extension.additionalAreas;
    patientLimit += extension.additionalPatients;
    storageBytes += extension.additionalStorage;
  }
  if (areas > AREA_IDS.length || chosenAreas.length > areas ||
      chosenAreas.some((area) => !AREA_IDS.includes(area))) throw Error("practice_limit");
  return {
    maxAreas: areas, patientLimit, storageBytes, team: plan.team,
    areas: areas === AREA_IDS.length ? [...AREA_IDS] : [...chosenAreas],
  };
}
