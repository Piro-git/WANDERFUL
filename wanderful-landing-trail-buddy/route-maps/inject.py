"""Write routes_data.json into ../index.html (replaces the `const RT = ...;` line)."""
import os, re
here = os.path.dirname(os.path.abspath(__file__))
page = os.path.join(here, '..', 'index.html')
data = open(os.path.join(here, 'routes_data.json')).read()
assert '</' not in data
s = open(page).read()
s, n = re.subn(r'(?m)^  const RT = .*;$', lambda m: '  const RT = ' + data + ';', s)
assert n == 1, n
open(page, 'w').write(s)
print('updated', page)
