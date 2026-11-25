"""Build the hosted site (getwanderful.app) from the preview page and the legal drafts.

- wraps the page body in a full HTML document with SEO/social meta tags
- self-hosts the Nunito font (no request to Google)
- turns the legal drafts into the live pages (no draft banner, no to-do notes)
- writes vercel.json (clean URLs, security headers), robots.txt, sitemap.xml, favicon
"""
import base64
import json
import os, re, shutil, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = sys.argv[1]
FONTS_SRC = os.path.join(HERE, '.fonts-cache')  # holds nunito.css from fonts.googleapis.com (see README)
SITE = 'https://getwanderful.app'
os.makedirs(os.path.join(OUT, 'fonts'), exist_ok=True)

# ---------- fonts: latin + latin-ext, normal (variable 400-900) and italic 700 ----------
css = open(os.path.join(FONTS_SRC, 'nunito.css')).read()
faces = []
for block in re.findall(r'/\* ([a-z-]+) \*/\s*@font-face \{(.*?)\}', css, re.S):
    subset, body = block
    if subset not in ('latin', 'latin-ext'):
        continue
    style = re.search(r'font-style: (\w+);', body).group(1)
    weight = re.search(r'font-weight: ([\d ]+);', body).group(1)
    url = re.search(r'url\((https://[^)]+)\)', body).group(1)
    rng = re.search(r'unicode-range: ([^;]+);', body).group(1)
    name = f'nunito-{style}-{subset}.woff2'
    dst = os.path.join(OUT, 'fonts', name)
    if not os.path.exists(dst):
        subprocess.run(['curl', '-s', '--max-time', '60', '-o', dst, url], check=True)
    faces.append(f"@font-face{{font-family:'Nunito';font-style:{style};font-weight:{weight};font-display:swap;src:url(/fonts/{name}) format('woff2');unicode-range:{rng}}}")
assert len(faces) == 4, faces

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
site_name = json.dumps({
    '@context': 'https://schema.org',
    '@type': 'WebSite',
    'name': 'Wanderful',
    'url': f'{SITE}/',
})
head = f'''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<title>{title}</title>
<meta name="description" content="{desc}">
<link rel="canonical" href="{SITE}/">
<link rel="icon" href="/favicon.svg" type="image/svg+xml">
<meta name="theme-color" content="#c4e8db">
<meta property="og:type" content="website">
<meta property="og:site_name" content="Wanderful">
<meta property="og:title" content="{title}">
<meta property="og:description" content="{desc}">
<meta property="og:url" content="{SITE}/">
<meta name="twitter:card" content="summary">
<script type="application/ld+json">{site_name}</script>
<link rel="preload" href="/fonts/nunito-normal-latin.woff2" as="font" type="font/woff2" crossorigin>
<style>
{chr(10).join(faces)}
{style}</style>
</head>
<body>'''
assert 'fonts.googleapis' not in style
body = body.replace(' (offline, blocked, or inside the private claude.ai preview)', ' (offline or blocked)')
body = body.replace('href="impressum.html"', 'href="/impressum"').replace('href="datenschutz.html"', 'href="/datenschutz"').replace('href="datenschutz.html#liste"', 'href="/datenschutz#liste"').replace('href="support.html"', 'href="/support"')
# The private preview embeds its photos. Host them as separate files on the
# public page so browsers can defer loading them until they approach the viewport.
images_dir = os.path.join(OUT, 'images')
os.makedirs(images_dir, exist_ok=True)

def publish_photo(match):
    name, encoded = match.groups()
    filename = f'{name}.jpg'
    with open(os.path.join(images_dir, filename), 'wb') as photo:
        photo.write(base64.b64decode(encoded, validate=True))
    return f'<img src="/images/{filename}" loading="lazy" decoding="async"'

body = re.sub(r'<img data-photo="([a-z-]+)" src="data:image/jpeg;base64,([^"]+)"', publish_photo, body)
assert 'data-photo=' not in body

html = head + body + '\n</body>\n</html>\n'
assert 'fonts.googleapis' not in html and 'fonts.gstatic' not in html
assert 'impressum.html' not in html and 'datenschutz.html' not in html and 'support.html' not in html
open(os.path.join(OUT, 'index.html'), 'w').write(html)

# ---------- legal pages ----------
def live(name):
    s = open(os.path.join(HERE, name)).read()
    s = re.sub(r'\s*<p class="draft">.*?</p>', '', s, flags=re.S)
    # to-do notes in parentheses inside <mark> are internal; drop them
    s = re.sub(r'\s*<mark>\((?:[^<]|<(?!/mark>))*?\)</mark>', '', s)
    s = s.replace(' <mark>[Bestätigen: Vertrag zur Auftragsverarbeitung mit Superwall und Grundlage der Übermittlung in die USA.]</mark>', '')
    s = s.replace('<meta name="robots" content="noindex">\n', '')
    path = os.path.splitext(name)[0]
    s = s.replace('</head>', f'<link rel="canonical" href="{SITE}/{path}">\n</head>')
    s = s.replace('<link rel="stylesheet" href="legal.css">', '<link rel="stylesheet" href="/legal.css">\n<link rel="icon" href="/favicon.svg" type="image/svg+xml">')
    s = s.replace('href="index.html"', 'href="/"').replace('href="impressum.html"', 'href="/impressum"').replace('href="datenschutz.html"', 'href="/datenschutz"').replace('href="support.html"', 'href="/support"')
    assert '.html"' not in s, re.findall(r'href="[^"]*\.html"', s)
    assert '<mark' not in s, re.findall(r'<mark>.*?</mark>', s)
    assert 'Entwurf' not in s
    open(os.path.join(OUT, name), 'w').write(s)
live('impressum.html')
live('datenschutz.html')
live('support.html')
shutil.copy(os.path.join(HERE, 'legal.css'), os.path.join(OUT, 'legal.css'))

# ---------- hosting config ----------
open(os.path.join(OUT, 'vercel.json'), 'w').write('''{
  "$schema": "https://openapi.vercel.sh/vercel.json",
  "cleanUrls": true,
  "trailingSlash": false,
  "ignoreCommand": "test -n \\"$VERCEL_GIT_PREVIOUS_SHA\\" && git diff --quiet \\"$VERCEL_GIT_PREVIOUS_SHA\\" HEAD -- .",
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
    }
  ]
}
''')
open(os.path.join(OUT, 'robots.txt'), 'w').write(f'User-agent: *\nAllow: /\nSitemap: {SITE}/sitemap.xml\n')
open(os.path.join(OUT, 'sitemap.xml'), 'w').write(f'''<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
  <url><loc>{SITE}/</loc></url>
  <url><loc>{SITE}/impressum</loc></url>
  <url><loc>{SITE}/datenschutz</loc></url>
  <url><loc>{SITE}/support</loc></url>
</urlset>
''')
print('site written to', OUT, sorted(os.listdir(OUT)))
