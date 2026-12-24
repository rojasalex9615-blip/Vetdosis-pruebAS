// Public site token: intentionally visible to browsers, never an API credential.
export const PUBLIC_ANALYTICS_TOKEN = "e492b75b5b0747af93624b18de36761e";
export const PUBLIC_ANALYTICS_ORIGIN = "https://vetdosis-pro.pages.dev";
export const campaignSlugs = Object.freeze([
  'fb-pagina', ...Array.from({length: 6}, (_, i) => `fb-grupo-${String(i + 1).padStart(2, '0')}`),
]);
export const publicAnalyticsPaths = Object.freeze([
  '/', '/en/', '/mapa/', '/en/mapa/', '/herramientas/', '/planes/', '/ayuda/', '/demo/', '/en/features/', '/en/plans/', '/en/help/', '/en/demo/', ...campaignSlugs.map(slug => `/campana/${slug}/`),
]);
const removableAdParameters = new Set([
  'fbclid', 'utm_source', 'utm_medium', 'utm_campaign', 'utm_content', 'utm_term', 'utm_id',
]);

// Do not read or retain parameter values. Strip only known advertising parameters
// on public marketing pages. Unknown parameters and fragments exclude the page.
export function cleanPublicAnalyticsUrl(href, doNotTrack, globalPrivacyControl, expectedOrigin = PUBLIC_ANALYTICS_ORIGIN) {
  const url = new URL(href);
  if (url.origin !== expectedOrigin ||
      !['', '0', null, undefined, 'unspecified'].includes(doNotTrack) ||
      globalPrivacyControl === true || url.hash ||
      !publicAnalyticsPaths.includes(url.pathname) ||
      [...url.searchParams.keys()].some(k => !removableAdParameters.has(k))) return null;
  url.search = '';
  return url.href;
}

export function mayLoadPublicAnalytics(href, doNotTrack, globalPrivacyControl, expectedOrigin = PUBLIC_ANALYTICS_ORIGIN) {
  const url = new URL(href);
  return !url.search && cleanPublicAnalyticsUrl(href, doNotTrack, globalPrivacyControl, expectedOrigin) !== null;
}
