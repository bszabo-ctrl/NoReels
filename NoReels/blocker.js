// NoReels: az instagram.com-ot "appszerűvé" teszi és kiszedi belőle a Reelst.
// Minden oldalbetöltéskor lefut (document start). A beállításokat a natív app adja át
// a window.__noReelsConfig-ban, menet közben pedig a window.__noReelsApply(...) hívással.
(() => {
  if (window.__noReels) return;
  window.__noReels = true;

  const cfg = Object.assign({ hideReels: true, hideExplore: true, tab: 'home', username: null }, window.__noReelsConfig || {});
  // A bejegyzések hozzászólás-oldala (/p/…/comments/, /reel/…/comments/).
  const COMMENTS_RE = /^\/(?:[^/]+\/)?(?:p|reel)\/[^/]+\/comments\/?$/;
  const post = (msg) => { try { window.webkit.messageHandlers.noReels.postMessage(msg); } catch (_) {} };
  // A hozzászólás-lap (alulról felúszó natív lap) saját webnézete.
  const SHEET = !!cfg.sheet;
  if (SHEET) document.documentElement.setAttribute('data-nr-sheet', '');

  // /reels/, /reel/ABC/, /felhasznalo/reels/, /felhasznalo/reel/ABC/
  const REELS = /^\/(?:[^/]+\/)?reels?(?:\/|$)/;
  const EXPLORE = /^\/explore\/?$/;
  // Egyetlen Reels (/reel/ABC/ vagy /nev/reel/ABC/): bejegyzésként megnézhető, tovább görgetni nem lehet.
  const SINGLE_REEL = /^\/(?:[A-Za-z0-9._]+\/)?reel\/[^/]+\/?$/;
  // A teljes képernyős Reels-néző egy adott videóval (/reels/ABC/): az első videónál rögzítjük.
  const REEL_VIEWER = /^\/reels\/([^/]+)\/?$/;
  const RESERVED = new Set(['explore', 'direct', 'reels', 'reel', 'accounts', 'p', 'stories', 'about',
    'legal', 'create', 'emails', 'challenge', 'privacy', 'web', 'developer', 'session', 'oauth', 'api',
    'graphql', 'ajax', 'static', 'data', 'directory', 'tv', 'notifications', 'your_activity', 'tags']);

  const pathOf = (url) => { try { return new URL(url, location.href).pathname; } catch (_) { return ''; } };

  // A saját profilod (és a saját Reels-eid) mindig látszanak.
  const isOwn = (path) => !!cfg.username && path.toLowerCase().startsWith('/' + cfg.username.toLowerCase() + '/');
  // Az oldal típusa a fejléc-átrendezéshez: "home" (Főoldal) vagy "profile" (saját profil eleje).
  const pageType = (path) => {
    if (path === '/') return 'home';
    // A saját profil eleje és al-fülei (Reels, Mentett, Megjelölt) ugyanazt a fejlécet kapják.
    if (cfg.username) {
      const own = '/' + cfg.username.toLowerCase() + '/';
      const p = path.toLowerCase();
      if (p === own || /^(?:reels|saved|tagged|reposts)\/?$/.test(p.slice(own.length)) && p.startsWith(own)) return 'profile';
    }
    return '';
  };
  // Valaki más profiljának eleje (/nev/): itt a Reels-csempék látszanak, egyenként megnyithatók.
  const isUserPage = (path) => {
    const m = path.match(/^\/([A-Za-z0-9._]+)\/(?:(?:reels|reposts|tagged)\/?)?$/) || path.match(/^\/([A-Za-z0-9._]+)$/);
    return !!m && !RESERVED.has(m[1].toLowerCase());
  };
  const markOwn = () => {
    const root = document.documentElement;
    root.toggleAttribute('data-noreels-own', isOwn(location.pathname));
    root.toggleAttribute('data-noreels-userpage', isUserPage(location.pathname));
    root.toggleAttribute('data-noreels-single', SINGLE_REEL.test(location.pathname));
    root.toggleAttribute('data-noreels-reelpage', REEL_VIEWER.test(location.pathname));
    const page = pageType(location.pathname);
    if (root.getAttribute('data-noreels-page') !== page) {
      root.setAttribute('data-noreels-page', page);
      // Az app ennek alapján dönti el, hogy a Főoldalon a képernyő tetejéig érjen-e az oldal.
      post({ type: 'page', page });
    }
  };

  // Hova kell átirányítani ezt az útvonalat (vagy null, ha mehet).
  const USER_REELS_TAB = /^\/([A-Za-z0-9._]+)\/reels\/?$/;
  const redirectFor = (path) => {
    if (isOwn(path)) return null;
    if (SINGLE_REEL.test(path) || REEL_VIEWER.test(path)) return null;
    // Valakinek a Reels-füle (a Reelsei rácsban) megnyitható; egyenként nézhetők meg.
    const tab = path.match(USER_REELS_TAB);
    if (tab && !RESERVED.has(tab[1].toLowerCase())) return null;
    if (cfg.hideReels && REELS.test(path)) return '/';
    if (cfg.hideExplore && EXPLORE.test(path)) return '/explore/search/';
    return null;
  };
  const enforce = () => {
    markOwn();
    const to = redirectFor(location.pathname);
    if (to && to !== location.pathname) location.replace(to);
  };
  enforce();

  // ---- Fejlécek átrendezése az Instagram app elrendezésére ----
  // Főoldal:  [+]  [Neked ˅ középen]  [♡]
  // Profil:   [+]  [felhasználónév]   [Threads] [≡]
  const HAMBURGER = "url(\"data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'><path d='M3 6h18M3 12h18M3 18h18' stroke='black' stroke-width='2' stroke-linecap='round'/></svg>\")";
  const HEADER_CSS = `
    html[data-noreels-page="home"] header > div:first-child {
      display: grid !important; grid-template-columns: 48px 1fr 48px; align-items: center;
    }
    html[data-noreels-page="home"] header > div:first-child > h1 { grid-column: 2; grid-row: 1; justify-self: center; width: auto !important; }
    html[data-noreels-page="home"] header > div:first-child > div:last-child { display: contents !important; }
    html[data-noreels-page="home"] header > div:first-child > div:last-child > div:first-child { grid-column: 1; grid-row: 1; justify-self: start; }
    html[data-noreels-page="home"] header > div:first-child > div:last-child > div:last-child { grid-column: 3; grid-row: 1; justify-self: end; }
    /* A Főoldal fejléce mint az appban: lefelé görgetve felcsúszik és eltűnik,
       felfelé görgetve azonnal visszajön (a szülője foglalja a helyét az oldal tetején). */
    /* A Főoldalon az oldal a képernyő legtetejéig ér (az app ott nem takar), és a fejléc maga
       nyúlik a státuszsor mögé: a fejléc és a státuszsor mögötti sáv egyetlen elem, együtt
       csúszik be és ki (nincs két külön csík). */
    html[data-nr-feedsel] [role="dialog"] { opacity: 0 !important; pointer-events: none !important; }
    html[data-noreels-dminbox] button:is([aria-label="Next"], [aria-label="Previous"], [aria-label="Következő"], [aria-label="Előző"]) { display: none !important; }
    /* Több képes bejegyzés: a ‹ › lapozógombok nem kellenek (ujjal lapozható, mint az appban). */
    :is(article, main) div:has(> * > * > ul) > button:is([aria-label="Next"], [aria-label="Go back"], [aria-label="Previous"], [aria-label="Következő"], [aria-label="Vissza"], [aria-label="Előző"]) { display: none !important; }
    [data-noreels-notes] { scrollbar-width: none; }
    [data-noreels-notes]::-webkit-scrollbar { display: none; }
    [data-noreels-reqtitle] { font-size: 17px !important; line-height: 20px !important; white-space: nowrap !important; overflow: visible !important; padding-bottom: 2px !important; }
    [data-nr-status] { font-size: 0 !important; line-height: 0 !important; }
    [data-nr-status]::before { content: attr(data-nr-status); font-size: var(--nr-fs, 14px); line-height: var(--nr-lh, normal); vertical-align: baseline; }
    [data-noreels-sent] { display: block; text-align: right; padding: 2px 16px 0; font-size: 12px; line-height: 16px; color: rgb(168, 168, 168); }
    html[data-noreels-page="home"] header [aria-haspopup="menu"] div:empty { opacity: 0 !important; background: transparent !important; }
    html[data-noreels-page="home"] header [aria-haspopup="menu"]:active,
    html[data-noreels-page="home"] header [aria-haspopup="menu"] *:active { transform: none !important; background-color: transparent !important; }
    html[data-noreels-page="home"] header [aria-haspopup="menu"],
    html[data-noreels-page="home"] header [aria-haspopup="menu"] * { -webkit-tap-highlight-color: transparent !important; }
    html[data-noreels-page="home"] header {
      position: fixed !important; top: 0 !important; left: 0 !important; right: 0 !important;
      padding-top: var(--nr-safe-top, 0px) !important; height: auto !important;
      background-color: rgb(var(--ig-primary-background, 255, 255, 255)) !important;
      transition: transform 0.25s cubic-bezier(0.25, 0.1, 0.25, 1); will-change: transform;
    }
    html[data-noreels-page="home"] header::before { display: none !important; }
    /* A tartalom a magasabb fejléc alatt kezdődik. */
    html[data-noreels-page="home"] nav { padding-top: var(--nr-safe-top, 0px) !important; }
    html[data-noreels-page="home"][data-noreels-hdr="hidden"] header {
      transform: translateY(calc(-100% - 4px)) !important; pointer-events: none !important;
    }

    html[data-noreels-page="profile"] header > div:first-child { display: flex !important; align-items: center; gap: 16px; position: relative; }
    html[data-noreels-page="profile"] header > div:first-child > [data-noreels-create] { order: 0; }
    html[data-noreels-page="profile"] header > div:first-child > h1 {
      position: absolute; left: 50%; transform: translateX(-50%); width: auto !important; max-width: 55%;
    }
    /* Saját profil: a fejléc nem rögzített, görgetéskor elúszik a tartalommal (mint az appban). */
    html[data-noreels-page="profile"] nav header { position: absolute !important; top: 0 !important; left: 0; right: 0; }
    html[data-noreels-page="profile"] header > div:first-child { gap: 4px !important; }
    html[data-noreels-page="profile"] header > div:first-child > div:has(a[href*="threads."]) {
      order: 2; width: 44px !important; flex: 0 0 44px !important; justify-content: center !important; margin-left: auto; margin-right: 4px;
    }
    html[data-noreels-page="profile"] header > div:first-child > div:has(> a[href^="/accounts/settings/"]) {
      order: 3; width: 44px !important; flex: 0 0 44px !important; justify-content: center !important; margin-right: -6px;
    }
    html[data-noreels-page="profile"] header > div:first-child > div > * { margin: 0 !important; }
    html[data-noreels-page="profile"] header > div:first-child > [data-noreels-create] {
      width: 44px !important; height: 44px !important; justify-content: center !important; align-items: center; margin-left: 0;
    }
    html[data-noreels-page="profile"] header > div:first-child > h1,
    html[data-noreels-page="profile"] header > div:first-child > h1 * { font-weight: 700 !important; font-size: 18px !important; }
    html[data-noreels-page="profile"] a[href^="/accounts/settings/"] { color: inherit !important; }
    html[data-noreels-page="profile"] a[href^="/accounts/settings/"] > svg { display: none !important; }
    html[data-noreels-page="profile"] a[href^="/accounts/settings/"]::before {
      content: ""; display: block; width: 24px; height: 24px; background-color: currentColor;
      -webkit-mask: ${HAMBURGER} center / 24px 24px no-repeat; mask: ${HAMBURGER} center / 24px 24px no-repeat;
    }
    [data-noreels-create] {
      display: flex; align-items: center; justify-content: center; width: 24px; height: 24px;
      padding: 0; margin: 0; border: 0; background: none; color: inherit; cursor: pointer;
    }
  `;

  // A profil fejlécébe egy "+" gomb: átvált a Főoldalra és ott megnyitja a posztkészítést.
  const injectProfileCreate = () => {
    if (document.documentElement.getAttribute('data-noreels-page') !== 'profile') return;
    const row = document.querySelector('header > div:first-child');
    if (!row || row.querySelector('[data-noreels-create]')) return;
    const button = document.createElement('button');
    button.setAttribute('data-noreels-create', '');
    button.setAttribute('aria-label', 'Új bejegyzés');
    button.innerHTML = '<svg viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M12 3v18M3 12h18"/></svg>';
    button.addEventListener('click', (e) => { e.preventDefault(); post({ type: 'create' }); });
    row.prepend(button);
  };

  // A Főoldal fejlécének elrejtése lefelé görgetéskor, visszahozása felfelé görgetéskor.
  const setHeaderHidden = (hidden) => {
    const root = document.documentElement;
    if (root.hasAttribute('data-noreels-hdr') === hidden) return;
    if (hidden) root.setAttribute('data-noreels-hdr', 'hidden'); else root.removeAttribute('data-noreels-hdr');
    updateTopBar();
  };
  // ---- A státuszsor mögötti sáv: ha az Instagram rögzített fejléce látszik (pl. a Főoldalon
  // visszagörgetve), az app tömör háttérrel tölti ki fölötte a sávot (a WebKit ide nem rajzol) ----
  let lastTopSolid = null;
  const updateTopBar = () => {
    const root = document.documentElement;
    let solid = false;
    if (!root.hasAttribute('data-noreels-viewer-open') && !root.hasAttribute('data-noreels-compact') &&
        !root.hasAttribute('data-noreels-dmthread')) {
      if (root.getAttribute('data-noreels-page') === 'home') {
        // A Főoldalon a fejléc maga takarja a státuszsor mögötti sávot (lásd fent).
        solid = false;
      } else {
        const h = document.querySelector('nav header') || document.querySelector('header');
        if (h) {
          const cs = getComputedStyle(h);
          const r = h.getBoundingClientRect();
          solid = cs.position === 'fixed' && cs.opacity !== '0' && cs.visibility !== 'hidden' &&
            Math.abs(r.top) <= 1 && r.height > 30;
        }
      }
    }
    if (solid !== lastTopSolid) { lastTopSolid = solid; post({ type: 'topBar', solid }); }
  };

  // ---- Valaki profilja lejjebb görgetve: lebegő "üveg" fejléc (az app rajzolja natívan) ----
  // Amikor a profil fülsora (Bejegyzések · Reels · …) felcsúszik a fejléc alá, az Instagram
  // fehér fejléce eltűnik, a rács a státuszsor mögé is benyúlik, és az app lebegő gombokat mutat:
  // vissza, felhasználónév, Követés, valamint a fülek kapszulákban.
  const FOLLOW_TEXT = /^(Követem|Követed|Követés|Visszakövetés|Kérelmezve|Follow|Following|Follow back|Requested)$/;
  const findFollowButton = () => [...document.querySelectorAll('main button')]
    .find((b) => FOLLOW_TEXT.test((b.innerText || '').trim()));
  let lastProfileHeader = 'null';
  const updateProfileHeader = () => {
    const root = document.documentElement;
    let state = null;
    const m = location.pathname.match(/^\/([A-Za-z0-9._]+)\//);
    if (m && root.hasAttribute('data-noreels-userpage') && !root.hasAttribute('data-noreels-viewer-open')) {
      const user = m[1];
      const list = document.querySelector('main [role="tablist"]');
      const links = list ? [...list.querySelectorAll('a[href]')] : [];
      const prefix = '/' + user + '/';
      const tabs = links.map((a) => {
        const href = a.getAttribute('href') || '';
        if (!href.startsWith(prefix)) return null;
        const rest = href.slice(prefix.length).replace(/\/$/, '');
        const key = rest === '' ? 'posts' : rest;
        if (!['posts', 'reels', 'reposts', 'tagged'].includes(key)) return null;
        return { key, href, active: pathOf(a.href) === location.pathname };
      }).filter(Boolean);
      // Már kis görgetésnél is az app rajzolja a fejlécet (üveg gombok, mögötte elhalványuló tartalom);
      // a fül-kapszulák csak akkor jelennek meg, amikor a profil fülsora felér.
      if (list && tabs.length && window.scrollY > 8) {
        const hdr = document.querySelector('nav header');
        const limit = hdr ? hdr.getBoundingClientRect().bottom : 44;
        const follow = findFollowButton();
        state = {
          username: user,
          follow: follow ? follow.innerText.trim() : null,
          tabs,
          showTabs: list.getBoundingClientRect().bottom <= limit + 1,
          verified: !!document.querySelector('nav header h1[data-noreels-verified]'),
          more: !!document.querySelector('main [data-noreels-moreopt]'),
        };
      }
    }
    if (root.hasAttribute('data-noreels-compact') !== !!state) root.toggleAttribute('data-noreels-compact', !!state);
    const json = JSON.stringify(state);
    if (json !== lastProfileHeader) { lastProfileHeader = json; post({ type: 'profileHeader', state }); }
  };
  // Az app gombjai ezeket hívják.
  window.__noReelsProfile = {
    tab: (href) => {
      const a = [...document.querySelectorAll('main [role="tablist"] a[href]')].find((x) => x.getAttribute('href') === href);
      if (a) a.click();
    },
    follow: () => { const b = findFollowButton(); if (b) b.click(); },
    more: () => { const t = document.querySelector('main [data-noreels-moreopt]'); if (t) t.click(); },
  };

  let lastScrollY = 0;
  let lastScrollDir = null;
  let scrollQueued = false;
  window.addEventListener('scroll', () => {
    if (scrollQueued) return;
    scrollQueued = true;
    requestAnimationFrame(() => {
      scrollQueued = false;
      const y = window.scrollY;
      const dy = y - lastScrollY;
      if (document.documentElement.getAttribute('data-noreels-page') !== 'home' || y < 60) setHeaderHidden(false);
      else if (dy > 6) setHeaderHidden(true);
      else if (dy < -6) setHeaderHidden(false);
      // A görgetés irányának változását jelezzük az appnak (a menüsáv felfelé görgetéskor visszanő).
      const dir = dy > 6 ? 'down' : dy < -6 ? 'up' : null;
      if (dir && dir !== lastScrollDir) { lastScrollDir = dir; post({ type: 'scroll', dir }); }
      lastScrollY = y;
      updateProfileHeader();
      updateTopBar();
    });
  }, { passive: true });

  // ---- Stílusok ----
  const styleText = () => [
    // Az Instagram saját alsó menüsávja (a natív fülsáv helyettesíti) és az "Alkalmazás használata" sávok.
    '[data-noreels-nav], [data-noreels-hidden] { display: none !important; }',
    // Az Instagram betöltőképernyője (logó középen): sosem jelenjen meg, helyette az app háttere látszik.
    '#splash-screen { display: none !important; }',
    'html[data-noreels-notif-seen] [data-noreels-reddot], html[data-noreels-notif-seen] [data-noreels-notif-bubble] { display: none !important; }',
    // Üzenetben kapott Reels nézője: nem görgethető tovább a következő Reelsekre.
    '[data-noreels-viewer] { overflow: hidden !important; overscroll-behavior: none !important; }',
    '[data-noreels-viewer-root] { background-color: rgb(12, 16, 20) !important; }',
    // A néző alatti rész se legyen fehér (a /reels/ABC/ oldalon a néző nem ér le az aljáig).
    // Az Instagram rögzített fejlécének háttere a státuszsor mögé is felnyúlik (egy egységként
    // látszanak); görgetéskor a tartalom csak ott látszik a státuszsor mögött, ahol nincs fejléc.
    'nav header::before { content: ""; position: absolute; left: 0; right: 0; bottom: 100%; height: 140px; background: inherit; pointer-events: none; }',
    '[data-noreels-invisible] { visibility: hidden !important; pointer-events: none !important; }',
    // „Üveg” gombok színe: világosban fehéres, sötétben áttetsző szürke (mint az iOS 26-os appban).
    `:root { --nr-glass-bg: rgba(255, 255, 255, 0.75); --nr-glass-shadow: 0 2px 12px rgba(0, 0, 0, 0.10), inset 0 0 0 0.5px rgba(0, 0, 0, 0.06); }
     @media (prefers-color-scheme: dark) {
       :root { --nr-glass-bg: rgba(120, 120, 128, 0.28); --nr-glass-shadow: 0 2px 12px rgba(0, 0, 0, 0.35), inset 0 0 0 0.5px rgba(255, 255, 255, 0.14); }
     }`,
    '[data-noreels-statnum] { font-weight: 700 !important; font-size: 17px !important; }',
    '[data-noreels-showname] { font-size: 0 !important; }',
    '[data-noreels-showname]::after { content: attr(data-noreels-showname); font-size: 15px; font-weight: 600; }',
    'html[data-noreels-topfocus] [data-noreels-focus-shift] { transform: translateY(var(--nr-focus-shift, 0px)); }',
    `html[data-noreels-dminbox] [data-noreels-dmsearch] { order: 1; }
     html[data-noreels-dminbox] [data-noreels-dmtabs-wrap] { order: 2; }
     html[data-noreels-dminbox] [data-noreels-dmlist] { order: 3; }
     html[data-noreels-dminbox] [data-noreels-dmtabs] {
       border-bottom: 0 !important; gap: 8px; padding: 8px 16px 4px; justify-content: flex-start !important;
       background: transparent !important; height: auto !important;
     }
     html[data-noreels-dminbox] [data-noreels-dmtabs] > * { flex: 0 0 auto !important; width: auto !important; min-width: 0 !important; }
     html[data-noreels-dminbox] [data-noreels-dmtabs] [role="tab"] {
       flex: 0 0 auto !important; width: auto !important; height: 32px !important; padding: 0 14px !important;
       border: 0 !important; border-radius: 10px !important; font-weight: 600 !important;
       background-color: rgb(var(--ig-secondary-background, 239, 239, 239)) !important;
       color: rgb(var(--ig-primary-text, 0, 0, 0)) !important;
     }
     html[data-noreels-dminbox] [data-noreels-dmtabs] [role="tab"][aria-selected="true"] {
       background-color: rgba(74, 93, 249, 0.12) !important; color: rgb(74, 93, 249) !important;
     }
     html[data-noreels-dminbox] [data-noreels-dmtabs] [role="tab"] * { color: inherit !important; }`,
    `html[data-noreels-dmthread] [data-noreels-dmhdr] {
       position: absolute !important; top: 0; left: 0; right: 0; z-index: 20; background: transparent !important;
     }
     html[data-noreels-dmthread] [data-noreels-dmhdr] * { border-bottom-width: 0 !important; background-color: transparent; }
     /* Az üzenetek szövege akkora, mint az Instagram appban (a web 15 px-e helyett). */
     html[data-noreels-dmthread] [role="article"] [role="presentation"] div[dir="auto"] {
       font-size: 17px !important; line-height: 22px !important;
     }
     html[data-noreels-dmthread] [role="article"] [role="presentation"] div[dir="auto"] img {
       width: 19px !important; height: 19px !important;
     }
     html[data-noreels-dmthread] [data-noreels-glass] {
       background-color: var(--nr-glass-bg) !important;
       -webkit-backdrop-filter: blur(18px) saturate(180%); backdrop-filter: blur(18px) saturate(180%);
       box-shadow: var(--nr-glass-shadow);
     }
     html[data-noreels-dmthread] [data-noreels-glass="circle"] {
       width: 44px !important; height: 44px !important; border-radius: 22px !important;
       display: flex !important; align-items: center; justify-content: center;
     }
     /* A profilkép és a név mögött üveg kapszula (a vissza gomb után kezdődik). */
     html[data-noreels-dmthread] [data-noreels-dmtitle] { position: relative; isolation: isolate; gap: 8px; }
     html[data-noreels-dmthread] [data-noreels-dmtitle]::before {
       content: ""; position: absolute; z-index: -1; top: -2px; bottom: -2px; left: 50px; right: -14px; border-radius: 24px;
       background-color: var(--nr-glass-bg);
       -webkit-backdrop-filter: blur(18px) saturate(180%); backdrop-filter: blur(18px) saturate(180%);
       box-shadow: var(--nr-glass-shadow);
     }
     /* ← helyett ‹ (mint az appban). */
     html[data-noreels-dmthread] [data-noreels-dmback] svg { display: none !important; }
     html[data-noreels-dmthread] [data-noreels-dmback]::before {
       content: ""; width: 22px; height: 22px; background-color: rgb(var(--ig-primary-text, 0, 0, 0));
       -webkit-mask: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'%3E%3Cpath d='M15 4l-8 8 8 8' fill='none' stroke='black' stroke-width='2.4' stroke-linecap='round' stroke-linejoin='round'/%3E%3C/svg%3E") center / contain no-repeat;
       mask: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'%3E%3Cpath d='M15 4l-8 8 8 8' fill='none' stroke='black' stroke-width='2.4' stroke-linecap='round' stroke-linejoin='round'/%3E%3C/svg%3E") center / contain no-repeat;
     }`,
    `html[data-noreels-dmrequests] [data-noreels-glass] {
       background-color: var(--nr-glass-bg) !important;
       -webkit-backdrop-filter: blur(18px) saturate(180%); backdrop-filter: blur(18px) saturate(180%);
       box-shadow: var(--nr-glass-shadow);
     }
     html[data-noreels-dmrequests] [data-noreels-glass="circle"] {
       width: 40px !important; height: 40px !important; border-radius: 20px !important; flex: 0 0 40px !important;
       display: flex !important; align-items: center; justify-content: center; margin-right: 10px !important;
       outline: none !important;
     }
     html[data-noreels-dmrequests] [data-noreels-dmback]:focus, html[data-noreels-dmrequests] [data-noreels-dmback]:focus-visible { outline: none !important; }
     html[data-noreels-dmrequests] [data-noreels-dmback] svg { display: none !important; }
     html[data-noreels-dmrequests] [data-noreels-dmback]::before {
       content: ""; width: 22px; height: 22px; background-color: rgb(var(--ig-primary-text, 0, 0, 0));
       -webkit-mask: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'%3E%3Cpath d='M15 4l-8 8 8 8' fill='none' stroke='black' stroke-width='2.4' stroke-linecap='round' stroke-linejoin='round'/%3E%3C/svg%3E") center / contain no-repeat;
       mask: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'%3E%3Cpath d='M15 4l-8 8 8 8' fill='none' stroke='black' stroke-width='2.4' stroke-linecap='round' stroke-linejoin='round'/%3E%3C/svg%3E") center / contain no-repeat;
     }`,
    `html[data-nr-auth] [data-nr-auth-hide], html[data-nr-auth] footer, html[data-nr-auth] [role="contentinfo"] { display: none !important; }
     html[data-nr-auth], html[data-nr-auth] body { background: #0c1014 !important; }
     html[data-nr-auth] [data-nr-auth-bg] { background: transparent !important; }
     html[data-nr-auth] [data-nr-hero] {
       display: flex; flex-direction: column; align-items: center; text-align: center;
       font-family: -apple-system, system-ui, sans-serif; padding: 4px 0 8px;
     }
     html[data-nr-auth] [data-nr-hero] img {
       width: 92px; height: 92px; border-radius: 21px; margin-bottom: 20px;
       box-shadow: 0 12px 32px rgba(0, 0, 0, 0.45), 0 0 0 0.5px rgba(255, 255, 255, 0.12);
     }
     html[data-nr-auth] [data-nr-hero] .nr-t { font-size: 32px; line-height: 38px; font-weight: 700; letter-spacing: -0.5px; color: #f5f5f7; }
     html[data-nr-auth] [data-nr-hero] .nr-s { font-size: 16px; line-height: 21px; margin-top: 6px; color: rgba(235, 235, 245, 0.6); }
     html[data-nr-auth] [data-nr-auth-note] {
       font-family: -apple-system, system-ui, sans-serif; font-size: 12px; line-height: 16px;
       color: rgba(235, 235, 245, 0.45); text-align: center; padding: 8px 12px 4px;
     }
     html[data-nr-auth] [data-nr-auth-field] {
       background: rgba(255, 255, 255, 0.07) !important; border: 0.5px solid rgba(255, 255, 255, 0.1) !important;
       border-radius: 14px !important;
     }
     html[data-nr-auth] [data-nr-auth-field] input { color: #f5f5f7 !important; caret-color: #f5f5f7; }
     html[data-nr-auth] [data-nr-auth-primary] {
       background: #f5f5f7 !important; border: none !important; border-radius: 14px !important;
       min-height: 50px !important; box-sizing: border-box;
     }
     html[data-nr-auth] [data-nr-auth-primary] * { background: transparent !important; color: #000 !important; font-weight: 600 !important; }
     html[data-nr-auth] [data-nr-auth-secondary] {
       background: transparent !important; border: 0.5px solid rgba(255, 255, 255, 0.22) !important; border-radius: 14px !important;
     }
     html[data-nr-auth] [data-nr-auth-secondary] * { background: transparent !important; color: #f5f5f7 !important; border-color: transparent !important; }
     @media (prefers-color-scheme: light) {
       html[data-nr-auth], html[data-nr-auth] body { background: #fff !important; }
       html[data-nr-auth] [data-nr-hero] img { box-shadow: 0 10px 28px rgba(0, 0, 0, 0.18), 0 0 0 0.5px rgba(0, 0, 0, 0.1); }
       html[data-nr-auth] [data-nr-hero] .nr-t { color: #000; }
       html[data-nr-auth] [data-nr-hero] .nr-s { color: rgba(60, 60, 67, 0.6); }
       html[data-nr-auth] [data-nr-auth-note] { color: rgba(60, 60, 67, 0.5); }
       html[data-nr-auth] [data-nr-auth-field] { background: rgba(118, 118, 128, 0.1) !important; border-color: rgba(0, 0, 0, 0.06) !important; }
       html[data-nr-auth] [data-nr-auth-field] input { color: #000 !important; caret-color: #000; }
       html[data-nr-auth] [data-nr-auth-primary] { background: #000 !important; }
       html[data-nr-auth] [data-nr-auth-primary] * { color: #fff !important; }
       html[data-nr-auth] [data-nr-auth-secondary] { border-color: rgba(0, 0, 0, 0.18) !important; }
       html[data-nr-auth] [data-nr-auth-secondary] * { color: #000 !important; }
     }`,
    `html[data-nr-sheet] nav:has([data-noreels-dmback]), html[data-nr-sheet] header:has([data-noreels-dmback]) { display: none !important; }
     html[data-nr-sheet][data-nr-cm] main { height: 100vh !important; max-height: 100vh !important; min-height: 0 !important; overflow: hidden !important; }
     html[data-nr-sheet][data-nr-cm], html[data-nr-sheet][data-nr-cm] body { overflow: hidden !important; }
     html[data-nr-cm] [data-nr-cm-caption] { display: none !important; }
     html[data-nr-cm] main div:has(> a[role="link"]):has(> span + span:last-child) > span:last-child {
       display: block !important; margin-top: 1px; font-size: 14px !important; line-height: 18px !important;
     }
     html[data-nr-cm] main div:has(> a[role="link"]):has(> span + span:last-child) > a[role="link"] span { font-size: 13px !important; }
     html[data-nr-cm] main [role="button"] svg[aria-label="Tetszik"], html[data-nr-cm] main [role="button"] svg[aria-label="Like"],
     html[data-nr-cm] main [role="button"] svg[aria-label="Már nem tetszik"], html[data-nr-cm] main [role="button"] svg[aria-label="Unlike"] {
       width: 14px !important; height: 14px !important;
     }
     html[data-nr-cm] [data-nr-cm-bar] {
       background: rgb(var(--ig-primary-background, 255, 255, 255)) !important;
     }
     html[data-nr-cm] [data-nr-cm-bar] { position: relative !important; }
     html[data-nr-cm] [data-nr-cm-list] { padding-bottom: 48px !important; box-sizing: border-box !important; }
     /* Az emoji-sor a sáv fölött lebeg (nem növeli a sávot, mert a webes elrendezés fix magas). */
     html[data-nr-cm] [data-nr-cm-emoji] {
       position: absolute; left: 0; right: 0; bottom: 100%; display: flex; justify-content: space-between;
       padding: 6px 18px 4px; box-sizing: border-box; background: rgb(var(--ig-primary-background, 255, 255, 255));
       border-top: 0.5px solid rgba(128, 128, 128, 0.3);
     }
     html[data-nr-cm] [data-nr-cm-emoji] button {
       font-size: 25px; line-height: 32px; background: none; border: 0; padding: 0 2px; margin: 0; cursor: pointer;
       -webkit-tap-highlight-color: transparent; transition: transform 0.12s;
     }
     html[data-nr-cm] [data-nr-cm-emoji] button:active { transform: scale(1.25); }
     html[data-nr-cm] [data-nr-cm-form] {
       background: transparent !important; border: 1px solid rgba(128, 128, 128, 0.4) !important; border-radius: 22px !important;
       min-height: 44px !important; box-sizing: border-box !important; padding: 0 14px !important;
       display: flex !important; align-items: center !important;
     }
     html[data-nr-cm] [data-nr-cm-form] textarea { font-size: 15px !important; line-height: 20px !important; }`,
    `html:is([data-nr-ep],[data-nr-cm],[data-nr-notif]) [data-noreels-glass] {
       background-color: var(--nr-glass-bg) !important;
       -webkit-backdrop-filter: blur(18px) saturate(180%); backdrop-filter: blur(18px) saturate(180%);
       box-shadow: var(--nr-glass-shadow);
     }
     html:is([data-nr-ep],[data-nr-cm],[data-nr-notif]) [data-noreels-glass="circle"] {
       width: 40px !important; height: 40px !important; border-radius: 20px !important; flex: 0 0 40px !important;
       display: flex !important; align-items: center; justify-content: center; outline: none !important; padding: 0 !important;
     }
     html:is([data-nr-ep],[data-nr-cm],[data-nr-notif]) [data-noreels-dmback] svg { display: none !important; }
     html:is([data-nr-ep],[data-nr-cm],[data-nr-notif]) [data-noreels-dmback]::before {
       content: ""; width: 22px; height: 22px; background-color: rgb(var(--ig-primary-text, 0, 0, 0));
       -webkit-mask: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'%3E%3Cpath d='M15 4l-8 8 8 8' fill='none' stroke='black' stroke-width='2.4' stroke-linecap='round' stroke-linejoin='round'/%3E%3C/svg%3E") center / contain no-repeat;
       mask: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'%3E%3Cpath d='M15 4l-8 8 8 8' fill='none' stroke='black' stroke-width='2.4' stroke-linecap='round' stroke-linejoin='round'/%3E%3C/svg%3E") center / contain no-repeat;
     }
     html:is([data-nr-ep],[data-nr-cm],[data-nr-notif]) :is(nav, header) h1 { font-size: 17px !important; font-weight: 700 !important; }
     html[data-nr-ep] [data-nr-ep-photo] { background: transparent !important; padding: 4px 0 14px !important; border-radius: 0 !important; }
     html[data-nr-ep] [data-nr-ep-photorow] { display: flex !important; flex-direction: column !important; align-items: center !important; gap: 12px !important; }
     html[data-nr-ep] [data-nr-ep-avatar], html[data-nr-ep] [data-nr-ep-avatar] > button, html[data-nr-ep] [data-nr-ep-avatar] img {
       width: 86px !important; height: 86px !important; border-radius: 50% !important;
     }
     html[data-nr-ep] [data-nr-ep-photorow] { width: 100% !important; }
     html[data-nr-ep] [data-nr-ep-photocol] { align-items: center !important; margin: 0 !important; padding: 0 !important; }
     html[data-nr-ep] [data-nr-ep-change] { color: rgb(112, 128, 255) !important; font-size: 15px !important; font-weight: 600 !important; text-align: center !important; }
     html[data-nr-ep] [data-nr-ep-row] {
       position: relative !important; background: transparent !important; border: 0 !important; border-radius: 0 !important;
       box-shadow: none !important; margin: 0 !important; min-height: 46px !important;
     }
     html[data-nr-ep] [data-nr-ep-row]::after {
       content: ""; position: absolute; left: 95px; right: -12px; bottom: 0; height: 0.5px;
       background: rgba(128, 128, 128, 0.35); pointer-events: none;
     }
     html[data-nr-ep] [data-nr-ep-row="toggle"]::after { left: 4px; }
     html[data-nr-ep] [data-nr-ep-row="field"] { padding: 13px 0 13px 95px !important; }
     html[data-nr-ep] [data-nr-ep-row="field"] input, html[data-nr-ep] [data-nr-ep-row="field"] textarea {
       padding: 0 !important; margin: 0 !important; border: 0 !important; height: auto !important; min-height: 20px !important;
       font-size: 15px !important; line-height: 20px !important; background: transparent !important;
     }
     html[data-nr-ep] [data-nr-ep-row="field"] input:disabled { -webkit-text-fill-color: rgb(var(--ig-primary-text, 0, 0, 0)) !important; opacity: 1 !important; }
     html[data-nr-ep] [data-nr-ep-row="field"] > div, html[data-nr-ep] [data-nr-ep-row="field"] > div > div { padding: 0 !important; margin: 0 !important; }
     html[data-nr-ep] [data-nr-ep-label] {
       position: absolute !important; transform: none !important; width: 86px !important;
       font-size: 15px !important; line-height: 20px !important; color: rgb(var(--ig-primary-text, 0, 0, 0)) !important;
       white-space: nowrap; overflow: hidden; text-overflow: ellipsis; pointer-events: none;
     }
     html[data-nr-ep] [data-nr-ep-row="toggle"] { padding: 10px 0 12px 4px !important; }
     html[data-nr-ep] [data-nr-ep-row="toggle"] > div { padding: 0 !important; }
     html[data-nr-ep] [data-nr-ep-row="toggle"] span { font-size: 13px !important; }
     html[data-nr-ep] [data-nr-ep-row="toggle"] span:first-child { font-size: 15px !important; }
     html[data-nr-ep] [data-nr-ep-row="select"] { padding: 13px 4px 13px 95px !important; display: flex !important; align-items: center; }
     html[data-nr-ep] [data-nr-ep-row="select"]::before {
       content: attr(data-nr-ep-title); position: absolute; left: 4px; top: 13px; font-size: 15px; line-height: 20px;
       color: rgb(var(--ig-primary-text, 0, 0, 0));
     }
     html[data-nr-ep] [data-nr-ep-row="select"] > * { padding: 0 !important; }
     html[data-nr-ep] [data-nr-ep-row="select"] span { font-size: 15px !important; line-height: 20px !important; }
     html[data-nr-ep] [data-nr-ep-row="select"] svg { transform: rotate(-90deg); width: 14px !important; height: 14px !important; opacity: 0.6; }
     html[data-nr-ep] [data-nr-ep-select] { margin-top: 0 !important; }
     html[data-nr-ep] [data-nr-ep-sec] { margin: 0 !important; padding: 0 !important; }
     html[data-nr-ep] [data-nr-ep-row] { height: auto !important; box-sizing: border-box !important; }
     html[data-nr-ep] [data-nr-ep-row="field"] { align-items: flex-start !important; }
     html[data-nr-ep] [data-nr-ep-photorow] > :first-child { width: 86px !important; height: 86px !important; flex: none !important; }
     html[data-nr-ep] [data-nr-ep-row="field"] div, html[data-nr-ep] [data-nr-ep-row="field"] span:not([data-nr-ep-label]) { padding: 0 !important; }
     html[data-nr-ep] [data-nr-ep-row="field"] input, html[data-nr-ep] [data-nr-ep-row="field"] textarea { padding: 0 !important; }
     html[data-nr-ep] [data-nr-ep-submit] {
       background: transparent !important; border: 0 !important; margin: 18px 0 8px !important; padding: 10px !important;
       justify-content: center !important;
     }
     html[data-nr-ep] [data-nr-ep-submit], html[data-nr-ep] [data-nr-ep-submit] * { color: rgb(112, 128, 255) !important; font-size: 15px !important; font-weight: 600 !important; }
     html[data-nr-ep] [data-nr-ep-submit][aria-disabled="true"] { opacity: 0.45 !important; }`,
    `html[data-noreels-userpage] nav header > div:first-child > div:first-child { width: 36px !important; flex: 0 0 36px !important; }
     html[data-noreels-userpage] nav header h1 {
       text-align: left !important; display: flex !important; align-items: center; justify-content: flex-start !important; gap: 4px;
       font-weight: 700 !important; font-size: 18px !important; padding-left: 4px;
     }
     html[data-noreels-userpage] nav header h1 * { font-weight: 700 !important; font-size: 18px !important; }
     html[data-noreels-userpage] nav header h1[data-noreels-verified]::after {
       content: ""; flex: 0 0 auto; width: 15px; height: 15px; background: url("data:image/svg+xml,%3Csvg%20xmlns=%27http://www.w3.org/2000/svg%27%20viewBox=%270%200%2024%2024%27%3E%3Cpath%20fill=%27%230095F6%27%20d=%27M23.10%2012.00%20L22.85%2012.71%20L22.20%2013.34%20L21.39%2013.87%20L20.74%2014.34%20L20.44%2014.86%20L20.52%2015.53%20L20.84%2016.36%20L21.14%2017.27%20L21.16%2018.12%20L20.78%2018.73%20L20.02%2019.03%20L19.07%2019.07%20L18.15%2019.01%20L17.44%2019.09%20L16.99%2019.47%20L16.73%2020.18%20L16.49%2021.10%20L16.12%2021.96%20L15.56%2022.50%20L14.83%2022.58%20L14.03%2022.22%20L13.27%2021.63%20L12.60%2021.11%20L12.00%2020.90%20L11.40%2021.11%20L10.73%2021.63%20L9.97%2022.22%20L9.17%2022.58%20L8.44%2022.50%20L7.88%2021.96%20L7.51%2021.10%20L7.28%2020.18%20L7.01%2019.47%20L6.56%2019.09%20L5.85%2019.01%20L4.93%2019.07%20L3.98%2019.03%20L3.22%2018.73%20L2.84%2018.12%20L2.86%2017.27%20L3.16%2016.36%20L3.48%2015.53%20L3.56%2014.86%20L3.26%2014.34%20L2.61%2013.87%20L1.80%2013.34%20L1.15%2012.71%20L0.90%2012.00%20L1.15%2011.29%20L1.80%2010.66%20L2.61%2010.13%20L3.26%209.66%20L3.56%209.14%20L3.48%208.47%20L3.16%207.64%20L2.86%206.73%20L2.84%205.88%20L3.22%205.27%20L3.98%204.97%20L4.93%204.93%20L5.85%204.99%20L6.56%204.91%20L7.01%204.53%20L7.27%203.82%20L7.51%202.90%20L7.88%202.04%20L8.44%201.50%20L9.17%201.42%20L9.97%201.78%20L10.73%202.37%20L11.40%202.89%20L12.00%203.10%20L12.60%202.89%20L13.27%202.37%20L14.03%201.78%20L14.83%201.42%20L15.56%201.50%20L16.12%202.04%20L16.49%202.90%20L16.73%203.82%20L16.99%204.53%20L17.44%204.91%20L18.15%204.99%20L19.07%204.93%20L20.02%204.97%20L20.78%205.27%20L21.16%205.88%20L21.14%206.72%20L20.84%207.64%20L20.52%208.47%20L20.44%209.14%20L20.74%209.66%20L21.39%2010.13%20L22.20%2010.66%20L22.85%2011.29Z%27/%3E%3Cpath%20d=%27M7.6%2012.3l3%203%205.8-6.2%27%20fill=%27none%27%20stroke=%27white%27%20stroke-width=%272.2%27%20stroke-linecap=%27round%27%20stroke-linejoin=%27round%27/%3E%3C/svg%3E") center / contain no-repeat;
     }
     [data-noreels-more] {
       position: fixed; top: 0; right: 6px; z-index: 30; width: 44px; height: 44px; display: none;
       align-items: center; justify-content: center; padding: 0; border: 0; background: transparent;
       -webkit-tap-highlight-color: transparent;
     }
     [data-noreels-more]::before {
       content: ""; width: 24px; height: 24px; background-color: rgb(var(--ig-primary-text, 0, 0, 0));
       -webkit-mask: url("data:image/svg+xml,%3Csvg xmlns=%27http://www.w3.org/2000/svg%27 viewBox=%270 0 24 24%27%3E%3Ccircle cx=%275%27 cy=%2712%27 r=%271.9%27/%3E%3Ccircle cx=%2712%27 cy=%2712%27 r=%271.9%27/%3E%3Ccircle cx=%2719%27 cy=%2712%27 r=%271.9%27/%3E%3C/svg%3E") center / contain no-repeat; mask: url("data:image/svg+xml,%3Csvg xmlns=%27http://www.w3.org/2000/svg%27 viewBox=%270 0 24 24%27%3E%3Ccircle cx=%275%27 cy=%2712%27 r=%271.9%27/%3E%3Ccircle cx=%2712%27 cy=%2712%27 r=%271.9%27/%3E%3Ccircle cx=%2719%27 cy=%2712%27 r=%271.9%27/%3E%3C/svg%3E") center / contain no-repeat;
     }
     html[data-noreels-userpage]:not([data-noreels-compact]):not([data-noreels-viewer-open]) [data-noreels-more] { display: flex; }`,
    // Lebegő profilfejléc alatt az Instagram saját fehér fejléce nem kell.
    'html[data-noreels-compact] nav header { opacity: 0 !important; pointer-events: none !important; }',
    // A /reels/ABC/ nézője a teljes képernyőt kitölti (az Instagram a saját alsó sávjának hagyna helyet).
    'html[data-noreels-reelpage] [data-noreels-viewer] { top: 0 !important; bottom: 0 !important; height: auto !important; }',
    '[data-noreels-back] { position: fixed; top: calc(var(--nr-safe-top, 0px) + 2px); left: 6px; z-index: 2147483647; width: 44px; height: 44px; display: none; align-items: center; justify-content: center; padding: 0; border: 0; background: transparent; color: #fff; filter: drop-shadow(0 1px 2px rgba(0,0,0,.5)); -webkit-tap-highlight-color: transparent; }',
    'html[data-noreels-viewer-open] [data-noreels-back] { display: flex; }',
    'html[data-noreels-viewer-open], html[data-noreels-viewer-open] body, html[data-noreels-viewer-open] [data-noreels-darkbg] { background-color: rgb(12, 16, 20) !important; }',
    cfg.hideReels ? `
      html:not([data-noreels-own]) a[href^="/reels"]:not([data-noreels-keep]) { display: none !important; }
      /* Valaki profilján a Reels fül gombja látszik, máshol a /nev/reels/ linkek rejtve. */
      html:not([data-noreels-own]):not([data-noreels-userpage]) a[href*="/reels/"]:not([data-noreels-keep]) { display: none !important; }
      /* Valaki profilján a Reels-csempék látszanak (egyenként megnyithatók), máshol rejtve. */
      html:not([data-noreels-own]):not([data-noreels-userpage]):not([data-noreels-single]) a[href*="/reel/"]:not([data-noreels-keep]) { display: none !important; }
      html:not([data-noreels-own]):not([data-noreels-single]) article:has(a[href*="/reel/"]) { display: none !important; }
      /* Rácsokban (Felfedezés) a Reels csempék /p/ linkek "Reels" ikonnal: üres hely marad, nem kattintható. */
      html:not([data-noreels-own]):not([data-noreels-userpage]) :is(a:has(svg[aria-label*="reel" i]), a:has(svg[aria-label="clip" i]), a:has(svg[aria-label="clips" i])) {
        visibility: hidden !important; pointer-events: none !important;
      }` : '',
    // "Megnyitás az appban" bannerek
    'a[href*="itunes.apple.com"], a[href*="apps.apple.com"] { display: none !important; }',
    HEADER_CSS,
  ].join('\n');

  let style;
  let styleCache = '';
  const ensureStyle = () => {
    if (!style) { style = document.createElement('style'); style.id = '__noReelsStyle'; }
    // Csak akkor írjuk újra, ha tényleg változott: az újraírás az egész oldal stílusát újraszámoltatja.
    const text = styleText();
    if (text !== styleCache) { style.textContent = text; styleCache = text; }
    if (!style.isConnected) (document.head || document.documentElement).appendChild(style);
  };
  ensureStyle();

  // ---- Az Instagram alsó menüsávjának megkeresése és elrejtése ----
  const NAV_HINTS = 'a[href^="/direct/inbox"], a[href="/explore/"], a[href^="/reels"], a[href="/"]';
  let navEl = null;
  const markNav = () => {
    if (navEl && navEl.isConnected) return; // már megtaláltuk
    document.querySelectorAll(NAV_HINTS).forEach((a) => {
      let el = a.parentElement;
      for (let i = 0; el && el !== document.body && i < 14; i++, el = el.parentElement) {
        if (el.hasAttribute('data-noreels-nav')) return;
        const pos = getComputedStyle(el).position;
        if (pos === 'fixed' || pos === 'sticky') {
          const r = el.getBoundingClientRect();
          const atBottom = r.bottom >= window.innerHeight - 4 && r.top > window.innerHeight * 0.6;
          if (atBottom && r.height > 0 && r.height < 140) { el.setAttribute('data-noreels-nav', ''); navEl = el; }
          return;
        }
      }
    });
  };

  // ---- A bejelentkezett felhasználó nevének kiderítése (a Profil fülhöz) ----
  let sentUser = null;
  const findUsername = () => {
    for (const nav of document.querySelectorAll('[data-noreels-nav]')) {
      for (const a of nav.querySelectorAll('a[href]')) {
        const m = pathOf(a.href).match(/^\/([A-Za-z0-9._]{1,30})\/$/);
        const img = a.querySelector('img');
        if (m && !RESERVED.has(m[1]) && img) return { name: m[1], avatar: img.currentSrc || img.src };
      }
    }
    return null;
  };

  // ---- "Alkalmazás használata / megnyitása" sávok és felugró ablakok eltüntetése ----
  const APP_TEXT = /^(alkalmazás (megnyitása|használata|letöltése)|(az )?instagram (alkalmazás )?megnyitása|open (the |in )?(instagram )?app|use (the )?app|get (the )?app|switch to (the )?app|app (öffnen|verwenden|herunterladen))$/i;
  const DISMISS_TEXT = /^(most nem|nem most|mégse|bezárás|not now|cancel|close|jetzt nicht|abbrechen|schließen)$/i;
  const checkedButtons = new WeakSet(); // minden gombot csak egyszer vizsgálunk meg
  const hideAppPrompts = () => {
    document.querySelectorAll('a, button, [role="button"]').forEach((el) => {
      if (checkedButtons.has(el)) return;
      checkedButtons.add(el);
      const text = (el.textContent || '').trim();
      if (!text || text.length > 40 || !APP_TEXT.test(text)) return;

      // Felugró ablak: a "Most nem" gombbal zárjuk be, hogy az oldal ne maradjon letiltva.
      const dialog = el.closest('[role="dialog"]');
      if (dialog) {
        const dismiss = [...dialog.querySelectorAll('button, [role="button"]')].find((b) =>
          DISMISS_TEXT.test((b.textContent || '').trim()) || DISMISS_TEXT.test(b.getAttribute('aria-label') || '') ||
          DISMISS_TEXT.test(b.querySelector('svg[aria-label]')?.getAttribute('aria-label') || ''));
        if (dismiss) { dismiss.click(); return; }
      }

      // Alsó/felső sáv: a teljes rögzített sávot rejtjük el (az üzenetíró mezőt soha).
      let target = el;
      for (let c = el.parentElement, i = 0; c && c !== document.body && i < 8; c = c.parentElement, i++) {
        if (getComputedStyle(c).position === 'fixed') {
          const r = c.getBoundingClientRect();
          const hasInput = c.querySelector('textarea, input, [contenteditable="true"], [role="textbox"]');
          if (r.height < 120 && !hasInput) target = c;
          break;
        }
      }
      target.setAttribute('data-noreels-hidden', '');
    });
  };

  // ---- A feedben a nem-poszt elemek videóval (pl. "Emeld ki ezt a Reels-videót" ajánló) ----
  const hideFeedVideoCards = () => {
    if (!cfg.hideReels || isOwn(location.pathname)) return;
    const lists = new Set();
    document.querySelectorAll('article').forEach((a) => { if (a.parentElement) lists.add(a.parentElement); });
    lists.forEach((list) => {
      if (list.querySelectorAll(':scope > article').length < 2) return; // csak a feed listája
      for (const child of list.children) {
        if (child.tagName !== 'ARTICLE' && !child.hasAttribute('data-noreels-hidden') && child.querySelector('video')) {
          child.setAttribute('data-noreels-hidden', '');
        }
      }
    });
  };

  // ---- Az értesítés-buborék (piros ♥ szám) csúcsa pontosan a szív közepére mutasson ----
  const alignNotificationBubble = () => {
    if (document.documentElement.getAttribute('data-noreels-page') !== 'home') return;
    const heart = document.querySelector('header a[href="/notifications/"]');
    if (!heart) return;
    const hr = heart.getBoundingClientRect();
    if (!hr.width) return;
    const heartCenter = hr.left + hr.width / 2;
    document.querySelectorAll('div[style*="position: fixed"][style*="translate("]').forEach((bubble) => {
      if (bubble.closest('header') || bubble.offsetWidth > 220 || bubble.offsetHeight > 90) return;
      // A csúcs: kis, abszolút pozíciójú (elforgatott, kivágott) elem a buborékban.
      const arrow = [...bubble.querySelectorAll('*')].find((el) =>
        getComputedStyle(el).position === 'absolute' &&
        el.offsetWidth >= 6 && el.offsetWidth <= 24 && el.offsetHeight >= 6 && el.offsetHeight <= 24);
      if (!arrow) return;
      // A csúcs közepe a buborék bal szélétől (elrendezési koordinátákban, animációtól függetlenül).
      let x = arrow.offsetWidth / 2;
      for (let el = arrow; el && el !== bubble; el = el.offsetParent) x += el.offsetLeft;
      const currentShift = parseFloat(bubble.style.marginLeft) || 0;
      const baseLeft = bubble.getBoundingClientRect().left - currentShift;
      const shift = Math.round((heartCenter - (baseLeft + x)) * 2) / 2;
      if (Math.abs(shift - currentShift) >= 0.5) bubble.style.marginLeft = shift + 'px';
    });
  };

  // ---- Értesítések: ha megnézted őket, a szív jelzése (pötty, számláló buborék) tűnjön el ----
  // Az Instagram szerverén ilyenkor már látottak, de a megnyitott oldal régi állapota tovább mutatná.
  // Az app minden fülön jelzi a megnézést; ha később új értesítés jön (más számok), újra látszik.
  const isRedBadge = (el) => {
    const m = getComputedStyle(el).backgroundColor.match(/rgba?\((\d+), (\d+), (\d+)/);
    return !!m && +m[1] > 200 && +m[2] < 110 && +m[3] < 130 && el.offsetWidth > 0 && el.offsetWidth <= 24;
  };
  const notificationBubbles = () => [...document.querySelectorAll('div[style*="position: fixed"][style*="translate("]')]
    .filter((b) => !b.closest('header') && b.offsetWidth > 0 && b.offsetWidth <= 220 && b.offsetHeight <= 90);
  let seenBubbleText = null;
  const markNotificationBadges = () => {
    const root = document.documentElement;
    document.querySelectorAll('a[href="/notifications/"] *').forEach((el) => {
      if (!el.hasAttribute('data-noreels-reddot') && isRedBadge(el)) el.setAttribute('data-noreels-reddot', '');
    });
    const bubbles = notificationBubbles();
    bubbles.forEach((b) => { if (!b.hasAttribute('data-noreels-notif-bubble')) b.setAttribute('data-noreels-notif-bubble', ''); });
    if (!root.hasAttribute('data-noreels-notif-seen')) return;
    const text = bubbles.map((b) => b.innerText.replace(/\s+/g, ' ').trim()).filter(Boolean).join('|');
    if (!text) return;
    if (seenBubbleText === null) seenBubbleText = text; // a régi (már látott) számok
    else if (text !== seenBubbleText) { root.removeAttribute('data-noreels-notif-seen'); seenBubbleText = null; }
  };
  window.__noReelsNotificationsSeen = () => {
    seenBubbleText = null;
    document.documentElement.setAttribute('data-noreels-notif-seen', '');
    markNotificationBadges();
  };
  let reportedNotifications = false;
  const reportNotificationsVisit = () => {
    const onPage = location.pathname.startsWith('/notifications');
    if (onPage && !reportedNotifications) post({ type: 'notificationsSeen' });
    reportedNotifications = onPage;
  };

  // ---- A feltöltő neve/profilképe (pl. a Reels-nézőben) a profiljára vigyen, ne legyen elrejtve ----
  // Ezek a linkek a feltöltő Reels-fülére mutatnak (/nev/reels/); a profiljára írjuk át őket.
  const keepCreatorLinks = () => {
    document.querySelectorAll('a[href$="/reels/"]:not([data-noreels-keep])').forEach((a) => {
      const m = (a.getAttribute('href') || '').match(USER_REELS_TAB);
      if (!m || RESERVED.has(m[1])) return;
      const isCreator = a.querySelector('img') || (a.textContent || '').trim() === m[1];
      if (!isCreator) return;
      a.setAttribute('data-noreels-keep', '');
      a.setAttribute('href', '/' + m[1] + '/');
    });
  };

  // Amíg a Reels-néző nyitva van, a menüsáv alatti sáv is sötét legyen (ne látsszon fehér csík).
  const markViewerOpen = () => {
    const viewer = document.querySelector('[data-noreels-viewer]');
    const open = !!viewer && viewer.getBoundingClientRect().height > 0;
    const root = document.documentElement;
    if (root.hasAttribute('data-noreels-viewer-open') !== open) {
      root.toggleAttribute('data-noreels-viewer-open', open);
      // A menüsáv alatti rész már az oldalon kívül esik: a hátterét az app színezi át.
      post({ type: 'viewer', open });
    }
  };

  // ---- Üzenetben kapott Reels: csak az az egy nézhető meg, tovább görgetni nem lehet ----
  // Az Instagram a megosztott Reelst egy függőlegesen lapozható nézőben nyitja meg, ahol az
  // első a kapott videó, utána ajánlott Reelsek jönnek. A nézőt az első videónál rögzítjük.
  const lockedViewers = new WeakSet();
  const lockReelViewers = () => {
    if (!cfg.hideReels) return;
    const videos = document.querySelectorAll('video');
    const viewerPage = REEL_VIEWER.test(location.pathname);
    if (videos.length < 2 && !viewerPage) return;
    videos.forEach((video) => {
      let el = video.parentElement;
      for (let i = 0; el && el !== document.body && i < 14; i++, el = el.parentElement) {
        if (lockedViewers.has(el)) return;
        if (el.scrollHeight <= el.clientHeight + 50) continue;
        const cs = getComputedStyle(el);
        // Az üzenetbeli néző scroll-snapes; a /reels/ABC/ oldalon egy sima görgethető keret.
        if (!cs.scrollSnapType.includes('y') && !(viewerPage && /auto|scroll/.test(cs.overflowY))) continue;
        lockedViewers.add(el);
        el.setAttribute('data-noreels-viewer', '');
        // A néző legkülső rögzített kerete sötét hátteret kap: az iOS a menüsáv mögé ennek
        // a színét terjeszti ki (különben az alatta lévő beszélgetés fehérje látszana).
        let fixedRoot = null;
        for (let p = el; p && p !== document.body; p = p.parentElement) {
          if (getComputedStyle(p).position === 'fixed') fixedRoot = p;
        }
        if (fixedRoot) {
          fixedRoot.setAttribute('data-noreels-viewer-root', '');
          // A néző mögötti fehér keretek (pl. a <main>) is sötétek legyenek, amíg nyitva van.
          for (let p = fixedRoot.parentElement; p && p !== document.body; p = p.parentElement) {
            const bg = getComputedStyle(p).backgroundColor;
            if (bg !== 'rgba(0, 0, 0, 0)' && bg !== 'transparent') p.setAttribute('data-noreels-darkbg', '');
          }
        }
        el.scrollTop = 0;
        el.addEventListener('scroll', () => { if (el.scrollTop !== 0) el.scrollTop = 0; }, { passive: true });
        return;
      }
    });
    // A /reels/ABC/ oldalon a "Neked ⌄" feedváltó gomb sem kell (az a Reels-feedbe vinne).
    // Helyette vissza nyíl kerül a bal felső sarokba, mint az appban.
    if (viewerPage && document.querySelector('[data-noreels-viewer]')) {
      document.querySelectorAll('[role="button"]').forEach((b) => {
        if (b.hasAttribute('data-noreels-hidden') || b.getBoundingClientRect().top > 80) return;
        if (/^(Neked|For you|Követés|Following|Barátok|Friends)/.test(b.textContent.trim())) {
          b.setAttribute('data-noreels-hidden', '');
        }
      });
      if (!document.querySelector('[data-noreels-back]')) {
        const back = document.createElement('button');
        back.setAttribute('data-noreels-back', '');
        back.setAttribute('aria-label', 'Back');
        back.innerHTML = '<svg viewBox="0 0 24 24" width="26" height="26" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M15 4l-8 8 8 8"/></svg>';
        back.addEventListener('click', (e) => {
          e.preventDefault(); e.stopPropagation();
          if (history.length > 1) history.back(); else location.assign('/');
        });
        document.body.appendChild(back);
      }
    }
    // A rögzített nézőkben csak az első videó játszhat.
    document.querySelectorAll('[data-noreels-viewer]').forEach((viewer) => {
      viewer.querySelectorAll('video').forEach((v, index) => {
        if (index > 0 && !v.paused) v.pause();
        if (index > 0) v.preload = 'none';
      });
    });
  };

  // ---- Üzenetek listája az app szerint: nincs vissza nyíl (fő fül), a kereső felül, alatta a
  // szűrők kapszulákban (Primary · General · Kérések) ----
  const styleDMInbox = () => {
    const root = document.documentElement;
    const onInbox = /^\/direct\/inbox\/?$/.test(location.pathname);
    if (root.hasAttribute('data-noreels-dminbox') !== onInbox) root.toggleAttribute('data-noreels-dminbox', onInbox);
    if (!onInbox) return;
    const backIcon = document.querySelector('svg[aria-label="Vissza"], svg[aria-label="Back"]');
    const back = backIcon && backIcon.getBoundingClientRect().top < 50 && backIcon.closest('[role="button"], a');
    if (back && !back.hasAttribute('data-noreels-invisible')) back.setAttribute('data-noreels-invisible', '');
    const tabs = document.querySelector('[role="tablist"]');
    const wrap = tabs && tabs.parentElement;
    const column = wrap && wrap.parentElement;
    if (!column || tabs.hasAttribute('data-noreels-dmtabs')) return;
    tabs.setAttribute('data-noreels-dmtabs', '');
    wrap.setAttribute('data-noreels-dmtabs-wrap', '');
    const kids = [...column.children];
    const search = kids.find((k) => k.querySelector('input'));
    if (search) search.setAttribute('data-noreels-dmsearch', '');
    const after = kids.slice(kids.indexOf(search) + 1);
    after.forEach((k) => k.setAttribute('data-noreels-dmlist', ''));
  };

  // ---- Beszélgetés (DM) az app szerint: lebegő "üveg" fejléc, a menüsáv eltűnik ----
  let lastThreadOpen = null;
  const visibleIcon = (labels) => [...document.querySelectorAll(labels.map((l) => `svg[aria-label="${l}"]`).join(','))]
    .find((svg) => { const r = svg.getBoundingClientRect(); return r.height > 0 && r.top < 60; });
  const styleDMThread = () => {
    const root = document.documentElement;
    const dm = /^\/direct\/t\//.test(location.pathname);
    if (root.hasAttribute('data-noreels-dmthread') !== dm) root.toggleAttribute('data-noreels-dmthread', dm);
    // A hozzászólások oldalán sincs menüsáv (az appban felúszó lap): így az írómező is látszik.
    const open = dm || COMMENTS_RE.test(location.pathname);
    if (open !== lastThreadOpen) { lastThreadOpen = open; post({ type: 'thread', open }); }
    if (!open) return;
    const backIcon = visibleIcon(['Vissza', 'Back']);
    const back = backIcon && backIcon.closest('[role="button"]');
    if (!back || back.hasAttribute('data-noreels-dmback')) return;
    back.setAttribute('data-noreels-dmback', '');
    back.setAttribute('data-noreels-glass', 'circle');
    if (back.parentElement) back.parentElement.setAttribute('data-noreels-dmtitle', '');
    const infoIcon = visibleIcon(['Beszélgetés adatai', 'Conversation information']);
    const info = infoIcon && infoIcon.closest('[role="button"]');
    if (info) info.setAttribute('data-noreels-glass', 'circle');
    // A fejléc teljes sávja: az a szülő, amelynek a szülője a teljes magasságú beszélgetés-oszlop.
    for (let el = back; el && el !== document.body; el = el.parentElement) {
      const parent = el.parentElement;
      if (parent && parent.getBoundingClientRect().height > 400 && el.getBoundingClientRect().height < 100) {
        el.setAttribute('data-noreels-dmhdr', '');
        break;
      }
    }
  };

  // ---- Profil fejrésze az app szerint: a megjelenített név a számok fölött (a felhasználónév
  // helyén), a kép alatti névsor nélkül; a számok félkövérek ----
  const styleProfileHeader = () => {
    const root = document.documentElement;
    const onProfile = root.getAttribute('data-noreels-page') === 'profile' || root.hasAttribute('data-noreels-userpage');
    if (!onProfile) return;
    const followers = document.querySelector('main a[href$="/followers/"], main a[href$="/following/"]');
    if (!followers) return;
    // A három szám (bejegyzés · követő · követés): ugyanabban a sorban lévő számszerű levélelemek.
    const statTop = followers.getBoundingClientRect().top;
    const statsBottom = followers.getBoundingClientRect().bottom;
    document.querySelectorAll('main span').forEach((sp) => {
      if (sp.childElementCount || sp.hasAttribute('data-noreels-statnum')) return;
      const r = sp.getBoundingClientRect();
      if (Math.abs(r.top - statTop) > 30 || r.height === 0) return;
      if (/^[\d.,\s]+(?:[KkMmEe]|E\.?|M\.?)?$/.test(sp.textContent.trim())) sp.setAttribute('data-noreels-statnum', '');
    });
    // A felhasználónév a számok fölött (h2) és a megjelenített név a kép alatt.
    const userEl = [...document.querySelectorAll('main h2 span, main h2')].find((e) => !e.childElementCount && e.textContent.trim());
    if (!userEl || userEl.hasAttribute('data-noreels-showname')) return;
    const username = userEl.textContent.trim();
    const nameEl = [...document.querySelectorAll('main span')].find((sp) => {
      if (sp.childElementCount || sp.closest('a, button, h1, h2')) return false;
      const r = sp.getBoundingClientRect();
      const text = sp.textContent.trim();
      return r.height > 0 && r.top > statsBottom && r.top < statsBottom + 140 && text && text !== username &&
        parseInt(getComputedStyle(sp).fontWeight, 10) >= 600 && !/^[\d.,\s]+$/.test(text);
    });
    if (!nameEl) return;
    userEl.setAttribute('data-noreels-showname', nameEl.textContent.trim());
    nameEl.setAttribute('data-noreels-hidden', '');
  };

  // ---- Valaki más profilja (felül) az app szerint: a fejlécben balra a félkövér név a kék
  // pipával, jobbra a „···”; a név melletti pipa és „···” eltűnik ----
  let moreButton = null;
  const styleUserHeader = () => {
    if (!document.documentElement.hasAttribute('data-noreels-userpage')) return;
    const h2 = document.querySelector('main h2');
    if (!h2) return;
    const row = (h2.closest('a') || h2).parentElement;
    if (!row) return;
    const h1 = document.querySelector('nav header h1');
    const badge = row.querySelector('svg[aria-label="Ellenőrzött"], svg[aria-label="Verified"]');
    if (h1 && h1.hasAttribute('data-noreels-verified') !== !!badge) h1.toggleAttribute('data-noreels-verified', !!badge);
    if (badge && badge.parentElement && !badge.parentElement.hasAttribute('data-noreels-hidden')) {
      badge.parentElement.setAttribute('data-noreels-hidden', '');
    }
    // A „···” a név sorában van (nem feltétlenül ugyanabban a szülőben): a név magasságában keressük.
    const nameTop = h2.getBoundingClientRect().top;
    const optIcon = [...document.querySelectorAll('main svg[aria-label="Lehetőségek"], main svg[aria-label="Options"]')]
      .find((svg) => Math.abs(svg.getBoundingClientRect().top - nameTop) < 30) ||
      document.querySelector('main [data-noreels-moreopt] svg');
    const opt = optIcon && optIcon.closest('[role="button"], button');
    if (!opt) return;
    if (!opt.hasAttribute('data-noreels-moreopt')) {
      opt.setAttribute('data-noreels-moreopt', '');
      opt.setAttribute('data-noreels-hidden', '');
    }
    if (!moreButton) {
      moreButton = document.createElement('button');
      moreButton.setAttribute('data-noreels-more', '');
      moreButton.setAttribute('aria-label', 'Options');
      moreButton.addEventListener('click', (e) => {
        e.preventDefault(); e.stopPropagation();
        const target = document.querySelector('main [data-noreels-moreopt]');
        if (target) target.click();
      });
    }
    if (!moreButton.isConnected) document.body.appendChild(moreButton);
  };

  const findUsernameOnce = () => {
    if (sentUser) return;
    const found = findUsername();
    if (found) {
      sentUser = found.name;
      if (!cfg.username) { cfg.username = found.name; markOwn(); }
      post({ type: 'username', value: found.name });
      if (found.avatar) post({ type: 'avatar', value: found.avatar });
    }
  };

  // ---- Beszélgetés: „Elküldve” az utolsó saját üzenet alatt, amíg a másik fél nem látta ----
  // (A web csak a „Látta” feliratot mutatja; az app addig „Elküldve”-t ír ki.)
  const SEEN_RE = /^(Látta|Seen)\b/;
  const isOwnMessage = (article) => {
    const user = cfg.username;
    if (user) {
      const own = article.querySelector(`[aria-label*="${user}"]`);
      const other = article.querySelector('a[href^="/"][aria-label]');
      if (own && !other) return true;
      if (other) return false;
    }
    const bubble = article.querySelector('[role="button"][id^="double_tappable"]') || article;
    const r = bubble.getBoundingClientRect();
    return r.width > 0 && r.left + r.width / 2 > innerWidth / 2;
  };
  // Az utolsó saját üzenet állapotát beszélgetésenként megjegyezzük (név szerint), hogy az
  // üzenetlistában is kiírhassuk („Látta” / „Elküldve”), mint az appban. A webes lista ezt
  // magától nem tudja; csak addig mutatjuk, amíg ugyanaz az üzenet az utolsó.
  const DM_KEY = 'nr-dm-status';
  const loadDM = () => { try { return JSON.parse(localStorage.getItem(DM_KEY) || '{}'); } catch (_) { return {}; } };
  const saveDM = (o) => { try { localStorage.setItem(DM_KEY, JSON.stringify(o)); } catch (_) {} };
  const isHu = () => /^hu/i.test(document.documentElement.lang || '') || (!document.documentElement.lang && /^hu/i.test(navigator.language));
  const leafText = (el) => (el.childElementCount === 0 ? el.textContent.trim() : '');
  const threadName = () => {
    const title = document.querySelector('[data-noreels-dmtitle]');
    if (!title) return null;
    for (const el of title.querySelectorAll('span, div, h1, h2')) {
      const t = leafText(el);
      if (t && !/^(Vissza|Back)$/.test(t)) return t;
    }
    return null;
  };
  const messageText = (article) => {
    const bubble = article.querySelector('[id^="double_tappable"]') || article;
    // innerText: csak a látható szöveg (a rejtett „Üzenet kedvelése: …” címke nélkül).
    return (bubble.innerText || '').trim().replace(/\s+/g, ' ');
  };
  const markSentStatus = () => {
    const root = document.documentElement;
    const existing = document.querySelector('[data-noreels-sent]');
    if (!root.hasAttribute('data-noreels-dmthread')) { if (existing) existing.remove(); return; }
    const articles = document.querySelectorAll('[role="article"][aria-roledescription="message"]');
    const last = articles[articles.length - 1];
    const mine = !!last && isOwnMessage(last);
    let seen = false;
    if (mine) {
      for (const span of document.querySelectorAll('span')) {
        if (span.childElementCount === 0 && SEEN_RE.test(span.textContent.trim()) && !span.closest('[data-noreels-sent]')) { seen = true; break; }
      }
      const name = threadName();
      const text = messageText(last);
      if (name && text) {
        const store = loadDM();
        const status = seen ? 'seen' : 'sent';
        if (!store[name] || store[name].text !== text || store[name].status !== status) {
          store[name] = { text, status };
          saveDM(store);
        }
      }
    }
    const show = mine && !seen;
    if (!show) { if (existing) existing.remove(); return; }
    // A felirat az üzenet sora alá kerül: felfelé lépünk, amíg a szülő egymás alá rendező
    // (nem vízszintes flex) és szinte teljes szélességű tároló nem lesz.
    let row = last;
    while (row.parentElement && row.parentElement !== document.body) {
      const parent = row.parentElement;
      const cs = getComputedStyle(parent);
      const stacks = !/flex/.test(cs.display) || cs.flexDirection.startsWith('column');
      if (stacks && parent.getBoundingClientRect().width >= innerWidth * 0.8) break;
      row = parent;
    }
    if (existing && existing.previousElementSibling === row) return;
    if (existing) existing.remove();
    const label = document.createElement('div');
    label.setAttribute('data-noreels-sent', '');
    label.textContent = isHu() ? 'Elküldve' : 'Sent';
    row.after(label);
  };

  // Az előnézet lehet rövidített („…”-tal), és az emojik, szóközök is eltérhetnek: elég, ha az
  // eleje egyezik.
  const norm = (t) => (t || '').replace(/[\u2026]|\.\.\.$/g, '').replace(/\s+/g, ' ').trim().toLowerCase();
  const sameMessage = (stored, preview) => {
    const a = norm(stored), b = norm(preview);
    if (!a || !b) return false;
    return a === b || a.startsWith(b) || b.startsWith(a);
  };
  // Üzenetlista: a „Te: …” előnézet helyett „Látta” / „Elküldve”, ha ismerjük az állapotot.
  // A szöveget nem írjuk át (azt az Instagram kezeli), csak CSS-sel cseréljük a megjelenítést.
  const markInboxStatus = () => {
    if (!document.documentElement.hasAttribute('data-noreels-dminbox')) return;
    const store = loadDM();
    const hu = isHu();
    // (Személyes fióknál nincs „Elsődleges / Általános” fülsor, így a lista sincs megjelölve:
    // ezért az egész oldalon keressük a „Te: …” előnézeteket.)
    for (const leaf of document.querySelectorAll('main span, [data-noreels-dmlist] span, [role="button"] span')) {
      if (leaf.childElementCount) continue;
      const m = /^(Te|You): ([\s\S]+)$/.exec(leaf.textContent.trim());
      let label = null;
      if (m) {
        const row = leaf.closest('[role="button"], a, [role="listitem"]');
        const nameEl = row && [...row.querySelectorAll('span')].find((x) => leafText(x));
        const entry = nameEl && store[leafText(nameEl)];
        if (entry && sameMessage(entry.text, m[2])) label = entry.status === 'seen' ? (hu ? 'Látta' : 'Seen') : (hu ? 'Elküldve' : 'Sent');
      }
      if (label) {
        if (leaf.getAttribute('data-nr-status') !== label) {
          if (!leaf.hasAttribute('data-nr-status')) {
            const cs = getComputedStyle(leaf);
            leaf.style.setProperty('--nr-fs', cs.fontSize);
            leaf.style.setProperty('--nr-lh', cs.lineHeight);
          }
          leaf.setAttribute('data-nr-status', label);
        }
      } else if (leaf.hasAttribute('data-nr-status')) {
        leaf.removeAttribute('data-nr-status');
      }
    }
  };

  // ---- Üzenetlista teteje: a jegyzetek (zenék) sora az app szerint ujjal húzható, nyilak nélkül ----
  // A nyilakat tisztán CSS rejti (görgetéskor az Instagram újrarajzolja őket, ilyenkor nem
  // fut semmi). A görgethető sort csak egyszer keressük meg, a nyíl közelében.
  const styleNotesRow = () => {
    if (!document.documentElement.hasAttribute('data-noreels-dminbox')) return;
    if (document.querySelector('[data-noreels-notes]')) return;
    const arrow = document.querySelector('button[aria-label="Next"], button[aria-label="Következő"], button[aria-label="Previous"], button[aria-label="Előző"]');
    if (!arrow) return;
    let scope = arrow.parentElement;
    for (let i = 0; i < 4 && scope; i++, scope = scope.parentElement) {
      let el = scope.querySelector('ul');
      while (el && el !== scope) {
        if (/auto|scroll/.test(getComputedStyle(el).overflowX)) { el.setAttribute('data-noreels-notes', ''); return; }
        el = el.parentElement;
      }
    }
  };

  // Az Instagram figyeli a sor görgetését, és kis húzás után a végére vagy az elejére ugratja
  // (lapozó körhinta). Az app szerint szabadon, simán húzható: a görgetés eseményei nem jutnak
  // el az Instagram kódjáig (a sorban minden jegyzet eleve megjelenik).
  window.addEventListener('scroll', (e) => {
    const t = e.target;
    if (t && t.nodeType === 1 && t.hasAttribute('data-noreels-notes')) e.stopImmediatePropagation();
  }, true);

  // ---- Hozzászólások (/p/…/comments/) az app hozzászólás-lapja szerint: üveg ‹ gomb, a
  // bejegyzés leírása nélkül (az appban sincs ott), a felhasználónév külön sorban a szöveg fölött,
  // lent gyors emoji-sor és lekerekített írómező ----
  const QUICK_EMOJI = ['❤️', '🙌', '🔥', '👏', '😢', '😍', '😮', '😂'];
  const insertIntoField = (field, text) => {
    field.focus();
    const proto = field.tagName === 'TEXTAREA' ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
    const setter = Object.getOwnPropertyDescriptor(proto, 'value').set;
    const start = field.selectionStart ?? field.value.length;
    const end = field.selectionEnd ?? field.value.length;
    setter.call(field, field.value.slice(0, start) + text + field.value.slice(end));
    const caret = start + text.length;
    try { field.setSelectionRange(caret, caret); } catch (_) {}
    field.dispatchEvent(new Event('input', { bubbles: true }));
  };
  // ---- Kijelentkezve: a NoReels saját bejelentkező képernyője ----
  // A nyitóoldal („Open Instagram / Log In / Sign Up”) kimarad, a bejelentkező oldalon pedig
  // az Instagram- és Meta-logó, a nyelvválasztó helyett a NoReels ikonja és neve látszik.
  const HU = /^hu/i.test(navigator.language || '');
  const AUTH_RE = /^\/(?:accounts|challenge)\//;
  const LOGIN_LABEL_RE = /^(log in|login|bejelentkezés|belépés)$/i;
  const authText = HU
    ? { title: 'NoReels', sub: 'Jelentkezz be a fiókoddal', note: 'A jelszavad közvetlenül az Instagramhoz kerül, a NoReels nem menti el.' }
    : { title: 'NoReels', sub: 'Sign in with your account', note: 'Your password goes straight to Instagram. NoReels never stores it.' };
  const styleAuth = () => {
    const root = document.documentElement;
    const path = location.pathname;
    if (cfg.username || SHEET) {
      if (root.hasAttribute('data-nr-auth')) root.removeAttribute('data-nr-auth');
      return;
    }
    const hasPassword = !!document.querySelector('input[name="password"], input[type="password"]');
    // A kijelentkezett nyitóoldal: rögtön a bejelentkezés jöjjön.
    if (path === '/' && !hasPassword && !window.__nrToLogin) {
      const login = [...document.querySelectorAll('button, [role="button"], a')]
        .find((b) => LOGIN_LABEL_RE.test((b.innerText || b.getAttribute('aria-label') || '').trim()));
      if (login) {
        window.__nrToLogin = true;
        location.replace('/accounts/login/');
        return;
      }
    }
    const on = AUTH_RE.test(path) || (path === '/' && hasPassword);
    if (root.hasAttribute('data-nr-auth') !== on) root.toggleAttribute('data-nr-auth', on);
    if (!on) return;

    // Logó helyett: NoReels ikon, név, alcím.
    const logo = document.querySelector('img[role="heading"], img[alt*="Instagram"], main svg[aria-label="Instagram"], main i[role="img"][aria-label="Instagram"]');
    if (logo && !logo.hasAttribute('data-nr-auth-hide')) {
      logo.setAttribute('data-nr-auth-hide', '');
      const hero = document.createElement('div');
      hero.setAttribute('data-nr-hero', '');
      if (window.__nrIcon) {
        const img = document.createElement('img');
        img.src = window.__nrIcon;
        img.alt = '';
        hero.appendChild(img);
      }
      const t = document.createElement('div');
      t.className = 'nr-t';
      t.textContent = authText.title;
      const sub = document.createElement('div');
      sub.className = 'nr-s';
      sub.textContent = authText.sub;
      hero.append(t, sub);
      logo.parentElement.insertBefore(hero, logo);
    }
    // Nyelvválasztó (a lap tetején) és a webes lábléc.
    for (const b of document.querySelectorAll('[role="button"], button, select')) {
      if (b.hasAttribute('data-nr-auth-hide')) continue;
      const r = b.getBoundingClientRect();
      if (r.height && r.top < 70 && r.height < 40 && !b.querySelector('input')) b.setAttribute('data-nr-auth-hide', '');
    }
    // A „Meta” logó a lap alján: helyette egy rövid adatvédelmi megjegyzés.
    if (!document.querySelector('[data-nr-auth-note]')) {
      const marks = [...document.querySelectorAll('img, svg')].filter((e) => {
        const r = e.getBoundingClientRect();
        return r.height > 0 && r.height <= 16 && r.width >= 40 && r.width <= 90 && r.top > innerHeight * 0.6;
      });
      let row = marks.length ? marks[marks.length - 1] : null;
      for (let i = 0; row && i < 6 && row.parentElement && row.parentElement.getBoundingClientRect().width < innerWidth * 0.8; i++) row = row.parentElement;
      const note = document.createElement('div');
      note.setAttribute('data-nr-auth-note', '');
      note.textContent = authText.note;
      if (row) {
        row.setAttribute('data-nr-auth-hide', '');
        row.parentElement.insertBefore(note, row);
      }
    }
    // A web saját (kicsit eltérő színű) teljes oldalas hátterei: egységesen az app háttere.
    for (const el of document.querySelectorAll('body div')) {
      if (el.hasAttribute('data-nr-auth-bg') || el.closest('[role="dialog"]')) continue;
      const r = el.getBoundingClientRect();
      if (r.width < innerWidth * 0.9 || r.height < innerHeight * 0.5) continue;
      if (getComputedStyle(el).backgroundColor !== 'rgba(0, 0, 0, 0)') el.setAttribute('data-nr-auth-bg', '');
    }
    // Mezők, elsődleges (Bejelentkezés) és másodlagos (Új fiók) gombok.
    for (const input of document.querySelectorAll('input[type="text"], input[type="password"], input[type="email"], input[type="tel"], input:not([type])')) {
      let box = input.parentElement;
      for (let i = 0; box && i < 5; i++, box = box.parentElement) {
        if (parseFloat(getComputedStyle(box).borderTopLeftRadius) >= 6 || getComputedStyle(box).borderTopWidth !== '0px') break;
      }
      if (box && box !== document.body && !box.hasAttribute('data-nr-auth-field')) box.setAttribute('data-nr-auth-field', '');
    }
    for (const b of document.querySelectorAll('[role="button"], button[type="submit"], button')) {
      if (b.hasAttribute('data-nr-auth-primary') || b.hasAttribute('data-nr-auth-secondary')) continue;
      const r = b.getBoundingClientRect();
      if (r.width < innerWidth * 0.6 || r.height < 36 || r.height > 60) continue;
      const label = (b.getAttribute('aria-label') || b.innerText || '').trim();
      b.setAttribute(LOGIN_LABEL_RE.test(label) || b.type === 'submit' ? 'data-nr-auth-primary' : 'data-nr-auth-secondary', '');
    }
  };
  // ---- Bejelentkezés utáni felugrók: „Mented a bejelentkezési adataidat?” és „Értesítések
  // bekapcsolása?”. Az appban egyikre sincs szükség (a munkamenet megmarad, a webes értesítések
  // nem működnek), ezért helyetted a „Most nem” gombot választjuk.
  const PROMPT_TITLE_RE = /(save your login info|save login info|login info|bejelentkezési adat|turn on notifications|értesítések bekapcsolása)/i;
  const NOT_NOW_RE = /^(not now|most nem|nem most)$/i;
  const dismissLoginPrompts = () => {
    if (SHEET) return;
    const onetap = /^\/accounts\/onetap\/?/.test(location.pathname);
    const scopes = onetap ? [document.body] : [...document.querySelectorAll('[role="dialog"]')]
      .filter((d) => PROMPT_TITLE_RE.test((d.innerText || '').slice(0, 200)));
    for (const scope of scopes) {
      if (!scope || scope.dataset.nrDismissed) continue;
      const btn = [...scope.querySelectorAll('button, [role="button"], a')]
        .find((b) => NOT_NOW_RE.test((b.innerText || b.getAttribute('aria-label') || '').trim()));
      if (btn) {
        scope.dataset.nrDismissed = '1';
        btn.click();
      } else if (onetap && !window.__nrOnetapLeft) {
        window.__nrOnetapLeft = true;
        location.replace('/');
      }
    }
  };
  // ---- Értesítések (♥): jobbról becsúszó oldal, mint az appban ----
  // A szívre koppintva az app pillanatképet készít a hírfolyamról, a webes oldal átvált az
  // értesítésekre, majd natív animációval jobbról becsúszik. A vissza gomb ugyanígy, fordítva.
  const NOTIF_RE = /^\/notifications\/?/;
  const waitForPath = (test) => new Promise((resolve) => {
    const started = Date.now();
    const tick = () => {
      if (test(location.pathname) || Date.now() - started > 900) {
        requestAnimationFrame(() => requestAnimationFrame(() => resolve()));
      } else {
        setTimeout(tick, 16);
      }
    };
    tick();
  });
  let navBypass = false;
  // Az előző oldal görgetési helyzete: visszalépéskor pontosan oda tér vissza (az Instagram
  // magától kicsit lejjebb állna, és a fejléc elbújna – ugrás a pillanatképhez képest).
  let navReturn = null;
  window.__nrNavGo = async (href) => {
    navReturn = { path: location.pathname, y: scrollY };
    const link = document.querySelector(`a[href="${href}"]`);
    if (link) {
      navBypass = true;
      link.click();
      navBypass = false;
    } else {
      history.pushState(null, '', href);
      dispatchEvent(new PopStateEvent('popstate'));
    }
    // Nem elég, hogy a cím megváltozott: az új oldal tartalmának is ki kell rajzolódnia
    // (különben a becsúszó lapon egy pillanatig még a hírfolyam látszik).
    await waitForPath((p) => (p === href || p.startsWith(href)) &&
      (!NOTIF_RE.test(href) || !!document.querySelector('[data-noreels-dmback]')));
    post({ type: 'navReady' });
  };
  window.__nrNavBack = async () => {
    const from = location.pathname;
    history.back();
    await waitForPath((p) => p !== from);
    const ret = navReturn;
    navReturn = null;
    if (ret && ret.path === location.pathname && Math.abs(scrollY - ret.y) > 1) {
      scrollTo(0, ret.y);
      await new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r)));
    }
    post({ type: 'navReady' });
  };
  if (!SHEET) {
    window.addEventListener('click', (e) => {
      if (navBypass || !e.target.closest) return;
      const heart = e.target.closest('a[href="/notifications/"]');
      if (heart && !NOTIF_RE.test(location.pathname)) {
        e.preventDefault();
        e.stopImmediatePropagation();
        post({ type: 'navPush', href: '/notifications/' });
        return;
      }
      if (NOTIF_RE.test(location.pathname) && e.target.closest('[data-noreels-dmback]') && history.length > 1) {
        e.preventDefault();
        e.stopImmediatePropagation();
        post({ type: 'navPop' });
      }
    }, true);
  }
  const styleNotifications = () => {
    const root = document.documentElement;
    const on = NOTIF_RE.test(location.pathname);
    if (root.hasAttribute('data-nr-notif') !== on) {
      root.toggleAttribute('data-nr-notif', on);
      // Az app ilyenkor kapcsolja a saját, ujjat követő visszalapozását (a hírfolyam pillanatképével).
      if (!SHEET) post({ type: 'notifState', on });
    }
    if (!on) return;
    const backIcon = visibleIcon(['Vissza', 'Back']);
    const back = backIcon && backIcon.closest('button, [role="button"], a');
    if (back && !back.hasAttribute('data-noreels-dmback')) {
      back.setAttribute('data-noreels-dmback', '');
      back.setAttribute('data-noreels-glass', 'circle');
    }
  };
  const styleComments = () => {
    const root = document.documentElement;
    const on = COMMENTS_RE.test(location.pathname);
    if (root.hasAttribute('data-nr-cm') !== on) root.toggleAttribute('data-nr-cm', on);
    // A lapon egy profilra/oldalra koppintottak: a lap bezárul, az oldal a fülön nyílik meg.
    if (SHEET && !on && location.pathname !== '/' && !window.__nrSheetLeft) {
      window.__nrSheetLeft = true;
      post({ type: 'sheetLeave', path: location.pathname + location.search });
    }
    if (!on) return;
    const main = document.querySelector('main');
    if (!main) return;
    const backIcon = visibleIcon(['Vissza', 'Back']);
    const back = backIcon && backIcon.closest('button, [role="button"], a');
    if (back && !back.hasAttribute('data-noreels-dmback')) {
      back.setAttribute('data-noreels-dmback', '');
      back.setAttribute('data-noreels-glass', 'circle');
    }
    // A bejegyzés leírása és alatta az elválasztó vonal: a vonal egy üres, széles, alacsony
    // elem, előtte a leírás (benne az időbélyeggel).
    if (!main.querySelector('[data-nr-cm-caption]')) {
      for (const line of main.querySelectorAll('div')) {
        if (line.childElementCount > 1 || line.textContent.trim() || line.querySelector('img, svg')) continue;
        const r = line.getBoundingClientRect();
        if (r.width < innerWidth * 0.75 || r.height < 1 || r.height > 14) continue;
        const caption = line.previousElementSibling;
        if (!caption || !caption.querySelector('time') || caption.querySelector('[role="button"] [role="button"]')) continue;
        caption.setAttribute('data-nr-cm-caption', '');
        line.setAttribute('data-nr-cm-caption', '');
        break;
      }
    }
    // A görgethető lista (alul helyet hagyunk az emoji-sornak).
    if (!main.querySelector('[data-nr-cm-list]')) {
      const list = [...main.querySelectorAll('div')].find((e) => e.clientHeight > 250 && /(auto|scroll)/.test(getComputedStyle(e).overflowY));
      if (list) list.setAttribute('data-nr-cm-list', '');
    }
    // Írósáv: a teljes szélességű tároló, benne a kerek mező; fölötte az emoji-sor.
    const field = main.querySelector('form textarea, form input[type="text"]');
    const form = field && field.closest('form');
    if (form && !form.hasAttribute('data-nr-cm-form')) form.setAttribute('data-nr-cm-form', '');
    let bar = form;
    while (bar && bar !== main && bar.getBoundingClientRect().width < innerWidth - 1) bar = bar.parentElement;
    if (bar && bar !== main) {
      if (!bar.hasAttribute('data-nr-cm-bar')) bar.setAttribute('data-nr-cm-bar', '');
      // A lapon nincs webes fejléc és menüsáv, amiknek az oldal helyet hagy: a lista nyúljon
      // le az írósávig, az írósáv pedig a lap aljáig (a levágó tárolók is töltsék ki a lapot).
      if (SHEET && !bar.dataset.nrFill) {
        bar.dataset.nrFill = '1';
        const fill = (el) => {
          el.style.setProperty('flex', '1 1 auto', 'important');
          el.style.setProperty('height', 'auto', 'important');
          el.style.setProperty('min-height', '0', 'important');
          el.style.setProperty('align-self', 'stretch', 'important');
        };
        for (let p = bar.parentElement; p && p !== main; p = p.parentElement) {
          fill(p);
          if (getComputedStyle(p).display !== 'flex') {
            p.style.setProperty('display', 'flex', 'important');
            p.style.setProperty('flex-direction', 'column', 'important');
          }
        }
      }
      const fillList = SHEET && main.querySelector('[data-nr-cm-list]:not([data-nr-fill])');
      if (fillList) {
        fillList.setAttribute('data-nr-fill', '');
        fillList.style.setProperty('flex', '1 1 auto', 'important');
        fillList.style.setProperty('height', 'auto', 'important');
        fillList.style.setProperty('min-height', '0', 'important');
      }
      // A webes elrendezés a látható résznél magasabb: a sáv alja a képernyő alá lógna.
      // Ennyivel feljebb toljuk (a lista alján ugyanennyi helyet hagyva).
      const shift = parseFloat(bar.dataset.nrShift || '0');
      // Nyitott billentyűzetnél fordított a helyzet (rés marad a sáv alatt): ilyenkor lefelé
      // toljuk, hogy a mező a billentyűzetre simuljon.
      const over = Math.max(-240, Math.min(240, Math.round(bar.getBoundingClientRect().bottom + shift - innerHeight)));
      if (Math.abs(over - shift) > 1) {
        bar.dataset.nrShift = String(over);
        bar.style.setProperty('transform', over ? `translateY(${-over}px)` : 'none', 'important');
        const list = main.querySelector('[data-nr-cm-list]');
        if (list) list.style.setProperty('padding-bottom', `${48 + Math.max(0, over)}px`, 'important');
      }
      if (!bar.querySelector(':scope > [data-nr-cm-emoji]')) {
        const row = document.createElement('div');
        row.setAttribute('data-nr-cm-emoji', '');
        for (const e of QUICK_EMOJI) {
          const b = document.createElement('button');
          b.type = 'button';
          b.textContent = e;
          b.addEventListener('pointerdown', (ev) => ev.preventDefault());   // a mező ne veszítse el a fókuszt
          b.addEventListener('click', (ev) => {
            ev.preventDefault(); ev.stopPropagation();
            const f = document.querySelector('main [data-nr-cm-form] textarea, main [data-nr-cm-form] input[type="text"]');
            if (f) insertIntoField(f, e);
          });
          row.appendChild(b);
        }
        bar.insertBefore(row, bar.firstChild);
      }
    }
  };

  // ---- Emojik: a web saját emojiképei (emoji.php/…png) helyett az iPhone Apple-emojijai ----
  // A kép forrását egy SVG-re cseréljük, ami az emojit szövegként, a rendszer betűtípusával
  // rajzolja ki (a React-elemek szerkezetéhez így nem nyúlunk; bármekkora méretben éles).
  const appleEmojiSrc = (emoji) => 'data:image/svg+xml;charset=utf-8,' + encodeURIComponent(
    "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 20 20'>" +
    // Az Apple-emoji rajza a betűméretnél nagyobb és lejjebb ül: ezzel kerül pont középre
    // (telefonon mérve, 🤣 és ❤️ esetén is).
    "<text x='10' y='8.85' text-anchor='middle' dominant-baseline='central' font-size='15' " +
    "font-family='Apple Color Emoji, sans-serif'>" +
    emoji.replace(/&/g, '&amp;').replace(/</g, '&lt;') + '</text></svg>');
  const nativeEmojis = () => {
    for (const img of document.querySelectorAll('img[src*="/emoji.php/"], img[srcset*="/emoji.php/"]')) {
      const alt = (img.getAttribute('alt') || '').trim();
      if (!alt || !/\p{Extended_Pictographic}|\p{Regional_Indicator}/u.test(alt)) continue;
      const src = appleEmojiSrc(alt);
      if (img.getAttribute('src') === src) continue;
      img.removeAttribute('srcset');
      img.setAttribute('src', src);
    }
  };

  // ---- Profil szerkesztése (/accounts/edit/) az app szerint: üveg ‹ gomb, középen nagy
  // profilkép és kék „Fénykép cseréje”, alatta sima sorok (bal oldalt a mező neve, jobbra az
  // értéke, vékony elválasztóval); a webes dobozok és a magyarázó apró szövegek eltűnnek ----
  const styleEditProfile = () => {
    const root = document.documentElement;
    const on = /^\/accounts\/edit\/?$/.test(location.pathname);
    if (root.hasAttribute('data-nr-ep') !== on) root.toggleAttribute('data-nr-ep', on);
    if (!on) return;
    const main = document.querySelector('main');
    if (!main) return;
    // Vissza gomb: üveg kör ‹ jellel.
    const backIcon = visibleIcon(['Vissza', 'Back']);
    const back = backIcon && backIcon.closest('button, [role="button"], a');
    if (back && !back.hasAttribute('data-noreels-dmback')) {
      back.setAttribute('data-noreels-dmback', '');
      back.setAttribute('data-noreels-glass', 'circle');
    }
    // Fénykép: a szürke kártya helyett középre igazított nagy kép, alatta a kék link.
    const avatarImg = main.querySelector('button img');
    const avatarBtn = avatarImg && avatarImg.closest('button');
    const card = avatarBtn && avatarBtn.closest('div[class]') && (() => {
      let el = avatarBtn.parentElement;
      while (el && el !== main) {
        // (Ha korábban sorként jelöltük meg, már átlátszó: azt is kártyának vesszük.)
        if ((el.hasAttribute('data-nr-ep-row') || getComputedStyle(el).backgroundColor !== 'rgba(0, 0, 0, 0)') && el.getBoundingClientRect().width > innerWidth * 0.8) return el;
        el = el.parentElement;
      }
      return null;
    })();
    if (card && !card.hasAttribute('data-nr-ep-photo')) {
      card.removeAttribute('data-nr-ep-row');
      card.setAttribute('data-nr-ep-photo', '');
      const avatar = avatarBtn.parentElement;
      avatar.setAttribute('data-nr-ep-avatar', '');
      const change = [...card.querySelectorAll('[role="button"]')].find((b) => b !== avatarBtn && b.textContent.trim());
      // A kép és a szöveg közös tárolója kerül egymás alá.
      let row = avatar;
      while (row.parentElement && row.parentElement !== card && !(change && row.contains(change))) row = row.parentElement;
      while (row && change && !row.contains(change)) row = row.parentElement;
      if (row) row.setAttribute('data-nr-ep-photorow', '');
      if (change) {
        change.setAttribute('data-nr-ep-change', '');
        const col = change.parentElement;
        if (col) col.setAttribute('data-nr-ep-photocol', '');
        for (const sp of card.querySelectorAll('span')) {
          if (!sp.childElementCount && sp.textContent.trim() && !change.contains(sp)) sp.setAttribute('data-noreels-hidden', '');
        }
      }
    }
    // Mezők és kapcsolók: a keretes/szürke dobozokból sorok lesznek.
    for (const el of main.querySelectorAll('label, div')) {
      if (el.hasAttribute('data-nr-ep-row') || el.hasAttribute('data-nr-ep-photo') || el.closest('[data-nr-ep-photo]')) continue;
      const cs = getComputedStyle(el);
      const r = el.getBoundingClientRect();
      if (r.width < innerWidth * 0.85 || r.height < 40) continue;
      const boxed = (parseFloat(cs.borderTopWidth) > 0 && cs.borderTopStyle !== 'none') || cs.backgroundColor !== 'rgba(0, 0, 0, 0)';
      if (!boxed || parseFloat(cs.borderTopLeftRadius) < 8) continue;
      if (el.parentElement && el.parentElement.closest('[data-nr-ep-row]')) continue;
      if (el.querySelector('input[type="file"]')) continue;
      // A webes „Küldés” gomb: kék szöveges gomb lesz, nem sor.
      if (el.getAttribute('role') === 'button' && !el.querySelector('input, textarea')) {
        if (!el.closest('[data-nr-ep-select]') && !el.querySelector('svg')) { el.setAttribute('data-nr-ep-submit', ''); continue; }
      }
      // A mező neve (a webes lebegő címke) a sor bal oldalára kerül. (Előbb keressük meg,
      // mert a sor jelölése után a CSS már nem hagyja abszolút pozícióban.)
      const lbl = [...el.querySelectorAll('span, label')].find((x) => !x.childElementCount && getComputedStyle(x).position === 'absolute' && x.textContent.trim());
      if (lbl) lbl.setAttribute('data-nr-ep-label', '');
      el.setAttribute('data-nr-ep-row', el.querySelector('input[type="checkbox"]') ? 'toggle' : 'field');
    }
    // Nem (legördülő): a fölötte lévő „Nem” cím a sor elejére kerül, a ˅ helyett ›.
    for (const btn of main.querySelectorAll('[role="button"]')) {
      if (btn.hasAttribute('data-nr-ep-select') || btn.closest('[data-nr-ep-photo]')) continue;
      const box = btn.querySelector('[data-nr-ep-row]');
      if (!box || box.querySelector('input')) continue;
      let head = null;
      for (let a = btn, i = 0; a && i < 3 && !head; a = a.parentElement, i++) {
        const prev = a.previousElementSibling;
        if (prev && prev.textContent.trim() && !prev.querySelector('input, [role="button"]')) head = prev;
      }
      if (head) {
        box.setAttribute('data-nr-ep-title', head.textContent.trim());
        head.setAttribute('data-noreels-hidden', '');
      }
      btn.setAttribute('data-nr-ep-select', '');
      box.setAttribute('data-nr-ep-row', 'select');
    }
    // A címke a sor bal szélére: a webes elrendezés más-más elemhez képest pozicionálja,
    // ezért a helyét a sor tényleges helyéből számoljuk ki.
    for (const lbl of main.querySelectorAll('[data-nr-ep-label]')) {
      const row = lbl.closest('[data-nr-ep-row]');
      const op = lbl.offsetParent;
      if (!row || !op) continue;
      const rr = row.getBoundingClientRect();
      const or = op.getBoundingClientRect();
      const left = rr.left + 4 - or.left - op.clientLeft;
      const top = rr.top + 13 - or.top - op.clientTop;
      if (!(Math.abs(parseFloat(lbl.style.left) - left) <= 0.5 && Math.abs(parseFloat(lbl.style.top) - top) <= 0.5)) {
        lbl.style.setProperty('left', left + 'px', 'important');
        lbl.style.setProperty('top', top + 'px', 'important');
      }
    }
    // A sorok webes szakaszai közti 16–24 px-es hézag eltűnik: a sorok egymás alá simulnak.
    for (const row of main.querySelectorAll('[data-nr-ep-row], [data-nr-ep-photo]')) {
      for (let a = row.parentElement, i = 0; a && a !== main && i < 4; a = a.parentElement, i++) {
        if (a.querySelectorAll('[data-nr-ep-row], [data-nr-ep-photo]').length > 1) break;
        a.setAttribute('data-nr-ep-sec', '');
      }
    }
    // A dobozokon kívüli apró magyarázó szövegek és a karakterszámláló nem kell (az appban sincs).
    for (const sp of main.querySelectorAll('span, div')) {
      if (sp.hasAttribute('data-noreels-hidden') || sp.closest('[data-nr-ep-row], [data-nr-ep-photo]')) continue;
      const text = sp.textContent.trim();
      if (!text) continue;
      const isCounter = /^\d+\s*\/\s*\d+$/.test(text) && !sp.childElementCount;
      const small = sp.tagName === 'SPAN' && parseFloat(getComputedStyle(sp).fontSize) <= 12.5 && !sp.parentElement.closest('[data-noreels-hidden]');
      if (isCounter || small) sp.setAttribute('data-noreels-hidden', '');
    }
  };

  // ---- Üzenetkérések oldala: a hosszú cím („Üzenetküldési engedélykérések”) a web nagy
  // betűjével két sorba törne és a státuszsor alá csúszna; az app szerint egy sorban, kisebben ----
  const styleRequestsTitle = () => {
    const root = document.documentElement;
    const onRequests = /^\/direct\/requests\//.test(location.pathname);
    if (root.hasAttribute('data-noreels-dmrequests') !== onRequests) root.toggleAttribute('data-noreels-dmrequests', onRequests);
    if (!onRequests) return;
    // A vissza nyíl helyett üveg kör ‹ jellel (mint a beszélgetésekben és az appban).
    const backIcon = visibleIcon(['Vissza', 'Back']);
    const back = backIcon && backIcon.closest('[role="button"], a');
    if (back && !back.hasAttribute('data-noreels-dmback')) {
      back.setAttribute('data-noreels-dmback', '');
      back.setAttribute('data-noreels-glass', 'circle');
    }
    for (const sp of document.querySelectorAll('span[dir="auto"], h1, h2')) {
      if (sp.childElementCount || sp.hasAttribute('data-noreels-reqtitle')) continue;
      const r = sp.getBoundingClientRect();
      if (r.height === 0 || r.top > 60 || parseFloat(getComputedStyle(sp).fontSize) < 20) continue;
      sp.setAttribute('data-noreels-reqtitle', '');
    }
  };

  const stats = (window.__nrStats = { scans: 0, ms: 0, maxMs: 0 });
  const scan = () => {
    const t0 = performance.now();
    scanInner();
    const dt = performance.now() - t0;
    stats.scans++; stats.ms += dt; stats.maxMs = Math.max(stats.maxMs, dt);
    if (!stats.firstPost && document.querySelector('article img')) stats.firstPost = Math.round(performance.now());
  };
  const scanInner = () => {
    ensureStyle();
    markNav();
    hideAppPrompts();
    hideFeedVideoCards();
    findUsernameOnce();
    injectProfileCreate();
    alignNotificationBubble();
    markNotificationBadges();
    reportNotificationsVisit();
    lockReelViewers();
    keepCreatorLinks();
    markViewerOpen();
    updateProfileHeader();
    updateTopBar();
    styleDMInbox();
    styleDMThread();
    markSentStatus();
    markInboxStatus();
    styleRequestsTitle();
    styleNotesRow();
    styleEditProfile();
    styleComments();
    styleAuth();
    styleNotifications();
    dismissLoginPrompts();
    nativeEmojis();
    styleProfileHeader();
    styleUserHeader();
  };

  // Az Instagram folyamatosan módosítja az oldalt; a vizsgálat legfeljebb 250 ms-onként fut
  // (a Reels elrejtését a CSS azonnal elvégzi, ehhez nem kell szkript).
  const SCAN_GAP = 250;
  let scheduled = false;
  let lastScan = 0;
  const scheduleScan = () => {
    if (scheduled) return;
    scheduled = true;
    const wait = Math.max(0, SCAN_GAP - (performance.now() - lastScan));
    setTimeout(() => requestAnimationFrame(() => { scheduled = false; lastScan = performance.now(); scan(); }), wait);
  };
  new MutationObserver(scheduleScan).observe(document.documentElement, { childList: true, subtree: true });
  document.addEventListener('DOMContentLoaded', scan);

  // ---- Főoldal „Neked ˅” menü: az app saját, üveghatású menüje nyílik (mint az Instagram appban) ----
  const feedMenuButton = () => document.querySelector('header [aria-haspopup="menu"]');
  window.addEventListener('click', (e) => {
    if (window.__nrFeedSel) return;
    if (document.documentElement.getAttribute('data-noreels-page') !== 'home') return;
    const btn = e.target.closest && e.target.closest('header [aria-haspopup="menu"]');
    if (!btn) return;
    e.preventDefault(); e.stopImmediatePropagation();
    const r = btn.getBoundingClientRect();
    const variant = new URLSearchParams(location.search).get('variant') || 'home';
    post({ type: 'feedMenu', x: r.left, y: r.top, w: r.width, h: r.height, current: variant });
  }, true);
  // Választás a natív menüből: az Instagram saját menüjét láthatatlanul megnyitjuk, és a megfelelő
  // linkre koppintunk (így az oldal nem töltődik újra). Ha nem sikerül, sima navigáció.
  window.__nrFeedSelect = (variant) => {
    const root = document.documentElement;
    const target = variant === 'home' ? null : `variant=${variant}`;
    const matches = (a) => {
      const href = a.getAttribute('href') || '';
      if (!href.startsWith('/')) return false;
      return target ? href.includes(target) : !/variant=(following|favorites)/.test(href);
    };
    const finish = () => { window.__nrFeedSel = false; setTimeout(() => root.removeAttribute('data-nr-feedsel'), 400); };
    const fallback = () => { finish(); location.assign(target ? `/?${target}` : '/'); };
    const btn = feedMenuButton();
    if (!btn) return fallback();
    window.__nrFeedSel = true;
    root.setAttribute('data-nr-feedsel', '1');
    btn.click();
    let tries = 0;
    const timer = setInterval(() => {
      const link = [...document.querySelectorAll('[role="dialog"] a[href]')].find(matches);
      if (link) { clearInterval(timer); link.click(); finish(); }
      else if (++tries > 30) { clearInterval(timer); fallback(); }
    }, 40);
  };

  // ---- A saját profil és az üzenetlista fejlécében a felhasználónév ˅: a natív fiókváltó nyílik meg ----
  // (a web itt egy bejelentkező ablakot hozna fel, ami kiléptetné a mostani fiókot).
  window.addEventListener('click', (e) => {
    const root = document.documentElement;
    const onProfile = root.getAttribute('data-noreels-page') === 'profile';
    const onInbox = root.hasAttribute('data-noreels-dminbox');
    if ((!onProfile && !onInbox) || !cfg.username) return;
    const btn = e.target.closest && e.target.closest('[role="button"]');
    if (!btn || btn.closest('main') || btn.getBoundingClientRect().top > 80) return;
    if ((btn.innerText || '').trim().toLowerCase() !== cfg.username.toLowerCase()) return;
    e.preventDefault(); e.stopImmediatePropagation();
    post({ type: 'accounts' });
  }, true);

  // ---- Hozzászólások: alulról felúszó lapon nyílnak meg (mint az appban), nem külön oldalon ----
  const COMMENT_RE = /^(comment|hozzászólás|hozzászólás írása)$/i;
  const POST_ID_RE = /\/(?:p|reel)\/([^/?#]+)/;
  const postIdFor = (el) => {
    const art = el.closest('article');
    if (art) {
      for (const a of art.querySelectorAll('a[href]')) {
        const m = (a.getAttribute('href') || '').match(POST_ID_RE);
        if (m && !/^\/reels\//.test(a.getAttribute('href'))) return m[1];
      }
    }
    const m = location.pathname.match(POST_ID_RE);
    return m && !COMMENTS_RE.test(location.pathname) ? m[1] : null;
  };
  if (!SHEET) {
    window.addEventListener('click', (e) => {
      if (!e.target.closest || COMMENTS_RE.test(location.pathname)) return;
      let id = null;
      // „Mind a(z) 12 hozzászólás megtekintése” link
      const link = e.target.closest('a[href*="/comments"]');
      if (link) {
        const m = (link.getAttribute('href') || '').match(POST_ID_RE);
        id = m && m[1];
      } else {
        // A bejegyzés alatti buborék ikon
        const btn = e.target.closest('[role="button"], button');
        if (!btn) return;
        const r = btn.getBoundingClientRect();
        if (r.width > 80 || r.height > 80) return;
        const svg = btn.querySelector('svg[aria-label]');
        if (!svg || !COMMENT_RE.test(svg.getAttribute('aria-label').trim())) return;
        id = postIdFor(btn);
      }
      if (!id) return;
      e.preventDefault();
      e.stopImmediatePropagation();
      post({ type: 'comments', path: `/p/${id}/comments/` });
    }, true);
  }

  // ---- Kedvelés: rezgés (haptika) a szív gombra és a képre dupla koppintásra, mint az appban ----
  const LIKE_RE = /^(like|tetszik|kedvelés)$/i;
  const UNLIKE_RE = /^(unlike|már nem tetszik|nem tetszik|kedvelés visszavonása)$/i;
  window.addEventListener('click', (e) => {
    const btn = e.target.closest && e.target.closest('[role="button"], button');
    if (!btn) return;
    const r = btn.getBoundingClientRect();
    if (r.width > 80 || r.height > 80) return;   // csak a kis ikongomb, nem egy nagy tároló
    const svg = btn.querySelector('svg[aria-label]');
    const label = svg ? svg.getAttribute('aria-label').trim() : '';
    if (LIKE_RE.test(label)) post({ type: 'haptic', style: 'like' });
    else if (UNLIKE_RE.test(label)) post({ type: 'haptic', style: 'unlike' });
  }, true);
  let lastMediaTap = { t: 0, x: 0, y: 0 };
  window.addEventListener('touchend', (e) => {
    if (e.touches.length || e.changedTouches.length !== 1) return;
    const el = e.target;
    if (!el || !el.closest || !el.closest('article')) return;
    const r = el.getBoundingClientRect();
    if (r.width < innerWidth * 0.9 || r.height < 150) return;   // a kép/videó területe
    const p = e.changedTouches[0];
    const now = Date.now();
    if (now - lastMediaTap.t < 350 && Math.hypot(p.clientX - lastMediaTap.x, p.clientY - lastMediaTap.y) < 40) {
      post({ type: 'haptic', style: 'like' });
      lastMediaTap = { t: 0, x: 0, y: 0 };
    } else {
      lastMediaTap = { t: now, x: p.clientX, y: p.clientY };
    }
  }, { capture: true, passive: true });

  // ---- Kattintások: Reels tiltása, DM-ek az Üzenetek fülre ----
  document.addEventListener('click', (e) => {
    const a = e.target.closest && e.target.closest('a[href]');
    if (!a) return;
    // A Főoldal „+” gombja: az app saját „Új bejegyzés” képernyője nyílik (mint az Instagram appban).
    if (a.getAttribute('href') === '#' && a.closest('header') && !window.__nrCreating &&
        document.documentElement.getAttribute('data-noreels-page') === 'home') {
      e.preventDefault(); e.stopImmediatePropagation();
      post({ type: 'create' });
      return;
    }
    const path = pathOf(a.href);
    const to = redirectFor(path);
    if (to) {
      e.preventDefault(); e.stopImmediatePropagation();
      if (to === '/explore/search/') location.assign(to); // Reels-re kattintás: egyszerűen nem történik semmi
      return;
    }
    // Valaki profilján egy Reels-csempére koppintva a teljes képernyős néző nyílik meg
    // (mint az appban), de csak azzal az egy videóval: tovább görgetni nem lehet.
    const single = cfg.hideReels && !isOwn(location.pathname) && path.match(/^\/(?:[A-Za-z0-9._]+\/)?reel\/([^/]+)\/?$/);
    if (single && !a.closest('article')) {
      e.preventDefault(); e.stopImmediatePropagation();
      location.assign('/reels/' + single[1] + '/');
      return;
    }
    if (cfg.tab !== 'messages' && path.startsWith('/direct/')) {
      e.preventDefault(); e.stopImmediatePropagation();
      post({ type: 'openTab', tab: 'messages', path });
      return;
    }
    // A saját profil ≡ gombja: a natív beállítások (Reels, limit, Instagram-beállítások) nyílnak meg.
    if (path.startsWith('/accounts/settings/') && a.closest('header') &&
        document.documentElement.getAttribute('data-noreels-page') === 'profile') {
      e.preventDefault(); e.stopImmediatePropagation();
      post({ type: 'menu' });
    }
  }, true);

  // ---- Az app „Új bejegyzés” képernyőjéből jövő fotó átadása az Instagram feltöltésének ----
  // Az Instagram a „+” menü (Bejegyzés / Történet) pontjára egy rejtett fájlmezőt nyit meg kódból.
  // Ezt a megnyitást elkapjuk, és a fájlválasztó helyett a kiválasztott fotót adjuk a mezőnek;
  // innen az Instagram saját szerkesztője (vágás, szűrő, felirat) folytatja.
  window.__noReelsCreate = (kind, base64, mime) => new Promise((resolve) => {
    let done = false;
    const origClick = HTMLInputElement.prototype.click;
    const finish = (ok) => {
      if (done) return;
      done = true;
      HTMLInputElement.prototype.click = origClick;
      window.__nrCreating = false;
      resolve(ok);
    };
    try {
      const raw = atob(base64);
      const bytes = new Uint8Array(raw.length);
      for (let i = 0; i < raw.length; i++) bytes[i] = raw.charCodeAt(i);
      const type = mime || 'image/jpeg';
      const file = new File([bytes], 'photo.jpg', { type, lastModified: Date.now() });
      HTMLInputElement.prototype.click = function () {
        if (this.type !== 'file') return origClick.apply(this, arguments);
        const input = this;
        HTMLInputElement.prototype.click = origClick;
        // Mint egy valódi fájlválasztásnál: a kiválasztás a megnyitás után kicsivel érkezik
        // (az Instagram addigra feliratkozik a változásra).
        setTimeout(() => {
          const dt = new DataTransfer();
          dt.items.add(file);
          input.files = dt.files;
          input.dispatchEvent(new Event('input', { bubbles: true }));
          input.dispatchEvent(new Event('change', { bubbles: true }));
          finish(true);
        }, 120);
      };
      window.__nrCreating = true;
      const plus = document.querySelector('header a[href="#"]');
      if (!plus) { finish(false); return; }
      plus.click();
      const pick = (tries) => {
        if (done) return;
        const label = kind === 'story' ? /^(Történet|Story)$/i : /^(Bejegyzés|Post)$/i;
        const item = [...document.querySelectorAll('span, div')]
          .find((el) => !el.childElementCount && label.test(el.textContent.trim()) && el.getBoundingClientRect().height > 0);
        if (item) { item.click(); return; }
        if (tries > 0) setTimeout(() => pick(tries - 1), 100); else finish(false);
      };
      setTimeout(() => pick(20), 100);
      setTimeout(() => finish(false), 5000);
    } catch (_) { finish(false); }
  });

  // ---- A /reels/ABC/ nézőben a függőleges lapozás tiltása ----
  // Ott az Instagram saját érintéskezelővel lapoz a következő (ajánlott) Reelsre, ezért a
  // függőleges húzást már az ablak szintjén elnyeljük. Koppintás (szünet, like, profil) működik.
  const startViewerId = (location.pathname.match(REEL_VIEWER) || [])[1] || null;
  let touchStartY = 0;
  let touchStartX = 0;
  window.addEventListener('touchstart', (e) => {
    if (e.touches[0]) { touchStartY = e.touches[0].clientY; touchStartX = e.touches[0].clientX; }
  }, { capture: true, passive: true });
  window.addEventListener('touchmove', (e) => {
    if (!cfg.hideReels || !REEL_VIEWER.test(location.pathname)) return;
    const t = e.target;
    if (!t.closest || !t.closest('[data-noreels-viewer-root]') || t.closest('[role="dialog"]')) return;
    const touch = e.touches[0];
    if (!touch) return;
    if (Math.abs(touch.clientY - touchStartY) < Math.abs(touch.clientX - touchStartX)) return;
    e.preventDefault();
    e.stopImmediatePropagation();
  }, { capture: true, passive: false });
  window.addEventListener('wheel', (e) => {
    if (cfg.hideReels && REEL_VIEWER.test(location.pathname) && e.target.closest && e.target.closest('[data-noreels-viewer-root]')) {
      e.preventDefault(); e.stopImmediatePropagation();
    }
  }, { capture: true, passive: false });
  // Ha mégis továbblapozna egy másik Reelsre, visszatérünk az eredetihez.
  const strayReel = (path) => {
    const m = cfg.hideReels && startViewerId && path.match(REEL_VIEWER);
    return !!m && m[1] !== startViewerId;
  };

  // ---- Lapon belüli (SPA) navigáció figyelése ----
  for (const name of ['pushState', 'replaceState']) {
    const orig = history[name];
    history[name] = function (state, title, url) {
      if (url != null && redirectFor(pathOf(url))) { location.replace(redirectFor(pathOf(url))); return; }
      if (url != null && strayReel(pathOf(url))) { location.replace('/reels/' + startViewerId + '/'); return; }
      const result = orig.apply(this, arguments);
      markOwn();
      return result;
    };
  }
  window.addEventListener('popstate', enforce);
  // Billentyűzet nyitásakor a WebKit odébb görgeti az oldalt, hogy a mező látsszon; a felül
  // rögzített mezőknél (pl. keresés) ettől a mező a státuszsor alá csúszna. Ilyenkor visszaállítjuk.
  // A WebKit ilyenkor belül tolja el az oldalt (kívülről nem tartható vissza), ezért a tartalmat
  // ugyanennyivel lejjebb toljuk, amíg a felső mező fókuszban van (a lenti üzenetíró mezőhöz nem nyúlunk).
  const setFocusShift = (px) => {
    const root = document.documentElement;
    if (px > 0) {
      // A mező fejléc-ágának testvérei (pl. a találati lista) tolódnak le, a keresősáv marad.
      for (let e = document.activeElement; e && e.parentElement && e !== document.body; e = e.parentElement) {
        const next = e.nextElementSibling;
        if (next && e.getBoundingClientRect().height < 120 && next.getBoundingClientRect().height > 80) {
          for (let sib = next; sib; sib = sib.nextElementSibling) {
            if (!sib.hasAttribute('data-noreels-focus-shift')) sib.setAttribute('data-noreels-focus-shift', '');
          }
          break;
        }
      }
    }
    if (root.style.getPropertyValue('--nr-focus-shift') !== px + 'px') root.style.setProperty('--nr-focus-shift', px + 'px');
    if (root.hasAttribute('data-noreels-topfocus') !== px > 0) root.toggleAttribute('data-noreels-topfocus', px > 0);
  };
  const topFieldFocused = () => {
    const a = document.activeElement;
    return !!a && !!a.matches && a.matches('input, textarea, [contenteditable="true"]') &&
      a.getBoundingClientRect().top < window.innerHeight / 2;
  };
  const updateFocusShift = () => setFocusShift(topFieldFocused() ? Math.max(0, Math.round(window.scrollY)) : 0);
  // Az Instagram fókuszkor néha kicseréli a mezőt, ezért mindig a ténylegesen fókuszált elemet nézzük.
  document.addEventListener('focusin', () => [80, 300, 600, 1000].forEach((ms) => setTimeout(updateFocusShift, ms)), true);
  document.addEventListener('focusout', () => setTimeout(updateFocusShift, 120), true);
  // Hozzászólás-oldal: gépeléskor/után az írósáv helyének újraszámolása.
  document.addEventListener('focusin', () => [0, 350, 700].forEach((ms) => setTimeout(styleComments, ms)), true);
  document.addEventListener('focusout', () => [150, 500].forEach((ms) => setTimeout(styleComments, ms)), true);
  window.addEventListener('resize', () => setTimeout(styleComments, 50));
  window.addEventListener('scroll', () => {
    if (topFieldFocused() || document.documentElement.hasAttribute('data-noreels-topfocus')) updateFocusShift();
  }, { passive: true });
  // Ha az app átméretezi a weboldalt (pl. eltűnik/visszajön a menüsáv), egy nem görgethető oldal
  // ne maradjon elcsúszva.
  window.addEventListener('resize', () => setTimeout(() => {
    const doc = document.scrollingElement;
    if (doc && window.scrollY > 0 && doc.scrollHeight - window.innerHeight <= 2) window.scrollTo(0, 0);
  }, 50));
  setInterval(enforce, 1000); // csak az átirányítás ellenőrzése (olcsó)

  // ---- Natív oldalról jövő beállításváltozás ----
  window.__noReelsApply = (next) => {
    Object.assign(cfg, next || {});
    ensureStyle();
    enforce();
  };
})();
