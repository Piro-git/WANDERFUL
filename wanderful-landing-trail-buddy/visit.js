// Where this visit came from, so that a sign-up can be counted by source.
// Nothing is stored on the device. While a visitor moves between our pages, the origin travels in the
// address of the clicked link (?via=source~first-page) and is removed from the address bar on arrival.
(() => {
  const slug = text => text.toLowerCase().replace(/[^a-z0-9.]+/g, '-').replace(/^[-.]+|[-.]+$/g, '').slice(0, 60);
  const query = new URLSearchParams(location.search);
  const here = slug(location.pathname) || 'home';

  function origin() {
    const via = query.get('via');
    if (via && /^[a-z0-9.-]{1,60}~[a-z0-9.-]{1,60}$/.test(via)) return via.split('~');
    const campaign = ['utm_source', 'utm_medium', 'utm_campaign'].map(key => query.get(key) || '').join(' ').trim();
    let host = '';
    try { host = new URL(document.referrer).hostname; } catch (e) {}
    const source = campaign || (host === location.hostname ? 'unknown' : host) || 'direct';
    // www.google.de, www.google.com and Google's Android app all count as "google".
    return [slug(source.replace(/^(www\.google\.[a-z.]+|com\.google\.android\..*)$/, 'google').replace(/^www\./, '')) || 'unknown', here];
  }
  const [source, entry] = origin();

  if (query.has('via')) {
    query.delete('via');
    const rest = query.toString();
    history.replaceState(history.state, '', location.pathname + (rest ? '?' + rest : '') + location.hash);
  }

  // The link changes only for the moment of the click, so crawlers and copied links keep the clean address.
  function passOn(event) {
    const link = event.target.closest && event.target.closest('a[href]');
    if (!link || link.origin !== location.origin || link.pathname === location.pathname) return;
    const clean = link.getAttribute('href');
    const url = new URL(link.href);
    url.searchParams.set('via', source + '~' + entry);
    link.setAttribute('href', url.pathname + url.search + url.hash);
    setTimeout(() => link.setAttribute('href', clean), 0);
  }
  document.addEventListener('click', passOn, true);
  document.addEventListener('auxclick', event => { if (event.button === 1) passOn(event); }, true);

  // Counted as a page view of /signup/<source>/<first page>/<language>-<form>: Vercel's free plan
  // does not report custom events. No such page exists; no email address is sent.
  window.wanderfulSignup = form => {
    if (!window.va) return;
    const language = document.documentElement.lang || 'en';
    window.va('pageview', { path: `/signup/${source}/${entry}/${language}-${slug(form || '') || 'form'}` });
  };
})();
