"""Check the generated pages, sitemap, internal links, and language alternates."""

from html.parser import HTMLParser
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
        self.feed(text)

    def handle_starttag(self, tag, attributes):
        self.tags.append((tag, dict(attributes)))
        if tag == 'title':
            self.in_title = True
            self.titles.append('')

    def handle_endtag(self, tag):
        if tag == 'title':
            self.in_title = False

    def handle_data(self, text):
        if self.in_title:
            self.titles[-1] += text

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
        for file in directory.rglob('*.html')
    }, 'The sitemap and generated pages differ'
    for route, page in pages.items():
        for tag, attribute in [('a', 'href'), ('img', 'src'), ('link', 'href')]:
            for element in page.find(tag):
                if not element.get(attribute):
                    continue
                link = urlsplit(urljoin(ORIGIN + route, element[attribute]))
                if link.netloc != DOMAIN:
                    continue
                path = artifact_path(directory, link.path)
                assert path.is_file(), f'Broken internal link from {route}: {element[attribute]}'
                if link.fragment and link.path in pages:
                    assert any(values.get('id') == unquote(link.fragment) for _, values in pages[link.path].tags), (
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
    shared = ['/', '/de'] + [route for route in pages if route.startswith(('/guides/', '/ratgeber/'))]
    for route in shared:
        page = pages[route]
        images = [tag.get('content', '') for tag in page.find('meta', property='og:image')]
        assert len(images) == 1 and images[0].startswith(ORIGIN + '/images/'), f'Missing share image: {route}'
        assert artifact_path(directory, urlsplit(images[0]).path).is_file(), f'Share image file missing: {route}'
        assert [tag.get('content') for tag in page.find('meta', property='og:url')] == [ORIGIN + route], f'Wrong og:url: {route}'
        assert [tag.get('content') for tag in page.find('meta', name='twitter:card')] == ['summary_large_image'], f'Wrong card: {route}'
    for route in pages:
        assert pages[route].find('script', src='/_vercel/insights/script.js'), f'Missing analytics: {route}'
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
    print(f'Checked {len(pages)} sitemap pages, canonical URLs, internal links, assets, language links, share images, analytics and page weight.')


if __name__ == '__main__':
    check_site(Path(sys.argv[1]))
