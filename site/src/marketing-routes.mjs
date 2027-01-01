// Public, static routes. Do not add to the RUM allowlist without its privacy tests.
export const marketingRoutes = Object.freeze({
  home: {es:'/',en:'/en/'}, map:{es:'/mapa/',en:'/en/mapa/'},
  features:{es:'/herramientas/',en:'/en/features/'},
  plans:{es:'/planes/',en:'/en/plans/'},
  help:{es:'/ayuda/',en:'/en/help/'},
  downloads:{es:'/descargas/',en:'/en/downloads/'}, demo:{es:'/demo/',en:'/en/demo/'}, community:{es:'/comunidad/',en:'/en/community/'}, 'community-moderation':{es:'/comunidad/moderacion/',en:'/en/community/moderation/'}, journal:{es:'/revista/',en:'/en/journal/'}, 'journal-editor':{es:'/revista/editorial/',en:'/en/journal/editorial/'}
});
export function marketingPath(page, lang) {
  return (marketingRoutes[page] ?? marketingRoutes.home)[lang === 'en' ? 'en' : 'es'];
}
