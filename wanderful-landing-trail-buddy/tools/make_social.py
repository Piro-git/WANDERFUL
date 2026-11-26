"""Render the share images (Open Graph, 1200x630) and the square logo with Playwright and Chrome.

Run on a Mac from wanderful-landing-trail-buddy: python3 tools/make_social.py
The JPEG/PNG output in social/ is checked in, so the site build needs no browser.
"""
from pathlib import Path
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent.parent
SOCIAL = HERE / 'social'

CARDS = {
    'en': {
        'EYEBROW': 'AI hiking route planner for iPhone',
        'HEADLINE': 'Your perfect day outside. <em>Planned</em> for you.',
        'LEAD': 'Describe your hike in one sentence. Get a route mapped on real paths.',
        'PILL': 'Coming soon to iPhone',
    },
    'de': {
        'EYEBROW': 'KI-Routenplaner fürs iPhone',
        'HEADLINE': 'Dein nächster Tag draußen. <em>Ganz einfach</em> geplant.',
        'LEAD': 'Beschreibe deine Tour in einem Satz. Wanderful plant die Route auf echten Wegen.',
        'PILL': 'Bald fürs iPhone',
    },
}

LOGO = '''<!doctype html><html><head><style>html,body{margin:0;width:512px;height:512px;overflow:hidden}svg{display:block;width:512px;height:512px}</style></head>
<body><svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><rect width="24" height="24" fill="#e2f3ea"/>
<g fill="none" stroke="#1f2b25" stroke-width="1.7" stroke-linejoin="round" stroke-linecap="round"><circle cx="18" cy="6" r="2.4" fill="#ffd66b"/>
<path d="M2.5 19.5 9 9.2l3.6 5.1 2.6-3.6 6.3 8.8Z" fill="#9fcfb7"/><path d="m9 9.2-1.9 3 1.5-.5 1.2 1 1-1.3Z" fill="#ffffff" stroke-width="1.3"/></g></svg></body></html>'''


def screenshot(html_path, png_path, width, height):
    # Playwright drives the installed Chrome, so the viewport is exactly the image size.
    subprocess.run([
        'npx', '--yes', 'playwright@1.58.2', 'screenshot', '--channel', 'chrome',
        f'--viewport-size={width},{height}', '--wait-for-timeout=500', html_path.as_uri(), str(png_path),
    ], check=True, capture_output=True)


def main():
    template = (SOCIAL / 'card.html').read_text(encoding='utf-8')
    with tempfile.TemporaryDirectory(dir=SOCIAL) as work:
        work = Path(work)
        for language, values in CARDS.items():
            page = template.replace('{{LANG}}', language).replace('../site/fonts/', '../../site/fonts/')
            for key, value in values.items():
                page = page.replace('{{' + key + '}}', value)
            assert '{{' not in page
            html = work / f'card-{language}.html'
            html.write_text(page, encoding='utf-8')
            png = work / f'card-{language}.png'
            screenshot(html, png, 1200, 630)
            subprocess.run(['sips', '-s', 'format', 'jpeg', '-s', 'formatOptions', '86', str(png), '--out',
                            str(SOCIAL / f'og-{language}.jpg')], check=True, capture_output=True)
        logo = work / 'logo.html'
        logo.write_text(LOGO, encoding='utf-8')
        screenshot(logo, SOCIAL / 'logo-512.png', 512, 512)
    for name in ('og-en.jpg', 'og-de.jpg', 'logo-512.png'):
        print(SOCIAL / name, (SOCIAL / name).stat().st_size, 'bytes')


if __name__ == '__main__':
    main()
