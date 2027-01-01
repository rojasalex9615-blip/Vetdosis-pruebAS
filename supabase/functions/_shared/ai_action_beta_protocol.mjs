// Public action proposals use only a canonical, nonclinical intent.
const intents = Object.freeze({
  patient_intake: "Abrir formulario de alta de paciente.",
  agenda: "Abrir agenda para consulta.",
  book: "Abrir formulario de cita.",
  reference: "Abrir búsqueda por principio activo.",
  brand: "Abrir búsqueda por marca.",
  calculations: "Abrir selector de calculadoras.",
});
export const betaActionKinds = Object.freeze(Object.keys(intents));
export function publicActionEnabled(value) { return value === "true"; }
// Even with kill switch on, QA requests must belong to a single explicitly
// selected synthetic identity and a short, audited window. Public mode is a
// separate deployment decision; unset or misspelled mode fails closed.
export function publicActionAuthorized(mode, actor, qaUid, expiresAt, now=Date.now()) {
  const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
  if (typeof actor !== "string" || !uuid.test(actor)) return false;
  if (mode === "public") return true;
  if (mode !== "qa" || typeof qaUid !== "string" || !uuid.test(qaUid) || actor !== qaUid) return false;
  if (typeof expiresAt !== "string" || !/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{3})?Z$/.test(expiresAt)) return false;
  const expires = Date.parse(expiresAt);
  return Number.isFinite(expires) && expires > now && expires <= now + 2*60*60*1000;
}
export function canonicalIntent(kind) {
  return typeof kind === "string" && Object.hasOwn(intents, kind) ? intents[kind] : null;
}
export function validActionRequest(input) {
  if (!input || typeof input !== "object" || Array.isArray(input)) return false;
  const fields = ["chat", "connection", "model", "operation"];
  const allowed = ["action", ...fields, "message", "personal", "team", "consent", "action_kind"];
  const intent = canonicalIntent(input.action_kind);
  return intent !== null && input.message === intent && input.action === "send" &&
    input.consent === true && input.personal === false && input.team === false &&
    Object.keys(input).length === allowed.length &&
    Object.keys(input).every(k => allowed.includes(k)) &&
    fields.every(k => typeof input[k] === "string" && k in input && input[k].length > 0 && input[k].length <= 150);
}
export function actionMessages(_policy, _noDosePolicy, input) {
  if (!validActionRequest(input)) throw new Error("invalid_action_request");
  return [
    {role:"system",content:"Propón únicamente abrir la vista indicada para revisión humana. Nunca ejecutas un acto, generas un registro, receta, dosis ni dato clínico. Responde exclusivamente JSON exacto {\"version\":1,\"action\":\""+input.action_kind+"\"} si corresponde, o rechaza."},
    {role:"user",content:canonicalIntent(input.action_kind)},
  ];
}
export function parseProposedAction(output, expected) {
  if (canonicalIntent(expected) === null || typeof output !== "string" || output.length > 200) return null;
  try {
    const v = JSON.parse(output);
    if (v && !Array.isArray(v) && Object.keys(v).length === 2 && v.version === 1 && v.action === expected) return expected;
  } catch {}
  return null;
}
export function proposalBody(proposed) {
  return canonicalIntent(proposed) !== null
    ? "El modelo propone abrir la vista solicitada para revisión. No se guardó ningún cambio."
    : "No hubo una propuesta válida. Puedes abrir la vista localmente.";
}
