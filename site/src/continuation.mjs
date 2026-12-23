// Static public pages describe next steps, never authenticate or activate plans.
export const continuationStates = ['registration', 'interest', 'review', 'cancelled'];
const spanish = {registration:'registro', interest:'solicitud', review:'suscripcion', cancelled:'cancelada'};
export function continuationPath(state, lang = 'es') {
  if (!continuationStates.includes(state)) throw new Error('Unknown continuation');
  return lang === 'en' ? '/en/welcome/' + state + '/' : '/bienvenida/' + spanish[state] + '/';
}
export function legacyCheckoutPath(search, lang = 'es') {
  const params = new URLSearchParams(search);
  const values = params.getAll('subscription');
  // Legacy links have exactly this marker. Never move arbitrary query or hashes.
  if (values.length !== 1 || [...params.keys()].some(key => key !== 'subscription')) return null;
  return ['review', 'cancelled'].includes(values[0]) ? continuationPath(values[0], lang) : null;
}
