"""ビルド後の4ページと、P-03 の下書きとの一致を標準ライブラリだけで検証する。"""
from html.parser import HTMLParser
from pathlib import Path
import re
import unittest

WEB = Path(__file__).resolve().parents[1]
DRAFT = (WEB.parent / 'results/P-03.md').read_text()
PAGES = {'': '電信出口', 'terms': '利用規約 | 電信出口',
         'privacy': 'プライバシーポリシー | 電信出口', 'support': 'サポート | 電信出口'}


class MainText(HTMLParser):
    def __init__(self, html):
        super().__init__()
        self.in_main = False
        self.text = []
        self.feed(html)

    def handle_starttag(self, tag, attrs):
        if tag == 'main':
            self.in_main = True

    def handle_endtag(self, tag):
        if tag == 'main':
            self.in_main = False

    def handle_data(self, data):
        if self.in_main:
            self.text.append(data)


def html(slug):
    return (WEB / 'dist' / slug / 'index.html').read_text()


def compact(text):
    return re.sub(r'\s+', '', text)


class Pages(unittest.TestCase):
    def test_tables(self):
        self.assertEqual(html('privacy').count('<table>'), 4)
        self.assertIn('<th>', html('privacy'))
        self.assertIn('<td>', html('privacy'))

    def test_home(self):
        self.assertEqual(compact(''.join(MainText(html('')).text)),
                         '電信出口利用規約プライバシーポリシーサポート')
        self.assertEqual(re.findall(r'href="(/[^"]*)"', html('')),
                         ['/terms/', '/privacy/', '/support/'])


def document_check(slug, title):
    def check(self):
        page = html(slug)
        self.assertIn('<html lang="ja">', page)
        self.assertIn(f'<title>{title}</title>', page)
        self.assertIn('name="viewport"', page)
        self.assertNotIn('<script', page.lower())
        self.assertNotRegex(page, r'\son\w+=')
    return check


def source_check(slug, body):
    def check(self):
        copied = (WEB / 'src/pages' / f'{slug}.md').read_bytes().split(b'---\n', 2)[2]
        self.assertEqual(copied, body.encode())
    return check


def rendered_check(slug, body):
    def check(self):
        # 下書きの Markdown 記号だけを除き、HTML の main の文字列と比較する。
        text = re.sub(r'^\|[\s|:-]+\|\s*$', '', body, flags=re.M)
        text = re.sub(r'^#{1,6} |^\s*- ', '', text, flags=re.M)
        text = re.sub(r'\[([^]]+)\]\([^)]+\)', r'\1', text)
        text = text.replace('**', '').replace('|', '')
        self.assertEqual(compact(''.join(MainText(html(slug)).text)), compact(text))
    return check


for slug, title in PAGES.items():
    setattr(Pages, f'test_document_{slug or "home"}', document_check(slug, title))
for number, slug in enumerate(('terms', 'privacy', 'support'), 1):
    body = re.search(rf'### 3-{number}\..*?```markdown\n(.*?)```', DRAFT, re.S).group(1)
    setattr(Pages, f'test_source_{slug}', source_check(slug, body))
    setattr(Pages, f'test_rendered_{slug}', rendered_check(slug, body))

if __name__ == '__main__':
    unittest.main(verbosity=2)
