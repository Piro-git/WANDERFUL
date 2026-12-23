"""Build the hosted site (getwanderful.app) from the preview page and the legal drafts.

- wraps the page body in a full HTML document with SEO/social meta tags
- self-hosts the Nunito font (no request to Google)
- turns the legal drafts into the live pages (no draft banner, no to-do notes)
- writes vercel.json (clean URLs, security headers), robots.txt, sitemap.xml, favicon
"""
import base64
import json
from html import escape, unescape
from german import TRANSLATIONS, SCRIPT_TRANSLATIONS
import os, re, shutil, sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = sys.argv[1]
SITE = 'https://getwanderful.app'
# Vercel Web Analytics (cookieless). The project must have Web Analytics enabled in Vercel.
ANALYTICS = ('<script>window.va = window.va || function () { (window.vaq = window.vaq || []).push(arguments); };</script>\n'
             '<script src="/visit.js"></script>\n'
             '<script defer src="/_vercel/insights/script.js"></script>')
SOCIAL = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'social')
# IndexNow lets Bing and other participating engines learn about new or changed URLs.
# The key is public by design: engines verify it by fetching /<key>.txt from this site.
INDEXNOW_KEY = '6f1d2c9a4b8e47d3a5c0e9f27b14d8a6'


def social_meta(kind, title, description, url, language):
    image = 'og-de.jpg' if language == 'de' else 'og-en.jpg'
    alt = ('Wanderful: KI-Routenplaner fürs iPhone, mit Trail Buddy vor Bergen' if language == 'de'
           else 'Wanderful: AI hiking route planner for iPhone, with Trail Buddy in front of mountains')
    locale, other = ('de_DE', 'en_US') if language == 'de' else ('en_US', 'de_DE')
    # Both the homepages and the guide hubs use the website Open Graph type.
    alternate = f'<meta property="og:locale:alternate" content="{other}">\n' if kind == 'website' else ''
    return f'''<meta property="og:type" content="{kind}">
<meta property="og:site_name" content="Wanderful">
<meta property="og:locale" content="{locale}">
{alternate}<meta property="og:title" content="{escape(title)}">
<meta property="og:description" content="{escape(description)}">
<meta property="og:url" content="{url}">
<meta property="og:image" content="{SITE}/images/{image}">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta property="og:image:alt" content="{escape(alt)}">
<meta name="twitter:card" content="summary_large_image">'''


ORGANIZATION = {'@type': 'Organization', '@id': f'{SITE}/#organization', 'name': 'Wanderful', 'url': f'{SITE}/',
                'logo': f'{SITE}/images/wanderful-logo.png'}
WEBSITE = {'@type': 'WebSite', '@id': f'{SITE}/#website', 'name': 'Wanderful', 'url': f'{SITE}/',
           'publisher': {'@id': ORGANIZATION['@id']}}
# Guide hubs per language: (hub route, hub name, homepage route, breadcrumb label).
HUBS = {'en': ('/guides', 'Guides', '/', 'Breadcrumb'), 'de': ('/ratgeber', 'Ratgeber', '/de', 'Pfadnavigation')}


def json_ld(*nodes):
    """One JSON-LD block; every page names the same site and publisher so search engines can join them."""
    data = json.dumps({'@context': 'https://schema.org', '@graph': [WEBSITE, ORGANIZATION, *nodes]},
                      ensure_ascii=False, separators=(',', ':'))
    assert '</' not in data
    return f'<script type="application/ld+json">{data}</script>'


def breadcrumbs(language, page=None):
    """Visible breadcrumb links and the matching BreadcrumbList: Wanderful › Guides (› page)."""
    hub, hub_name, home, label = HUBS[language]
    trail = [('Wanderful', home), (hub_name, hub)] + ([page] if page else [])
    node = {'@type': 'BreadcrumbList', 'itemListElement': [
        {'@type': 'ListItem', 'position': position, 'name': name, 'item': SITE + route}
        for position, (name, route) in enumerate(trail, 1)]}
    # The page itself is the H1 right below, so the visible trail stops at its parent.
    links = ' <span aria-hidden="true">›</span> '.join(f'<a href="{route}">{escape(name)}</a>' for name, route in trail[:-1])
    return f'<nav class="crumbs" aria-label="{label}">{links}</nav>', node


HOME_ALTERNATES = '\n'.join(
    f'<link rel="alternate" hreflang="{language}" href="{SITE}{path}">'
    for language, path in (('en', '/'), ('de', '/de'), ('x-default', '/'))
)

# ---------- self-hosted fonts ----------
bundled_fonts = os.path.join(HERE, 'site', 'fonts')
output_fonts = os.path.join(OUT, 'fonts')
if os.path.realpath(bundled_fonts) != os.path.realpath(output_fonts):
    shutil.copytree(bundled_fonts, output_fonts, dirs_exist_ok=True)

# Font ranges match the checked-in Latin and Latin Extended subsets.
font_ranges = {
    'latin-ext': 'U+0100-02BA, U+02BD-02C5, U+02C7-02CC, U+02CE-02D7, U+02DD-02FF, U+0304, U+0308, U+0329, U+1D00-1DBF, U+1E00-1E9F, U+1EF2-1EFF, U+2020, U+20A0-20AB, U+20AD-20C4, U+2113, U+2C60-2C7F, U+A720-A7FF',
    'latin': 'U+0000-00FF, U+0131, U+0152-0153, U+02BB-02BC, U+02C6, U+02DA, U+02DC, U+0304, U+0308, U+0329, U+2000-206F, U+20AC, U+2122, U+2191, U+2193, U+2212, U+2215, U+FEFF, U+FFFD',
}
faces = [
    f"@font-face{{font-family:'Nunito';font-style:{style};font-weight:{weight};font-display:swap;"
    f"src:url(/fonts/nunito-{style}-{subset}.woff2) format('woff2');unicode-range:{unicode_range}}}"
    for style, weight in (('italic', '700'), ('normal', '400 900'))
    for subset, unicode_range in font_ranges.items()
]

# ---------- favicon (the Wanderful mountain mark) ----------
open(os.path.join(OUT, 'favicon.svg'), 'w').write(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><rect width="24" height="24" rx="6" fill="#e2f3ea"/>'
    '<g fill="none" stroke="#1f2b25" stroke-width="1.7" stroke-linejoin="round" stroke-linecap="round"><circle cx="18" cy="6" r="2.4" fill="#ffd66b"/>'
    '<path d="M2.5 19.5 9 9.2l3.6 5.1 2.6-3.6 6.3 8.8Z" fill="#9fcfb7"/><path d="m9 9.2-1.9 3 1.5-.5 1.2 1 1-1.3Z" fill="#ffffff" stroke-width="1.3"/></g></svg>\n')

# ---------- main page ----------
page = open(os.path.join(HERE, 'index.html')).read()
head_part, rest = page.split('<style>', 1)
style, body = rest.split('</style>', 1)
desc = ('Describe your hike, including where to start, how far to go and how much to climb. '
        'Wanderful plans a route on mapped trails. Join the iPhone launch list.')
title = 'AI Hiking Route Planner for iPhone | Wanderful'
head = f'''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<title>{title}</title>
<meta name="description" content="{desc}">
<link rel="canonical" href="{SITE}/">
{HOME_ALTERNATES}
<link rel="icon" href="/favicon.svg" type="image/svg+xml">
<meta name="theme-color" content="#c4e8db">
{social_meta('website', title, desc, f'{SITE}/', 'en')}
{json_ld()}
{ANALYTICS}
<link rel="preload" href="/fonts/nunito-normal-latin.woff2" as="font" type="font/woff2" crossorigin>
<style>
{chr(10).join(faces)}
{style}</style>
</head>
<body>'''
assert 'fonts.googleapis' not in style
body = body.replace(' (offline, blocked, or inside the private claude.ai preview)', ' (offline or blocked)')
body = body.replace('href="impressum.html"', 'href="/impressum"').replace('href="privacy.html"', 'href="/privacy"').replace('href="privacy.html#list"', 'href="/privacy#list"').replace('href="support.html"', 'href="/support"')
# The private preview embeds its photos. Host them as separate files on the
# public page so browsers can defer loading them until they approach the viewport.
images_dir = os.path.join(OUT, 'images')
os.makedirs(images_dir, exist_ok=True)
for source_name, published_name in (('og-en.jpg', 'og-en.jpg'), ('og-de.jpg', 'og-de.jpg'), ('logo-512.png', 'wanderful-logo.png')):
    shutil.copyfile(os.path.join(SOCIAL, source_name), os.path.join(images_dir, published_name))

def publish_photo(match):
    name, encoded = match.groups()
    filename = f'{name}.jpg'
    with open(os.path.join(images_dir, filename), 'wb') as photo:
        photo.write(base64.b64decode(encoded, validate=True))
    return f'<img src="/images/{filename}" loading="lazy" decoding="async"'

body = re.sub(r'<img data-photo="([a-z-]+)" src="data:image/jpeg;base64,([^"]+)"', publish_photo, body)
assert 'data-photo=' not in body

# The app preview embeds nine route maps but shows one at a time. Publish them as
# files so the page downloads only the visible map, and fetch the rest once a
# visitor reaches for the route or activity switches.
route_dir = os.path.join(images_dir, 'routes')
os.makedirs(route_dir, exist_ok=True)

def publish_route_maps(match):
    route_data = json.loads(match.group(1))
    for shape, activities in route_data.items():
        for activity, route in activities.items():
            filename = f'{shape}-{activity}.jpg'
            with open(os.path.join(route_dir, filename), 'wb') as route_map:
                route_map.write(base64.b64decode(route['img'].removeprefix('data:image/jpeg;base64,'), validate=True))
            route['img'] = f'/images/routes/{filename}'
    return '  const RT = ' + json.dumps(route_data, ensure_ascii=False, separators=(',', ':')) + ';'

body, route_tables = re.subn(r'^  const RT = (.*);$', publish_route_maps, body, flags=re.M)
assert route_tables == 1 and 'data:image/' not in body
warm_maps = '''  renderDemo(false);
  let mapsWarm = false;
  const warmMaps = () => {
    if (mapsWarm || !RT) return;
    mapsWarm = true;
    Object.values(RT).forEach(shape => Object.values(shape).forEach(route => { new Image().src = route.img; }));
  };
  $$('.seg2').forEach(g => ['pointerenter', 'focusin', 'touchstart'].forEach(t => g.addEventListener(t, warmMaps, { once: true, passive: true })));
'''
assert body.count('  renderDemo(false);\n') == 1 and body.count('<img id="dtMap" alt=""') == 1
body = body.replace('  renderDemo(false);\n', warm_maps).replace('<img id="dtMap" alt=""', '<img id="dtMap" alt="" loading="lazy"')

html = head + body + '\n</body>\n</html>\n'
assert 'fonts.googleapis' not in html and 'fonts.gstatic' not in html
assert 'impressum.html' not in html and 'privacy.html' not in html and 'support.html' not in html
# The English homepage links to the English privacy policy; the German one swaps these below.
assert 'href="/datenschutz' not in html and html.count('href="/privacy#list"') == 2 and html.count('href="/privacy"') == 1
open(os.path.join(OUT, 'index.html'), 'w').write(html)

# The German homepage shares the complete layout and interactions with English.
# Translate text nodes independently, leaving markup, SVGs and route data intact.
def german_text(match):
    text = match.group(0)
    key = unescape(text.strip())
    if key not in TRANSLATIONS:
        return text
    return text[:len(text) - len(text.lstrip())] + escape(TRANSLATIONS[key], quote=False) + text[len(text.rstrip()):]

def translate_body(source):
    parts = re.split(r'(<script\b[^>]*>.*?</script>|<style\b[^>]*>.*?</style>|<svg\b[^>]*>.*?</svg>|<[^>]+>)', source, flags=re.S | re.I)
    for i, part in enumerate(parts):
        if part.startswith('<script'):
            # Keep the large route-data literal intact and localize UI script strings.
            before, marker, after = part.partition('  const RT = ')
            if marker:
                data, newline, script = after.partition('\n')
                route_data = json.loads(data.removesuffix(';'))
                for shape in route_data.values():
                    for route in shape.values():
                        route['name'] = (route['name'].replace(' Loop', '-Runde').replace(' Ride', '-Radtour').replace('Hut Tour', 'Hüttentour').replace('Reintal Crossing', 'Reintal-Durchquerung').replace('Around the Wetterstein', 'Rund ums Wetterstein').replace(' to ', ' nach '))
                        route['km'] = route['km'].replace('.', ',')
                        route['place'] = route['place'].replace('Germany', 'Deutschland').replace('Austria', 'Österreich')
                        route['cap'] = route['cap'].replace('Highest point', 'Höchster Punkt').replace(' at km ', ' bei km ').replace('steepest climb from km', 'steilster Anstieg ab km')
                        for mark in route['marks']:
                            mark['t'] = mark['t'].replace('Start/Finish', 'Start/Ziel').replace('Finish', 'Ziel')
                        for day in route['days']:
                            day['t'] = day['t'].replace(' to ', ' nach ')
                            day['s'] = { 'Up past Ehrwalder Alm and Seebensee. Night at the hut.': 'Über Ehrwalder Alm und Seebensee. Übernachtung auf der Hütte.', 'Back past Seebensee, then over the Gatterl pass.': 'Zurück am Seebensee vorbei und über das Gatterl.', 'Down the Reintal and through the Partnach Gorge.': 'Durch das Reintal und die Partnachklamm hinab.', 'Through the Partnach Gorge and up the Reintal.': 'Durch die Partnachklamm und das Reintal hinauf.', 'Up to Knorrhütte, over the Gatterl, down past Ehrwalder Alm.': 'Zur Knorrhütte und über das Gatterl hinab zur Ehrwalder Alm.', 'Via Garmisch-Partenkirchen. Night in Mittenwald.': 'Über Garmisch-Partenkirchen. Übernachtung in Mittenwald.', 'Via Leutasch and the Gaistal valley.': 'Über Leutasch und das Gaistal.' }.get(day['s'], day['s'])
                data = json.dumps(route_data, ensure_ascii=False, separators=(',', ':')) + ';'
                for en, de in sorted(SCRIPT_TRANSLATIONS.items(), key=lambda item: len(item[0]), reverse=True):
                    before = before.replace(en, de)
                    script = script.replace(en, de)
                part = before + marker + data + newline + script
            parts[i] = part
        elif not part.startswith('<'):
            parts[i] = german_text(re.match(r'.*', part, re.S))
    result = ''.join(parts)
    for en, de in [('aria-label="Language"', 'aria-label="Sprache"'), ('aria-label="Sections"', 'aria-label="Abschnitte"'), ('placeholder="Your email"', 'placeholder="Deine E-Mail-Adresse"'), ('aria-label="Route type"', 'aria-label="Routentyp"'), ('aria-label="Activity"', 'aria-label="Aktivität"'), ('aria-label="Coming soon to the App Store"', 'aria-label="Bald im App Store"'), ('aria-label="Wave hello to Trail Buddy"', 'aria-label="Trail Buddy zuwinken"'), ('aria-label="Wanderful, back to top"', 'aria-label="Wanderful, nach oben"')]:
        result = result.replace(en, de)
    for en, de in [
        ('Highlights along the Seebensee hike', 'Stationen der Seebensee-Wanderung'),
        ('Seebensee with the Zugspitze massif reflected in the still water', 'Der Seebensee mit dem Spiegelbild des Zugspitzmassivs im ruhigen Wasser'),
        ('Coburger Hütte below a pale limestone wall, with the Tyrolean flag', 'Die Coburger Hütte unter einer hellen Kalksteinwand mit Tiroler Fahne'),
        ('Turquoise Drachensee in a green basin below rocky peaks', 'Der türkisfarbene Drachensee in einem grünen Talkessel unter felsigen Gipfeln'),
        ('aria-label="Example trips"', 'aria-label="Beispieltouren"'),
        ('aria-label="Footer"', 'aria-label="Fußzeile"'),
    ]:
        result = result.replace(en, de)
    for en_route, de_route in (('/guides/plan-a-loop-hike', '/ratgeber/rundwanderung-planen'),
                               ('/guides/check-ai-hiking-route', '/ratgeber/ki-wanderroute-pruefen'),
                               ('/guides/komoot-alltrails-ai', '/ratgeber/komoot-alltrails-ki')):
        result = result.replace(f'href="{en_route}', f'href="{de_route}')
    result = result.replace('href="/guides"', 'href="/ratgeber"')
    result = result.replace('href="/privacy#list"', 'href="/datenschutz#liste"').replace('href="/privacy"', 'href="/datenschutz"')
    assert 'href="/privacy' not in result
    result = result.replace('<a href="/de" lang="de" hreflang="de">Deutsch</a>', '<a href="/" lang="en" hreflang="en">English</a>')
    result = result.replace('href="/" lang="en" hreflang="en" aria-current="page"', 'href="/" lang="en" hreflang="en"')
    result = result.replace('href="/de" lang="de" hreflang="de">DE', 'href="/de" lang="de" hreflang="de" aria-current="page">DE')
    return result

de_title = 'KI-Wander-App fürs iPhone | Wanderful'
de_desc = 'KI-Wanderplaner fürs iPhone. Sag, wo du startest, wie weit du gehen willst und wie viele Höhenmeter passen. Wanderful plant auf kartierten Wegen.'
de_head = (head.replace(social_meta('website', title, desc, f'{SITE}/', 'en'), social_meta('website', de_title, de_desc, f'{SITE}/de', 'de'))
           .replace('<html lang="en">', '<html lang="de">').replace(title, de_title).replace(desc, de_desc)
           .replace(f'{SITE}/">', f'{SITE}/de">', 1))
assert 'og-de.jpg' in de_head and 'og-en.jpg' not in de_head and f'content="{SITE}/"' not in de_head
with open(os.path.join(OUT, 'de.html'), 'w', encoding='utf-8') as output:
    output.write(de_head + translate_body(body) + '\n</body>\n</html>\n')


# ---------- legal pages ----------
# Claims that are true only after an owner action (paid Gemini tier, weather on).
LIVE_LEGAL_FORBIDDEN = ('kostenpflichtigen Zugang', 'WeatherKit', 'paid tier')


def live(name):
    s = open(os.path.join(HERE, name)).read()
    # Draft paragraphs and list items hold sentences that are true only after an
    # owner action; they and their to-do notes never reach the live page.
    s = re.sub(r'\s*<(p|li) class="draft">.*?</\1>', '', s, flags=re.S)
    # to-do notes in parentheses inside <mark> are internal; drop them
    s = re.sub(r'\s*<mark>\((?:[^<]|<(?!/mark>))*?\)</mark>', '', s)
    s = s.replace('<meta name="robots" content="noindex">\n', '')
    path = os.path.splitext(name)[0]
    s = s.replace('</head>', f'<link rel="canonical" href="{SITE}/{path}">\n{ANALYTICS}\n</head>')
    s = s.replace('<link rel="stylesheet" href="legal.css">', '<link rel="stylesheet" href="/legal.css">\n<link rel="icon" href="/favicon.svg" type="image/svg+xml">')
    s = s.replace('href="index.html"', 'href="/"').replace('href="impressum.html"', 'href="/impressum"').replace('href="datenschutz.html"', 'href="/datenschutz"').replace('href="privacy.html"', 'href="/privacy"').replace('href="support.html"', 'href="/support"')
    assert '.html"' not in s, re.findall(r'href="[^"]*\.html"', s)
    assert '<mark' not in s, re.findall(r'<mark>.*?</mark>', s)
    assert 'Entwurf' not in s and 'class="draft"' not in s
    # A stripped note must not leave the sentence it qualified on the live page.
    for phrase in LIVE_LEGAL_FORBIDDEN:
        assert phrase.lower() not in s.lower(), (name, phrase)
    open(os.path.join(OUT, name), 'w').write(s)
live('impressum.html')
live('datenschutz.html')
live('privacy.html')
live('support.html')
shutil.copy(os.path.join(HERE, 'legal.css'), os.path.join(OUT, 'legal.css'))

# ---------- localized landing page and hiking guides ----------
routes = json.loads(re.search(r'^  const RT = (.*);$', page, re.M)[1])
eibsee = routes['loop']['hike']
start = eibsee['marks'][0]
with open(os.path.join(images_dir, 'eibsee-loop-map.jpg'), 'wb') as map_file:
    map_file.write(base64.b64decode(eibsee['img'].removeprefix('data:image/jpeg;base64,'), validate=True))

def eibsee_route_map(map_label):
    return f'''<div class="route-map" role="img" aria-label="{escape(map_label)}">
          <img src="/images/eibsee-loop-map.jpg" alt="" width="402" height="450" loading="lazy" decoding="async">
          <svg viewBox="0 0 402 450" aria-hidden="true">
            <path d="{escape(eibsee['path'])}" fill="none" stroke="#fff" stroke-width="8" stroke-linejoin="round"/>
            <path d="{escape(eibsee['path'])}" fill="none" stroke="#185741" stroke-width="4" stroke-linejoin="round"/>
            <circle cx="{start['x']}" cy="{start['y']}" r="7" fill="#ffda73" stroke="#1f2b25" stroke-width="2"/>
          </svg>
        </div>'''


FOOTER = {
    'en': '<a href="/support">Support</a>\n  <a href="/impressum">Impressum</a>\n  <a href="/privacy">Privacy</a>',
    'de': '<a href="/support">Support</a>\n  <a href="/impressum">Impressum</a>\n  <a href="/datenschutz">Datenschutz</a>',
}


def write_page(route, language, title, description, body, alternates='', ld='', kind='article', robots=''):
    path = os.path.join(OUT, f'{route.lstrip("/")}.html')
    os.makedirs(os.path.dirname(path), exist_ok=True)
    canonical = f'<link rel="canonical" href="{SITE}{route}">\n{alternates}\n{social_meta(kind, title, description, SITE + route, language)}\n' if not robots else ''
    with open(path, 'w', encoding='utf-8') as output:
        output.write(f'''<!doctype html>
<html lang="{language}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>{escape(title)}</title>
<meta name="description" content="{escape(description)}">
{robots}{canonical}<link rel="icon" href="/favicon.svg" type="image/svg+xml">
{ld}{ANALYTICS}
<link rel="stylesheet" href="/legal.css">
<link rel="stylesheet" href="/content.css">
</head>
<body>
{body}</body>
</html>
''')


def guide_headline(source):
    headline = unescape(re.sub(r'<[^>]+>', '', re.search(r'<h1>(.*?)</h1>', source, re.S)[1])).strip()
    assert 10 < len(headline) <= 110, headline
    return headline


def publish_content(source_name, route, language, title, description, published, modified,
                    map_label=None, alternates=''):
    source = open(os.path.join(HERE, source_name), encoding='utf-8').read()
    assert source.count('{{ROUTE_MAP}}') == (1 if map_label is not None else 0)
    if map_label is not None:
        source = source.replace('{{ROUTE_MAP}}', eibsee_route_map(map_label))
    headline = guide_headline(source)
    crumbs, trail = breadcrumbs(language, (headline, route))
    intro, footer = '<header class="intro">\n      <h1>', '<footer class="foot">\n  '
    assert source.count(intro) == 1 and source.count(footer) == 1, source_name
    hub, hub_name = HUBS[language][:2]
    source = source.replace(intro, f'<header class="intro">\n      {crumbs}\n      <h1>')
    source = source.replace(footer, f'{footer}<a href="{hub}">{hub_name}</a>\n  ')
    image = f'{SITE}/images/og-{"de" if language == "de" else "en"}.jpg'
    article = {'@type': 'Article', '@id': f'{SITE}{route}#article', 'headline': headline, 'description': description,
               'inLanguage': language, 'datePublished': published, 'dateModified': modified, 'image': image,
               'mainEntityOfPage': f'{SITE}{route}', 'isPartOf': {'@id': WEBSITE['@id']},
               'author': {'@id': ORGANIZATION['@id']}, 'publisher': {'@id': ORGANIZATION['@id']}}
    write_page(route, language, title, description, source, alternates, json_ld(article, trail) + '\n')
    return headline

# Each guide exists in English and German; the pairs link to each other as language versions.
# Dates are when the guide first went live and when its content last changed (not link or layout edits).
GUIDES = [
    {'en': ('plan-a-loop-hike.html', '/guides/plan-a-loop-hike',
            'How to Plan a Loop Hike by Distance and Elevation | Wanderful',
            'Find out how long a loop fits your day, with a walking-time table and four mapped routes from one start, including one that comes back the way it went.',
            '2026-11-25', '2026-12-14', 'Map of the Eibsee loop with its shared start and finish marked'),
     'de': ('rundwanderung-planen.html', '/ratgeber/rundwanderung-planen',
            'Rundwanderung planen: nach Strecke und Höhenmetern | Wanderful',
            'Welche Runde passt in deine Zeit? Mit Gehzeit-Tabelle nach Strecke und Höhenmetern und vier berechneten Routen ab demselben Startpunkt am Eibsee.',
            '2026-11-27', '2026-12-14', 'Karte der Eibsee-Runde mit gemeinsamem Start- und Zielpunkt')},
    {'en': ('check-ai-hiking-route.html', '/guides/check-ai-hiking-route',
            'Can AI Plan a Hike? We Checked 24 AI Routes on a Map | Wanderful',
            'Two AI assistants planned 24 hikes and we recalculated every route on a map. Six missed the request. See where they went wrong and how to check yours.',
            '2026-11-25', '2026-12-15', None),
     'de': ('ki-wanderroute-pruefen.html', '/ratgeber/ki-wanderroute-pruefen',
            'Kann KI eine Wanderung planen? 24 KI-Routen im Test | Wanderful',
            'Zwei KI-Assistenten planten 24 Wanderungen, wir haben jede Route auf der Karte nachgerechnet. 6 passten nicht. So prüfst du deine KI-Wanderroute.',
            '2026-11-27', '2026-12-15', None)},
    {'en': ('chatgpt-hiking-prompts.html', '/guides/chatgpt-hiking-prompts',
            'ChatGPT Prompts for Hiking: 16 Answers Checked on a Map | Wanderful',
            'A hiking prompt to copy. We sent loose and precise requests to two AI assistants and recalculated all 16 answers on a map. See what the precise prompt changed.',
            '2026-12-17', '2026-12-17', None),
     'de': ('chatgpt-prompt-wanderung.html', '/ratgeber/chatgpt-prompt-wanderung',
            'ChatGPT-Prompt für Wanderungen: 16 Antworten im Test | Wanderful',
            'Der Prompt zum Kopieren: Wir haben lockere und genaue Wanderanfragen an zwei KI-Assistenten gestellt und alle 16 Antworten auf der Karte nachgerechnet.',
            '2026-12-17', '2026-12-17', None)},
    {'en': ('komoot-alltrails-ai.html', '/guides/komoot-alltrails-ai',
            'Komoot and AllTrails in ChatGPT: Finding and Planning Hikes | Wanderful',
            'Find hikes in chat with Komoot or AllTrails. See how to change the start, build a custom route, and check distance and ascent before you go.',
            '2026-11-27', '2026-11-30', None),
     'de': ('komoot-alltrails-ki.html', '/ratgeber/komoot-alltrails-ki',
            'Wandern mit Komoot und AllTrails in ChatGPT | Wanderful',
            'Finde Wanderungen mit Komoot oder AllTrails im Chat. So passt du den Startpunkt an, planst eine eigene Route und prüfst Strecke und Höhenmeter.',
            '2026-11-27', '2026-11-30', None)},
]


def alternate_links(english, german):
    return '\n'.join(f'<link rel="alternate" hreflang="{language}" href="{SITE}{route}">'
                     for language, route in (('en', english), ('de', german), ('x-default', english)))


lastmod = {}
listing = {'en': [], 'de': []}
for guide in GUIDES:
    alternates = alternate_links(guide['en'][1], guide['de'][1])
    for language in ('en', 'de'):
        source_name, route, page_title, description, published, modified, map_label = guide[language]
        headline = publish_content(source_name, route, language, page_title, description, published, modified,
                                   map_label, alternates)
        lastmod[route] = modified
        listing[language].append((route, headline, description))
shutil.copy(os.path.join(HERE, 'content.css'), os.path.join(OUT, 'content.css'))
shutil.copy(os.path.join(HERE, 'visit.js'), os.path.join(OUT, 'visit.js'))
media_dir = os.path.join(OUT, 'media')
os.makedirs(media_dir, exist_ok=True)
clip_name = 'schneverdingen-iphone-route.mp4'
shutil.copyfile(os.path.join(HERE, '..', 'docs', 'research', 'media', clip_name), os.path.join(media_dir, clip_name))
shutil.copyfile(os.path.join(HERE, 'media', 'schneverdingen-poster.jpg'), os.path.join(media_dir, 'schneverdingen-poster.jpg'))

# ---------- guide hubs: one page per language that lists every guide ----------
HUB_COPY = {
    'en': {'title': 'Hiking Route Planning Guides | Wanderful',
           'h1': 'Guides to planning a hiking route',
           'description': 'Worked examples for planning a loop hike by distance and elevation, checking a route an AI planned, and comparing AI hiking tools.',
           'nav': 'Main navigation', 'switch': ('/ratgeber', 'de', 'Deutsch'),
           'cta_h2': 'Plan from your own starting point',
           'cta': '<a href="/">Wanderful’s AI hiking route planner</a> takes a starting point, distance and climb in plain language and maps a route on real paths.',
           'action': ('/#waitlist', 'Join the iPhone launch list')},
    'de': {'title': 'Ratgeber: Wanderrouten planen und prüfen | Wanderful',
           'h1': 'Ratgeber: Wanderrouten planen und prüfen',
           'description': 'Durchgerechnete Beispiele zum Planen einer Rundwanderung nach Strecke und Höhenmetern, zum Prüfen einer KI-Route und zum Vergleich von KI-Wander-Apps.',
           'nav': 'Hauptnavigation', 'switch': ('/guides', 'en', 'English'),
           'cta_h2': 'Plane ab deinem eigenen Startpunkt',
           'cta': '<a href="/de">Wanderfuls KI-Routenplaner fürs Wandern</a> versteht Startpunkt, Strecke und Höhenmeter in normaler Sprache und plant eine Route auf echten Wegen.',
           'action': ('/de#waitlist', 'Zum iPhone-Start benachrichtigen lassen')},
}
hub_alternates = alternate_links(HUBS['en'][0], HUBS['de'][0])
for language, copy in HUB_COPY.items():
    hub, _, home, _ = HUBS[language]
    crumbs, trail = breadcrumbs(language)
    switch_route, switch_language, switch_name = copy['switch']
    items = '\n'.join(f'''      <li>
        <h2><a href="{route}">{escape(headline)}</a></h2>
        <p>{escape(description)}</p>
      </li>''' for route, headline, description in listing[language])
    body = f'''<header class="top">
  <a class="brand" href="{home}">Wanderful</a>
  <nav aria-label="{copy['nav']}">
    <a href="{switch_route}" lang="{switch_language}" hreflang="{switch_language}">{switch_name}</a>
  </nav>
</header>
<main>
  <article>
    <header class="intro">
      {crumbs}
      <h1>{escape(copy['h1'])}</h1>
      <p class="lead">{escape(copy['description'])}</p>
    </header>
    <ul class="guide-list">
{items}
    </ul>
    <div class="contact">
      <h2>{escape(copy['cta_h2'])}</h2>
      <p>{copy['cta']}</p>
      <a class="action" href="{copy['action'][0]}">{escape(copy['action'][1])}</a>
    </div>
  </article>
</main>
<footer class="foot">
  {FOOTER[language]}
</footer>
'''
    collection = {'@type': 'CollectionPage', '@id': f'{SITE}{hub}', 'name': copy['h1'], 'description': copy['description'],
                  'inLanguage': language, 'isPartOf': {'@id': WEBSITE['@id']},
                  'hasPart': [{'@id': f'{SITE}{route}#article'} for route, _, _ in listing[language]]}
    write_page(hub, language, copy['title'], copy['description'], body, hub_alternates,
               json_ld(collection, trail) + '\n', kind='website')
    lastmod[hub] = max(lastmod[route] for route, _, _ in listing[language])

# ---------- not-found page (Vercel serves /404.html for unknown paths) ----------
write_page('/404', 'en', 'Page not found | Wanderful', 'This page doesn’t exist or has moved.', f'''<header class="top">
  <a class="brand" href="/">Wanderful</a>
</header>
<main>
  <article>
    <header class="intro">
      <h1>Page not found</h1>
      <p class="lead">This page doesn’t exist or has moved.</p>
    </header>
    <ul>
      <li><a href="/">Wanderful homepage</a></li>
      <li><a href="/guides">Hiking route guides</a></li>
    </ul>
    <section lang="de">
      <h2>Seite nicht gefunden</h2>
      <p>Diese Seite gibt es nicht oder sie ist umgezogen.</p>
      <ul>
        <li><a href="/de">Zur deutschen Startseite</a></li>
        <li><a href="/ratgeber">Zu den Ratgebern</a></li>
      </ul>
    </section>
  </article>
</main>
<footer class="foot">
  {FOOTER['en']}
</footer>
''', robots='<meta name="robots" content="noindex">\n')

# ---------- llms.txt: a plain-text map of the site for AI assistants ----------
llms = ['# Wanderful', '',
        '> Wanderful is an iPhone app for planning hiking routes from a plain-language request. It is not released yet; '
        'visitors can join the launch list. AI interprets the start, distance and climb you describe, and a routing engine '
        'calculates the route on OpenStreetMap paths. Routes are planning aids: check access, weather and conditions before you go.',
        '', '## Guides', '', f'- [All hiking route guides]({SITE}/guides)']
llms += [f'- [{headline}]({SITE}{route}): {description}' for route, headline, description in listing['en']]
llms += ['', '## Auf Deutsch', '', f'- [Wanderful auf Deutsch]({SITE}/de): KI-Routenplaner fürs Wandern auf dem iPhone',
         f'- [Alle Ratgeber zur Wanderplanung]({SITE}/ratgeber)']
llms += [f'- [{headline}]({SITE}{route}): {description}' for route, headline, description in listing['de']]
llms += ['', '## About', '', f'- [Homepage]({SITE}/): what Wanderful does and the launch list',
         f'- [Support]({SITE}/support): contact', f'- [Privacy policy]({SITE}/privacy)', f'- [Datenschutzerklärung, German original]({SITE}/datenschutz)', '']
open(os.path.join(OUT, 'llms.txt'), 'w', encoding='utf-8').write('\n'.join(llms))

# ---------- hosting config ----------
open(os.path.join(OUT, 'vercel.json'), 'w').write('''{
  "$schema": "https://openapi.vercel.sh/vercel.json",
  "cleanUrls": true,
  "trailingSlash": false,
  "ignoreCommand": "test -n \\"$VERCEL_GIT_PREVIOUS_SHA\\" && test \\"$VERCEL_GIT_PREVIOUS_SHA\\" != \\"$VERCEL_GIT_COMMIT_SHA\\" && git diff --quiet \\"$VERCEL_GIT_PREVIOUS_SHA\\" HEAD -- .",
  "headers": [
    {
      "source": "/(.*)",
      "headers": [
        { "key": "X-Content-Type-Options", "value": "nosniff" },
        { "key": "Referrer-Policy", "value": "strict-origin-when-cross-origin" },
        { "key": "X-Frame-Options", "value": "DENY" },
        { "key": "Permissions-Policy", "value": "camera=(), microphone=(), geolocation=(), interest-cohort=()" },
        { "key": "Strict-Transport-Security", "value": "max-age=63072000; includeSubDomains" }
      ]
    },
    {
      "source": "/fonts/(.*)",
      "headers": [{ "key": "Cache-Control", "value": "public, max-age=31536000, immutable" }]
    },
    {
      "source": "/images/(.*)",
      "headers": [{ "key": "Cache-Control", "value": "public, max-age=86400, stale-while-revalidate=604800" }]
    },
    {
      "source": "/(legal.css|content.css|visit.js)",
      "headers": [{ "key": "Cache-Control", "value": "public, max-age=3600, stale-while-revalidate=86400" }]
    }
  ]
}
''')
open(os.path.join(OUT, f'{INDEXNOW_KEY}.txt'), 'w').write(INDEXNOW_KEY + '\n')
open(os.path.join(OUT, 'robots.txt'), 'w').write(f'User-agent: *\nAllow: /\nSitemap: {SITE}/sitemap.xml\n')
# lastmod only where the date is known: the guides and their hubs.
sitemap_routes = ['/', '/impressum', '/datenschutz', '/privacy', '/support', '/de', HUBS['en'][0], *(r for r, _, _ in listing['en']),
                  HUBS['de'][0], *(r for r, _, _ in listing['de'])]
sitemap_urls = '\n'.join(
    f'  <url><loc>{SITE}{route}</loc>' + (f'<lastmod>{lastmod[route]}</lastmod>' if route in lastmod else '') + '</url>'
    for route in sitemap_routes)
open(os.path.join(OUT, 'sitemap.xml'), 'w').write(f'''<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
{sitemap_urls}
</urlset>
''')
print('site written to', OUT, sorted(os.listdir(OUT)))
