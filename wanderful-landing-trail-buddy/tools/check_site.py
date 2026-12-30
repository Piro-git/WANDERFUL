"""Check the generated pages, sitemap, internal links, and language alternates."""

from html.parser import HTMLParser
import json
import re
from pathlib import Path
import sys
from urllib.parse import unquote, urljoin, urlsplit
from xml.etree import ElementTree

ORIGIN = 'https://getwanderful.app'
DOMAIN = 'getwanderful.app'


class Page(HTMLParser):
    def __init__(self, text):
        super().__init__()
        self.tags = []
        self.titles = []
        self.in_title = False
        self.structured = []
        self.in_structured = False
        self.feed(text)

    def handle_starttag(self, tag, attributes):
        self.tags.append((tag, dict(attributes)))
        if tag == 'title':
            self.in_title = True
            self.titles.append('')
        if tag == 'script' and dict(attributes).get('type') == 'application/ld+json':
            self.in_structured = True
            self.structured.append('')

    def handle_endtag(self, tag):
        if tag == 'title':
            self.in_title = False
        if tag == 'script':
            self.in_structured = False

    def handle_data(self, text):
        if self.in_title:
            self.titles[-1] += text
        if self.in_structured:
            self.structured[-1] += text

    def nodes(self):
        """Every JSON-LD node on the page, keyed by @type."""
        assert len(self.structured) == 1, 'Expected one JSON-LD block'
        structured = json.loads(self.structured[0])
        assert structured['@context'] == 'https://schema.org', 'Wrong structured data context'
        graph = structured['@graph']
        nodes = {node['@type']: node for node in graph}
        assert len(nodes) == len(graph), 'Duplicate structured data type'
        return nodes

    def find(self, tag, **attributes):
        return [
            values for name, values in self.tags
            if name == tag and all(values.get(key) == value for key, value in attributes.items())
        ]


def artifact_path(directory, route):
    if route == '/':
        return directory / 'index.html'
    path = directory / unquote(route).strip('/')
    return path if path.suffix else path.with_suffix('.html')


def check_site(directory):
    sitemap = ElementTree.parse(directory / 'sitemap.xml')
    urls = [node.text for node in sitemap.findall('.//{*}loc')]
    for modified in sitemap.findall('.//{*}lastmod'):
        assert re.fullmatch(r'\d{4}-\d{2}-\d{2}', modified.text), f'Bad lastmod: {modified.text}'

    assert len(urls) == len(set(urls)) and ORIGIN + '/' in urls, 'Duplicate or missing sitemap URLs'
    assert f'Sitemap: {ORIGIN}/sitemap.xml' in (directory / 'robots.txt').read_text(), 'Missing sitemap in robots.txt'
    pages = {}
    titles = set()
    for url in urls:
        target = urlsplit(url)
        assert target.scheme == 'https' and target.netloc == DOMAIN, f'Wrong sitemap origin: {url}'
        assert not (target.query or target.fragment), f'Parameterized sitemap URL: {url}'
        assert target.path == '/' or not target.path.endswith('/'), f'Non-canonical trailing slash: {url}'
        page = Page(artifact_path(directory, target.path).read_text(encoding='utf-8'))
        assert len(page.titles) == 1 and page.titles[0].strip(), f'Missing or ambiguous title: {url}'
        assert page.titles[0] not in titles, f'Duplicate title: {url}'
        titles.add(page.titles[0])
        assert len(page.find('h1')) == 1, f'Expected one H1: {url}'
        assert [tag.get('href') for tag in page.find('link', rel='canonical')] == [url], f'Wrong canonical: {url}'
        assert not any('noindex' in tag.get('content', '').lower() for tag in page.find('meta', name='robots')), f'Noindex URL in sitemap: {url}'
        pages[target.path] = page

    assert set(pages) == {
        '/' if file.relative_to(directory).as_posix() == 'index.html'
        else '/' + file.relative_to(directory).with_suffix('').as_posix()
        for file in directory.rglob('*.html') if file.name not in ('404.html', 'ausflug.html')
    }, 'The sitemap and generated pages differ'
    missing = Page((directory / '404.html').read_text(encoding='utf-8'))
    link_pages = {**pages, '/404': missing}
    for route, page in link_pages.items():
        for tag, attribute in [('a', 'href'), ('img', 'src'), ('video', 'poster'), ('source', 'src'), ('link', 'href')]:
            for element in page.find(tag):
                if not element.get(attribute):
                    continue
                link = urlsplit(urljoin(ORIGIN + route, element[attribute]))
                if link.netloc != DOMAIN:
                    continue
                path = artifact_path(directory, link.path)
                assert path.is_file(), f'Broken internal link from {route}: {element[attribute]}'
                if link.fragment and link.path in link_pages:
                    assert any(values.get('id') == unquote(link.fragment) for _, values in link_pages[link.path].tags), (
                        f'Missing anchor from {route}: {element[attribute]}'
                    )

    expected_languages = {'en': ORIGIN + '/', 'de': ORIGIN + '/de', 'x-default': ORIGIN + '/'}
    for route, language in [('/', 'en'), ('/de', 'de')]:
        page = pages[route]
        assert [tag.get('lang') for tag in page.find('html')] == [language]
        alternates = page.find('link', rel='alternate')
        assert len(alternates) == len(expected_languages)
        assert {tag.get('hreflang'): tag.get('href') for tag in alternates} == expected_languages
    for route, current in [('/', 'en'), ('/de', 'de')]:
        page = pages[route]
        switches = page.find('nav', **{'class': 'language-switch'})
        assert len(switches) == 1, f'Missing language switch: {route}'
        assert any(tag.get('aria-current') == 'page' and tag.get('lang') == current for tag in page.find('a')), f'Wrong selected language: {route}'
    # Social previews, analytics and page weight on the pages people share and land on.
    shared = ['/', '/de'] + [route for route in pages if route.startswith(('/guides', '/ratgeber'))]
    for route in shared:
        page = pages[route]
        images = [tag.get('content', '') for tag in page.find('meta', property='og:image')]
        assert len(images) == 1 and images[0].startswith(ORIGIN + '/images/'), f'Missing share image: {route}'
        assert artifact_path(directory, urlsplit(images[0]).path).is_file(), f'Share image file missing: {route}'
        assert [tag.get('content') for tag in page.find('meta', property='og:url')] == [ORIGIN + route], f'Wrong og:url: {route}'
        assert [tag.get('content') for tag in page.find('meta', name='twitter:card')] == ['summary_large_image'], f'Wrong card: {route}'
    for route in pages:
        assert pages[route].find('script', src='/_vercel/insights/script.js'), f'Missing analytics: {route}'
        # visit.js has to clean the address before the analytics script reads it.
        assert [tag.get('src') for tag in pages[route].find('script') if tag.get('src')] == ['/visit.js', '/_vercel/insights/script.js'], f'Wrong script order: {route}'
    for route in ['/', '/de']:
        html = artifact_path(directory, route).read_text(encoding='utf-8')
        assert 'data:image/' not in html, f'Embedded image data on {route}'
        assert len(html.encode()) < 400_000, f'Homepage HTML too large: {route}'
    assert 'og-de.jpg' in (directory / 'de.html').read_text(encoding='utf-8')
    keys = [file for file in directory.glob('*.txt') if file.stem == file.read_text().strip() and len(file.stem) == 32]
    assert len(keys) == 1, 'Missing IndexNow key file'

    german = (directory / 'de.html').read_text(encoding='utf-8')
    for expected in ['Wohin geht’s heute?', 'Fragen und Antworten', 'Bitte prüfe deine E-Mail-Adresse.', 'Deine Wünsche verstanden', 'Stationen der Seebensee-Wanderung', 'Der türkisfarbene Drachensee']:
        assert expected in german, f'Missing German landing content: {expected}'
    # Guides come in English and German pairs that name each other as language versions.
    guide_pairs = [
        ('/guides/plan-a-loop-hike', '/ratgeber/rundwanderung-planen'),
        ('/guides/check-ai-hiking-route', '/ratgeber/ki-wanderroute-pruefen'),
        ('/guides/komoot-alltrails-ai', '/ratgeber/komoot-alltrails-ki'),
    ]
    for english, german_route in guide_pairs:
        expected = {'en': ORIGIN + english, 'de': ORIGIN + german_route, 'x-default': ORIGIN + english}
        for route, language in ((english, 'en'), (german_route, 'de')):
            page = pages[route]
            assert [tag.get('lang') for tag in page.find('html')] == [language], f'Wrong language: {route}'
            alternates = {tag.get('hreflang'): tag.get('href') for tag in page.find('link', rel='alternate')}
            assert alternates == expected, f'Wrong language alternates: {route}'
            other = german_route if language == 'en' else english
            assert page.find('a', href=other), f'Missing link to the other language: {route}'
    guide_routes = {route for pair in guide_pairs for route in pair}
    assert guide_routes == {route for route in pages if route.startswith(('/guides/', '/ratgeber/'))}, 'Unpaired guide'
    assert 'href="/guides/' not in german, 'German homepage links to English guides'
    # Hubs list every guide in their language and link to each other.
    hubs = {'/guides': ('en', '/ratgeber', [english for english, _ in guide_pairs]),
            '/ratgeber': ('de', '/guides', [german_route for _, german_route in guide_pairs])}
    for hub, (language, other, listed) in hubs.items():
        page = pages[hub]
        assert [tag.get('lang') for tag in page.find('html')] == [language], f'Wrong language: {hub}'
        assert {tag.get('hreflang'): tag.get('href') for tag in page.find('link', rel='alternate')} == {
            'en': ORIGIN + '/guides', 'de': ORIGIN + '/ratgeber', 'x-default': ORIGIN + '/guides'}, f'Wrong alternates: {hub}'
        assert page.find('a', href=other), f'Missing link to the other hub: {hub}'
        assert all(page.find('a', href=route) for route in listed), f'Hub misses a guide: {hub}'
        nodes = page.nodes()
        assert [part['@id'] for part in nodes['CollectionPage']['hasPart']] == [ORIGIN + route + '#article' for route in listed]
        assert [item['item'] for item in nodes['BreadcrumbList']['itemListElement']] == [
            ORIGIN + ('/' if language == 'en' else '/de'), ORIGIN + hub], f'Wrong breadcrumbs: {hub}'
    assert pages['/'].find('a', href='/guides') and pages['/de'].find('a', href='/ratgeber'), 'Homepage misses its hub'
    # Every guide carries an Article whose headline is its H1, plus breadcrumbs back to its hub.
    sitemap_dates = {node.findtext('{*}loc'): node.findtext('{*}lastmod') for node in sitemap.findall('.//{*}url')}
    for hub, (language, _, listed) in hubs.items():
        for route in listed:
            page = pages[route]
            html = artifact_path(directory, route).read_text(encoding='utf-8')
            nodes = page.nodes()
            article = nodes['Article']
            heading = re.sub(r'<[^>]+>', '', re.search(r'<h1>(.*?)</h1>', html, re.S)[1]).strip()
            assert article['headline'] == heading, f'Article headline differs from H1: {route}'
            assert article['inLanguage'] == language and article['mainEntityOfPage'] == ORIGIN + route
            assert article['datePublished'] <= article['dateModified'] == sitemap_dates[ORIGIN + route], f'Dates: {route}'
            assert [item['item'] for item in nodes['BreadcrumbList']['itemListElement']] == [
                ORIGIN + ('/' if language == 'en' else '/de'), ORIGIN + hub, ORIGIN + route], f'Wrong breadcrumbs: {route}'
            assert page.find('a', href=hub), f'Guide does not link to its hub: {route}'
    for route in ['/', '/de']:
        assert {'WebSite', 'Organization'} <= set(pages[route].nodes()), f'Missing site identity: {route}'

    # English pages link to the English privacy policy. Only an explicitly German
    # link (the language switch on /privacy) may point to /datenschutz.
    for route, page in link_pages.items():
        if [tag.get('lang') for tag in page.find('html')] != ['en']:
            continue
        for element in page.find('a'):
            href = element.get('href') or ''
            if urlsplit(urljoin(ORIGIN + route, href)).path == '/datenschutz':
                assert element.get('lang') == 'de', f'English page links to the German privacy policy: {route}'
    # Draft-only sentences (owner to-dos) never reach the live legal pages.
    for route in ['/datenschutz', '/privacy', '/impressum', '/support']:
        html = artifact_path(directory, route).read_text(encoding='utf-8')
        assert '<mark' not in html and 'class="draft"' not in html, f'Draft markup on live page: {route}'
        for phrase in ['Projekt mit aktiver Abrechnung', 'project with active billing', 'kostenpflichtigen Zugang', 'paid tier']:
            assert phrase.lower() not in html.lower(), f'Unreleased claim "{phrase}" on live page: {route}'

    # Conditional disclosures must survive draft stripping in both languages.
    for route, required in {
        '/privacy': ('If your version includes weather', 'WeatherKit', 'Sign in with Apple',
                     '30 days', 'Profile → Account → Delete account', 'IDFV', 'Superwall processes your IP address'),
        '/datenschutz': ('Wenn deine Version Wetterdaten anbietet', 'WeatherKit', 'Mit Apple anmelden',
                         '30 Tagen', 'Profil → Konto → Konto löschen', 'IDFV', 'Superwall verarbeitet deine IP-Adresse'),
        '/support': ('Profile → Account → Delete account', 'Restore purchases', 'Cancel any App Store subscription separately',
                     'Profil → Konto → Konto löschen', 'Profil → Premium-Abo → Käufe wiederherstellen',
                     'Ein Abo musst du separat bei Apple kündigen.'),
    }.items():
        html = artifact_path(directory, route).read_text(encoding='utf-8')
        for phrase in required:
            assert phrase in html, f'Missing disclosure or support path on {route}: {phrase}'
    support = pages['/support']
    assert support.find('a', href='#de', lang='de') and support.find('h2', id='de'), 'Missing German support destination'
    assert support.find('a', href='#en', lang='en'), 'German support must link back to English'
    assert support.find('a', href='/datenschutz', lang='de'), 'German support must link to the German policy'
    contacts = [tag['href'] for tag in support.find('a') if tag.get('href', '').startswith('mailto:')]
    assert len(contacts) == 2 and len(set(contacts)) == 1, 'Support addresses must match in both languages'

    # Unknown paths get a branded page that stays out of the index.
    assert any('noindex' in tag.get('content', '') for tag in missing.find('meta', name='robots')), '404 page is indexable'
    assert not missing.find('link', rel='canonical'), '404 page has a canonical URL'
    # The invitation page carries a secret in its address: no index, no analytics, no referrer.
    text = (directory / 'ausflug.html').read_text(encoding='utf-8')
    invitation = Page(text)
    assert any('noindex' in tag.get('content', '') for tag in invitation.find('meta', name='robots')), 'Invitation page is indexable'
    assert invitation.find('meta', name='referrer', content='no-referrer'), 'Invitation page sends a referrer'
    assert not [tag for tag in invitation.find('script') if tag.get('src')], 'Invitation page loads another script'
    assert 'innerHTML' not in text, 'Names of outings are text, never markup'
    for tag in invitation.find('a') + invitation.find('img'):
        target = tag.get('href') or tag.get('src')
        assert artifact_path(directory, target).is_file(), f'Broken link on the invitation page: {target}'
    # llms.txt only points at pages that exist and are in the sitemap.
    listed = re.findall(r'\]\((https://[^)]+)\)', (directory / 'llms.txt').read_text(encoding='utf-8'))
    assert listed and set(listed) <= set(urls), 'llms.txt lists a URL outside the sitemap'
    config = json.loads((directory / 'vercel.json').read_text())
    assert any(rule['source'] == '/images/(.*)' for rule in config['headers']), 'Images are not cached'
    print(f'Checked {len(pages)} sitemap pages, canonical URLs, internal links, assets, language links, guide hubs, structured data, share images, analytics, page weight, 404 page and llms.txt.')


if __name__ == '__main__':
    check_site(Path(sys.argv[1]))
