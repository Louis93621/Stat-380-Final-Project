"""Compute the static guilloche artwork used by the report decoration.

The report embeds the result once, so the page computes no curves at load
time. The artwork lives in marked blocks of the report source:

- report/index.html: the rosette behind the headline figures and the brand
  mark, between <!-- guilloche:rosette --> and <!-- guilloche:mark --> comments;
- report/style.css: the band, corner and ground patterns as data URIs in the
  custom properties between /* guilloche:begin */ and /* guilloche:end */.

`python scripts/guilloche.py` prints the snippets. `python scripts/guilloche.py
--write` replaces the marked blocks in place; then rebuild the page with
`python analysis/report.py`.
"""

import math
import re
import sys
from pathlib import Path
from urllib.parse import quote

REPORT = Path(__file__).resolve().parent.parent / "report"


def path(points, close=True, digits=1):
    fmt = f"{{:.{digits}f}}"
    head, *rest = points
    body = " ".join(f"{fmt.format(x)} {fmt.format(y)}" for x, y in rest)
    return f"M{fmt.format(head[0])} {fmt.format(head[1])}L{body}" + ("Z" if close else "")


def hypotrochoid(big, small, offset, scale, steps_per_turn):
    """Spirograph curve: a circle of radius `small` rolling inside one of radius `big`."""
    turns = small // math.gcd(big, small)
    count = turns * steps_per_turn
    k = (big - small) / small
    return [(scale * ((big - small) * math.cos(t) + offset * math.cos(k * t)),
             scale * ((big - small) * math.sin(t) - offset * math.sin(k * t)))
            for t in (2 * math.pi * turns * i / count for i in range(count))]


def wavy_ring(radius, amplitude, lobes, steps, phase=0.0):
    """A circle whose radius follows a sine wave with `lobes` periods."""
    points = []
    for i in range(steps):
        a = 2 * math.pi * i / steps
        r = radius + amplitude * math.sin(lobes * a + phase)
        points.append((r * math.cos(a), r * math.sin(a)))
    return points


def copies(ref, count, turn, shrink=0.0):
    """Rotated (and optionally scaled) copies of one path: phase-shifted guilloche lines."""
    return "".join(
        f'<use href="#{ref}" transform="rotate({turn * i:.3f}){f" scale({1 - shrink * i:.3f})" if shrink else ""}"/>'
        for i in range(count))


def rosette():
    """Large rosette for the figures, drawn in a 400 x 400 box centred on 0."""
    defs = (f'<path id="r-web" pathLength="1" d="{path(hypotrochoid(23, 9, 12, 7.2, 40))}"/>'
            f'<path id="r-rope" pathLength="1" d="{path(wavy_ring(176, 8, 60, 480))}"/>'
            f'<path id="r-core" pathLength="1" d="{path(wavy_ring(48, 6, 30, 240))}"/>')
    body = (f'<g class="web">{copies("r-web", 3, 360 / 23 / 3)}</g>'
            f'<g class="rope">{copies("r-rope", 7, 360 / 60 / 7, 0.011)}</g>'
            f'<g class="core">{copies("r-core", 5, 360 / 30 / 5, 0.03)}</g>'
            '<circle r="194"/><circle r="198"/><circle r="22"/>')
    return f"<defs>{defs}</defs>{body}"


def band(width=240, height=96, lines=8):
    """A horizontally tiling braid of phase-shifted sine waves."""
    paths = []
    for i in range(lines):
        phase = 2 * math.pi * i / lines
        points = [(x, height / 2 + height * .4 * math.sin(4 * math.pi * x / width + phase)
                   * (.6 + .4 * math.cos(2 * math.pi * x / width)))
                  for x in range(0, width + 1, 6)]
        paths.append(path(points, close=False))
    return paths


def corner(size=34):
    """A symmetric small rosette used at the corners of engraved frames."""
    half = size / 2
    return [path([(half + x, half + y) for x, y in wavy_ring(half * .58, half * .3, 8, 96, p)])
            for p in (0, math.pi)]


def ground(size=56):
    """A faint lattice of crossing waves for the page ground."""
    lines = []
    for i in range(4):
        y0 = size * i / 4
        lines.append(path([(x, y0 + 2.2 * math.sin(2 * math.pi * x / size))
                           for x in range(0, size + 1, 4)], close=False))
    return lines


def mark():
    """Brand mark: a compact rosette for the header."""
    return [path(hypotrochoid(10, 3, 4.4, 1.9, 36)), path(wavy_ring(16.5, 1.1, 24, 144))]


def svg_uri(width, height, stroke, stroke_width, paths, fill="none"):
    body = "".join(f"<path d='{d}'/>" for d in paths)
    svg = (f"<svg xmlns='http://www.w3.org/2000/svg' width='{width}' height='{height}' fill='{fill}' "
           f"stroke='{stroke}' stroke-width='{stroke_width}'>{body}</svg>")
    return "data:image/svg+xml," + quote(svg, safe=" =:/,;'-.")


def artwork():
    """Every snippet, by name, in the form the report source uses."""
    return {
        "rosette": rosette(),
        "mark": "".join(f'<path d="{d}"/>' for d in mark()),
        "band": svg_uri(240, 96, "#c3d2c1", ".6", band()),
        "corner": svg_uri(34, 34, "#0b5a4a", ".7", corner(), fill="#f1f3ea"),
        "ground": svg_uri(56, 56, "#dde4d3", ".6", ground()),
    }


def replace_once(text, pattern, replacement, where):
    result, count = re.subn(pattern, lambda _: replacement, text, flags=re.S)
    if count != 1:
        raise SystemExit(f"Expected one marked block {pattern!r} in {where}, found {count}")
    return result


def write(art):
    html_path = REPORT / "index.html"
    html = html_path.read_text(encoding="utf-8")
    for name in ("rosette", "mark"):
        html = replace_once(html, rf"<!-- guilloche:{name} -->.*?<!-- /guilloche:{name} -->",
                            f"<!-- guilloche:{name} -->{art[name]}<!-- /guilloche:{name} -->", html_path.name)
    html_path.write_text(html, encoding="utf-8")
    css_path = REPORT / "style.css"
    css = css_path.read_text(encoding="utf-8")
    block = ("/* guilloche:begin */\n:root {\n"
             + "".join(f'  --art-{name}:url("{art[name]}");\n' for name in ("band", "corner", "ground"))
             + "}\n/* guilloche:end */")
    css = replace_once(css, r"/\* guilloche:begin \*/.*?/\* guilloche:end \*/", block, css_path.name)
    css_path.write_text(css, encoding="utf-8")


if __name__ == "__main__":
    art = artwork()
    if sys.argv[1:] == ["--write"]:
        write(art)
        print("Updated the guilloche blocks in report/index.html and report/style.css.")
    elif sys.argv[1:]:
        raise SystemExit("usage: python scripts/guilloche.py [--write]")
    else:
        for name, snippet in art.items():
            print(name.upper())
            print(snippet)
