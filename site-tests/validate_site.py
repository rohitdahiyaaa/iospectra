"""Dependency-free checks for the static GitHub Pages site."""

from html.parser import HTMLParser
from pathlib import Path
import xml.etree.ElementTree as ET


ROOT = Path(__file__).resolve().parents[1]


class SiteParser(HTMLParser):
    def __init__(self):
        super().__init__()
        self.ids = set()
        self.links = []
        self.titles = 0
        self.text = []

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if "id" in attrs:
            self.ids.add(attrs["id"])
        if tag == "title":
            self.titles += 1
        self.links.extend(attrs[key] for key in ("href", "src") if key in attrs)

    def handle_data(self, data):
        self.text.append(data)


html = (ROOT / "index.html").read_text(encoding="utf-8")
css = (ROOT / "assets" / "site.css").read_text(encoding="utf-8")
workflow = (ROOT / ".github" / "workflows" / "pages.yml").read_text(encoding="utf-8")
parser = SiteParser()
parser.feed(html)
parser.close()

assert parser.titles == 1, "Expected exactly one document title"
assert not [link for link in parser.links if link.startswith("#") and link[1:] not in parser.ids], "Broken in-page link"
local_assets = [link for link in parser.links if link.startswith("assets/")]
assert not [asset for asset in local_assets if not (ROOT / asset).is_file()], "Missing local asset"
ET.parse(ROOT / "assets" / "mark.svg")
ET.parse(ROOT / "assets" / "social-card.svg")
png = (ROOT / "assets" / "social-card.png").read_bytes()
assert png[:8] == b"\x89PNG\r\n\x1a\n" and png[16:24] == bytes.fromhex("000004b000000276"), "Social preview must be a 1200x630 PNG"
assert "max-width:600px" in css, "Missing mobile layout breakpoint"
assert "prefers-reduced-motion" in css, "Missing reduced-motion handling"
assert "fonts.googleapis.com" not in css, "Site must not request remote fonts"
for expected in ("pages: write", "id-token: write", "actions/deploy-pages@v4", "path: _site", "cp index.html _site/"):
    assert expected in workflow, f"Missing Pages deployment setting: {expected}"
visible_text = " ".join(parser.text).lower()
for expected in ("v0.1.0-alpha.1", "matched", "changed", "not yet validated", "apache-2.0", "download release", "view on github"):
    assert expected in visible_text, f"Missing required factual content: {expected}"

print(f"PASS: HTML parsed; {len(parser.links)} links; {len(local_assets)} local assets; fragments and SVG assets validated; responsive CSS and required content present.")
