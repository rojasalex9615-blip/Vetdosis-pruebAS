// Public Cloudflare Web Analytics site token from the site's dashboard snippet.
// This token is intended for public HTML; it is not an API credential.
export const PUBLIC_ANALYTICS_TOKEN = "e492b75b5b0747af93624b18de36761e";
export function mayLoadPublicAnalytics(href, doNotTrack, globalPrivacyControl) {
  const url = new URL(href);
  return url.origin === 'https://vetdosis-pro.pages.dev' &&
    ['', '0', null, undefined, 'unspecified'].includes(doNotTrack) &&
    globalPrivacyControl !== true &&
    !url.search && !url.hash &&
    ['/', '/en/', '/mapa/', '/en/mapa/'].includes(url.pathname);
}
