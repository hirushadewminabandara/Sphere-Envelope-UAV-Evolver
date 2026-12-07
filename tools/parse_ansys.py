import re

html = open('ansys_page.html', encoding='utf-8', errors='ignore').read()
links = re.findall(r'href=["\']([^"\']*(?:download|\.zip|student|installer|sheerid|login)[^"\']*)["\']', html, re.I)
for l in sorted(set(links)):
    print(l)
