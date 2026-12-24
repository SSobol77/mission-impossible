#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Skies of Clans legal web pages (M8-08) from the store Markdown sources.

  gen_store_pages.py           write docs/store/web/skies-of-clans/<page>/index.html
  gen_store_pages.py --check   fail if a committed page differs from its source

The pages are self-contained HTML (inline CSS, no scripts, fonts, images or external requests), so
they can be uploaded as they are to the publisher's website: upload the folder
docs/store/web/skies-of-clans/ to the site root and the pages are served at
https://glaeron.com/skies-of-clans/privacy-policy/ and https://glaeron.com/skies-of-clans/terms/
(docs/store/publisher.md). Each "## <Language>" section of the source becomes a section with its
own lang attribute; HTML comments in the source (review notes) are not published.

Only the Markdown subset used by the sources is supported: "#"/"##" headings, paragraphs, "- "
lists, **bold**, _italic_ / *italic*, `code`, [text](url) and <https://...> links. Anything else is
an error, so a new construct cannot silently render wrong.
"""

from __future__ import annotations

import argparse
import html
import re
import sys
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
STORE = ROOT / "docs" / "store"
OUT = STORE / "web" / "skies-of-clans"


@dataclass(frozen=True)
class Page:
    source: str
    slug: str
    other_slug: str
    other_title: str


PAGES: tuple[Page, ...] = (
    Page("privacy-policy.md", "privacy-policy", "terms", "Terms of Use"),
    Page("terms-of-use.md", "terms", "privacy-policy", "Privacy Policy"),
)

LANG_TAGS: dict[str, str] = {"English": "en", "Polski": "pl"}

PUBLISHER_FOOTER = (
    "Glaeron LLC · 1209 Mountain Road Pl NE, Ste N, Albuquerque, NM 87110, United States · "
    '<a href="mailto:contact@glaeron.com">contact@glaeron.com</a> · '
    '<a href="https://glaeron.com">glaeron.com</a>'
)

CSS = """
:root { color-scheme: light dark; --fg: #1b2330; --bg: #f7f8fa; --muted: #5a6577; --accent: #1f5fbf; }
@media (prefers-color-scheme: dark) {
  :root { --fg: #e6e9ef; --bg: #11161e; --muted: #9aa5b8; --accent: #7fb0ff; }
}
* { box-sizing: border-box; }
body { margin: 0; background: var(--bg); color: var(--fg);
  font: 16px/1.6 system-ui, -apple-system, "Segoe UI", Roboto, "Noto Sans", sans-serif; }
main { max-width: 46rem; margin: 0 auto; padding: 2rem 1.25rem 3rem; }
h1 { font-size: 1.8rem; line-height: 1.25; margin: 0 0 .5rem; }
h2 { font-size: 1.3rem; margin: 2.5rem 0 .75rem; padding-top: 1rem; border-top: 1px solid var(--muted); }
nav { font-size: .95rem; margin-bottom: 1.5rem; }
nav a { margin-right: 1rem; }
a { color: var(--accent); }
code { font-family: ui-monospace, "JetBrains Mono", Menlo, Consolas, monospace; font-size: .9em;
  overflow-wrap: anywhere; }
.meta { color: var(--muted); }
footer { margin-top: 3rem; font-size: .9rem; color: var(--muted); }
""".strip()

_COMMENT = re.compile(r"<!--.*?-->", re.DOTALL)
_TOKEN = re.compile(
    r"(?P<code>`[^`]+`)"
    r"|(?P<auto><https?://[^>\s]+>)"
    r"|(?P<link>\[[^\]]+\]\([^)\s]+\))"
    r"|(?P<bold>\*\*[^*]+\*\*)"
    r"|(?P<ital>(?<![\w*])_[^_]+_(?!\w)|(?<![\w*])\*[^*]+\*(?![\w*]))"
)


class PageError(ValueError):
    """A source uses Markdown that this generator does not support."""


def inline(text: str) -> str:
    """Render the supported inline Markdown of one block to HTML."""
    out: list[str] = []
    pos = 0
    for match in _TOKEN.finditer(text):
        out.append(html.escape(text[pos : match.start()], quote=False))
        token = match.group(0)
        kind = match.lastgroup
        if kind == "code":
            out.append(f"<code>{html.escape(token[1:-1], quote=False)}</code>")
        elif kind == "auto":
            url = token[1:-1]
            out.append(f'<a href="{html.escape(url)}">{html.escape(url, quote=False)}</a>')
        elif kind == "link":
            label, url = re.fullmatch(r"\[([^\]]+)\]\(([^)\s]+)\)", token).groups()  # type: ignore[union-attr]
            if not re.match(r"(https?://|mailto:)", url):
                raise PageError(f"relative link {url!r} cannot be published")
            out.append(f'<a href="{html.escape(url)}">{inline(label)}</a>')
        elif kind == "bold":
            out.append(f"<strong>{inline(token[2:-2])}</strong>")
        else:
            out.append(f"<em>{inline(token[1:-1])}</em>")
        pos = match.end()
    rest = text[pos:]
    if re.search(r"(\*\*|`|\[[^\]]*\]\()", rest):
        raise PageError(f"unsupported or unbalanced inline Markdown in: {text!r}")
    out.append(html.escape(rest, quote=False))
    return "".join(out)


def _blocks(markdown: str) -> list[list[str]]:
    blocks: list[list[str]] = []
    current: list[str] = []
    for line in markdown.splitlines():
        if line.strip():
            current.append(line.rstrip())
        elif current:
            blocks.append(current)
            current = []
    if current:
        blocks.append(current)
    return blocks


def _render_block(lines: list[str]) -> str:
    first = lines[0]
    if first.startswith("- "):
        items: list[str] = []
        for line in lines:
            if line.startswith("- "):
                items.append(line[2:].strip())
            elif line.startswith("  ") and items:
                items[-1] += " " + line.strip()
            else:
                raise PageError(f"list item expected: {line!r}")
        return "<ul>\n" + "".join(f"<li>{inline(item)}</li>\n" for item in items) + "</ul>"
    if re.match(r"(#{3,}|>|\d+\.|\||```)", first):
        raise PageError(f"unsupported block: {first!r}")
    return f"<p>{inline(' '.join(line.strip() for line in lines))}</p>"


def parse(markdown: str) -> tuple[str, str, list[tuple[str, str, list[list[str]]]]]:
    """Split a source into its title, intro HTML and (language name, tag, blocks) sections."""
    text = _COMMENT.sub("", markdown)
    title_match = re.match(r"# (.+)\n", text)
    if not title_match:
        raise PageError("source must start with '# <title>'")
    title = title_match.group(1).strip()
    body = text[title_match.end() :]
    parts = re.split(r"^## (.+)$", body, flags=re.MULTILINE)
    intro = "\n".join(_render_block(block) for block in _blocks(parts[0]))
    sections: list[tuple[str, str, list[list[str]]]] = []
    for index in range(1, len(parts), 2):
        name = parts[index].strip()
        if name not in LANG_TAGS:
            raise PageError(f"section '## {name}' is not a language in LANG_TAGS")
        sections.append((name, LANG_TAGS[name], _blocks(parts[index + 1])))
    if [name for name, _, _ in sections] != list(LANG_TAGS):
        raise PageError(f"expected sections {list(LANG_TAGS)} in this order")
    return title, intro, sections


def render(page: Page, markdown: str) -> str:
    title, intro, sections = parse(markdown)
    nav = " ".join(f'<a href="#{tag}">{html.escape(name)}</a>' for name, tag, _ in sections)
    nav += f' <a href="../{page.other_slug}/">{html.escape(page.other_title)}</a>'
    body: list[str] = []
    for name, tag, blocks in sections:
        body.append(f'<section id="{tag}" lang="{tag}">\n<h2>{html.escape(name)}</h2>')
        body.extend(_render_block(block) for block in blocks)
        body.append("</section>")
    intro_html = f'<div class="meta">\n{intro}\n</div>\n' if intro else ""
    return (
        "<!DOCTYPE html>\n"
        '<html lang="en">\n<head>\n<meta charset="utf-8">\n'
        '<meta name="viewport" content="width=device-width, initial-scale=1">\n'
        f"<title>{html.escape(title)}</title>\n"
        f'<link rel="canonical" href="https://glaeron.com/skies-of-clans/{page.slug}/">\n'
        f"<style>\n{CSS}\n</style>\n</head>\n<body>\n<main>\n"
        f"<h1>{html.escape(title)}</h1>\n{intro_html}<nav>{nav}</nav>\n"
        + "\n".join(body)
        + f"\n<footer>{PUBLISHER_FOOTER}</footer>\n</main>\n"
        f"<!-- Generated by tools/gen_store_pages.py from docs/store/{page.source}; do not edit. -->\n"
        "</body>\n</html>\n"
    )


def build() -> dict[Path, str]:
    return {
        OUT / page.slug / "index.html": render(page, (STORE / page.source).read_text(encoding="utf-8"))
        for page in PAGES
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="compare instead of writing")
    args = parser.parse_args(argv)
    try:
        pages = build()
    except PageError as error:
        print(f"gen_store_pages: {error}", file=sys.stderr)
        return 1
    stale = 0
    for path, content in pages.items():
        rel = path.relative_to(ROOT)
        if args.check:
            if not path.exists() or path.read_text(encoding="utf-8") != content:
                print(f"stale: {rel} (run python3 tools/gen_store_pages.py)", file=sys.stderr)
                stale += 1
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content, encoding="utf-8")
            print(f"wrote {rel}")
    if args.check:
        print(f"gen_store_pages: {len(pages) - stale}/{len(pages)} pages up to date")
    return 1 if stale else 0


if __name__ == "__main__":
    sys.exit(main())
