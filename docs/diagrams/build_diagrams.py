#!/usr/bin/env python3
"""Build the animated SVG diagrams used in the README.

Writes docs/images/<name>-dark.svg and docs/images/<name>-light.svg for:
current-state, solution, architecture, pipeline.

Animation uses SMIL (<animate>, <animateMotion>), which GitHub renders
inside <img>. Moving decorations carry class="motion" and are hidden when
the viewer asks for reduced motion. All content is readable with no
animation at all.

Usage:
    python3 docs/diagrams/build_diagrams.py
Standard library only.
"""

from __future__ import annotations

import pathlib
from xml.sax.saxutils import escape

OUT = pathlib.Path(__file__).resolve().parent.parent / "images"

SANS = '-apple-system, BlinkMacSystemFont, "Segoe UI", Helvetica, Arial, sans-serif'
MONO = "ui-monospace, SFMono-Regular, Menlo, Consolas, monospace"

THEMES = {
    "dark": {
        "bg": "#0D1117", "card": "#161B22", "stroke": "#30363D", "text": "#E6EDF3",
        "muted": "#7D8590", "accent": "#2F81F7", "green": "#3FB950", "purple": "#A371F7",
        "red": "#F85149", "amber": "#D29922", "tint": 0.16,
    },
    "light": {
        "bg": "#FFFFFF", "card": "#F6F8FA", "stroke": "#D1D9E0", "text": "#1F2328",
        "muted": "#59636E", "accent": "#0969DA", "green": "#1A7F37", "purple": "#8250DF",
        "red": "#CF222E", "amber": "#9A6700", "tint": 0.10,
    },
}


def e(text: str) -> str:
    return escape(text, {'"': "&quot;"})


def kt(*times: float) -> str:
    """keyTimes string. Always starts at 0 and ends at 1."""
    values = [0.0, *times, 1.0]
    for a, b in zip(values, values[1:]):
        if b < a:
            raise ValueError(f"keyTimes not increasing: {values}")
    return ";".join(f"{v:.4f}".rstrip("0").rstrip(".") if v not in (0, 1) else str(int(v)) for v in values)


class Svg:
    def __init__(self, width: int, height: int, theme: str, title: str, desc: str):
        self.w, self.h = width, height
        self.c = THEMES[theme]
        self.title, self.desc = title, desc
        self.parts: list[str] = []
        self._markers: dict[str, str] = {}

    def add(self, s: str) -> None:
        self.parts.append(s)

    # ---- primitives -------------------------------------------------------

    def rect(self, x, y, w, h, fill=None, stroke=None, rx=10, dash=False, sw=1.2, opacity=None, cls=""):
        fill = fill or self.c["card"]
        stroke = stroke or self.c["stroke"]
        d = ' stroke-dasharray="6 5"' if dash else ""
        o = f' opacity="{opacity}"' if opacity is not None else ""
        c = f' class="{cls}"' if cls else ""
        self.add(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{rx}" fill="{fill}" stroke="{stroke}" stroke-width="{sw}"{d}{o}{c}/>')

    def text(self, x, y, s, size=13, color=None, weight=400, anchor="start", mono=False, italic=False):
        color = color or self.c["text"]
        fam = "m" if mono else "s"
        st = ' font-style="italic"' if italic else ""
        self.add(f'<text x="{x}" y="{y}" class="{fam}" font-size="{size}" font-weight="{weight}" fill="{color}" text-anchor="{anchor}"{st}>{e(s)}</text>')

    def line(self, d, color=None, sw=1.6, dash=False, arrow=True, opacity=None):
        color = color or self.c["muted"]
        m = f' marker-end="url(#arrow-{self.marker(color)})"' if arrow else ""
        da = ' stroke-dasharray="5 5"' if dash else ""
        o = f' opacity="{opacity}"' if opacity is not None else ""
        self.add(f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{sw}"{da}{m}{o} stroke-linecap="round" stroke-linejoin="round"/>')

    def marker(self, color: str) -> str:
        key = color.lstrip("#")
        self._markers[key] = color
        return key

    def tint(self, color: str) -> str:
        return f'{color}" fill-opacity="{self.c["tint"]}'

    def pill(self, x, y, w, h, label, color, mono=False, size=12, filled=True, weight=600):
        self.add(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{h/2}" fill="{color}" fill-opacity="{self.c["tint"] if filled else 0}" stroke="{color}" stroke-width="1.2"/>')
        self.text(x + w / 2, y + h / 2 + size * 0.36, label, size=size, color=color, weight=weight, anchor="middle", mono=mono)

    # ---- motion -----------------------------------------------------------

    def packet(self, path, color, dur, begin=0.0, r=4.5, key_points=None, key_times=None):
        """A dot that travels along a path, forever.

        `begin` is a phase offset. It is written as a negative begin time so
        the dot is already on its path at t=0 instead of waiting at (0,0).
        """
        begin = -begin if begin else 0
        extra = ""
        if key_points:
            extra = f' keyPoints="{key_points}" keyTimes="{key_times}" calcMode="linear"'
        self.add(
            f'<g class="motion"><circle r="{r}" fill="{color}">'
            f'<animateMotion dur="{dur}s" begin="{begin}s" repeatCount="indefinite" path="{path}"{extra}/>'
            f'</circle><circle r="{r*2.2}" fill="{color}" opacity="0.18">'
            f'<animateMotion dur="{dur}s" begin="{begin}s" repeatCount="indefinite" path="{path}"{extra}/>'
            f"</circle></g>"
        )

    def pulse(self, cx, cy, color, begin=0.0, dur=2.0, r0=5, r1=16):
        """Expanding ring that marks a problem or an active point."""
        begin = -begin if begin else 0
        self.add(
            f'<g class="motion"><circle cx="{cx}" cy="{cy}" r="{r0}" fill="none" stroke="{color}" stroke-width="2">'
            f'<animate attributeName="r" values="{r0};{r1}" keyTimes="0;1" dur="{dur}s" begin="{begin}s" repeatCount="indefinite"/>'
            f'<animate attributeName="opacity" values="0.9;0" keyTimes="0;1" dur="{dur}s" begin="{begin}s" repeatCount="indefinite"/>'
            f"</circle></g>"
        )
        self.add(f'<circle cx="{cx}" cy="{cy}" r="{r0}" fill="{color}"/>')

    def glow(self, x, y, w, h, color, cycle, on, off, rx=10, sw=2.4):
        """Outline that lights up between fractions `on` and `off` of a cycle."""
        a, b = max(on, 0.0001), min(off, 0.9998)
        self.add(
            f'<rect class="motion" x="{x}" y="{y}" width="{w}" height="{h}" rx="{rx}" fill="none" stroke="{color}" stroke-width="{sw}" opacity="0">'
            f'<animate attributeName="opacity" values="0;0;1;1;0;0" keyTimes="{kt(max(a-0.0001,0.00005), a, b, min(b+0.03, 0.9999))}" dur="{cycle}s" repeatCount="indefinite"/>'
            f"</rect>"
        )

    def dash_flow(self, d, color, dur=1.2, sw=1.8, dash="4 8"):
        """Marching-ants overlay on top of a static line."""
        self.add(
            f'<path class="motion" d="{d}" fill="none" stroke="{color}" stroke-width="{sw}" stroke-dasharray="{dash}" stroke-linecap="round">'
            f'<animate attributeName="stroke-dashoffset" values="24;0" keyTimes="0;1" dur="{dur}s" repeatCount="indefinite"/>'
            f"</path>"
        )

    # ---- icons (simple original shapes) -----------------------------------

    def icon_person(self, x, y, color, s=1.0):
        self.add(f'<g transform="translate({x},{y}) scale({s})" fill="none" stroke="{color}" stroke-width="1.8">'
                 f'<circle cx="12" cy="8" r="5"/><path d="M2 26 C2 17 22 17 22 26"/></g>')

    def icon_browser(self, x, y, color, s=1.0):
        self.add(f'<g transform="translate({x},{y}) scale({s})" fill="none" stroke="{color}" stroke-width="1.8">'
                 f'<rect x="1" y="2" width="30" height="22" rx="3"/><path d="M1 8 H31"/>'
                 f'<circle cx="5" cy="5" r="0.8" fill="{color}"/><circle cx="8.5" cy="5" r="0.8" fill="{color}"/>'
                 f'<path d="M12 17 l3 3 l7 -8" stroke-width="1.6"/></g>')

    def icon_cursor(self, x, y, color):
        self.add(f'<path transform="translate({x},{y})" d="M0 0 L0 14 L4 10 L7 16 L9 15 L6 9 L11 9 Z" fill="{color}"/>')

    def icon_branch(self, x, y, color):
        self.add(f'<g transform="translate({x},{y})" fill="none" stroke="{color}" stroke-width="1.8">'
                 f'<circle cx="5" cy="4" r="3"/><circle cx="5" cy="22" r="3"/><circle cx="19" cy="9" r="3"/>'
                 f'<path d="M5 7 V19 M19 12 C19 17 5 15 5 19"/></g>')

    def icon_check(self, x, y, color, r=9):
        self.add(f'<g transform="translate({x},{y})"><circle r="{r}" fill="{color}" fill-opacity="0.15" stroke="{color}" stroke-width="1.6"/>'
                 f'<path d="M{-r*0.45} 0 l{r*0.3} {r*0.35} l{r*0.6} {-r*0.7}" fill="none" stroke="{color}" stroke-width="1.8" stroke-linecap="round"/></g>')

    def icon_cross(self, x, y, color, r=9):
        q = r * 0.38
        self.add(f'<g transform="translate({x},{y})"><circle r="{r}" fill="{color}" fill-opacity="0.15" stroke="{color}" stroke-width="1.6"/>'
                 f'<path d="M{-q} {-q} L{q} {q} M{q} {-q} L{-q} {q}" stroke="{color}" stroke-width="1.8" stroke-linecap="round"/></g>')

    def icon_shield(self, x, y, color, s=1.0):
        self.add(f'<g transform="translate({x},{y}) scale({s})" fill="none" stroke="{color}" stroke-width="1.8">'
                 f'<path d="M12 1 L22 5 V12 C22 19 17 23 12 25 C7 23 2 19 2 12 V5 Z"/><path d="M7 13 l3.5 3.5 l7 -7"/></g>')

    def icon_key(self, x, y, color, s=1.0):
        self.add(f'<g transform="translate({x},{y}) scale({s})" fill="none" stroke="{color}" stroke-width="1.8">'
                 f'<circle cx="7" cy="12" r="5.5"/><path d="M12.5 12 H25 M21 12 V17 M25 12 V16"/></g>')

    def icon_logs(self, x, y, color, s=1.0):
        self.add(f'<g transform="translate({x},{y}) scale({s})" fill="none" stroke="{color}" stroke-width="1.8">'
                 f'<rect x="1" y="1" width="24" height="24" rx="3"/><path d="M6 19 V13 M11 19 V8 M16 19 V11 M21 19 V6"/></g>')

    def icon_db(self, x, y, color, s=1.0):
        self.add(f'<g transform="translate({x},{y}) scale({s})" fill="none" stroke="{color}" stroke-width="1.8">'
                 f'<ellipse cx="12" cy="5" rx="10" ry="4"/><path d="M2 5 V21 C2 26 22 26 22 21 V5 M2 13 C2 18 22 18 22 13"/></g>')

    def icon_gear(self, x, y, color, s=1.0):
        self.add(f'<g transform="translate({x},{y}) scale({s})" fill="none" stroke="{color}" stroke-width="1.8">'
                 f'<circle cx="12" cy="12" r="4"/><path d="M12 1 V5 M12 19 V23 M1 12 H5 M19 12 H23 M4.2 4.2 L7 7 M17 17 L19.8 19.8 M4.2 19.8 L7 17 M17 7 L19.8 4.2"/></g>')

    def icon_id(self, x, y, color, s=1.0):
        self.add(f'<g transform="translate({x},{y}) scale({s})" fill="none" stroke="{color}" stroke-width="1.8">'
                 f'<rect x="1" y="3" width="26" height="20" rx="3"/><circle cx="9" cy="11" r="3"/><path d="M4 19 C4 15 14 15 14 19 M17 9 H24 M17 13 H24 M17 17 H22"/></g>')

    def icon_vnet(self, x, y, color, s=1.0):
        self.add(f'<g transform="translate({x},{y}) scale({s})" fill="none" stroke="{color}" stroke-width="1.8">'
                 f'<path d="M7 4 L1 12 L7 20 M21 4 L27 12 L21 20"/><circle cx="9" cy="12" r="1.6" fill="{color}"/>'
                 f'<circle cx="14" cy="12" r="1.6" fill="{color}"/><circle cx="19" cy="12" r="1.6" fill="{color}"/></g>')

    def icon_coin(self, x, y, color, s=1.0):
        self.add(f'<g transform="translate({x},{y}) scale({s})" fill="none" stroke="{color}" stroke-width="1.8">'
                 f'<circle cx="12" cy="12" r="11"/><path d="M15.5 8 C14 6.5 8.5 6.5 8.5 9.5 C8.5 12.5 15.5 11.5 15.5 14.5 C15.5 17.5 10 17.5 8.5 16 M12 4.5 V7 M12 17 V19.5"/></g>')

    def icon_lock(self, x, y, color, s=1.0):
        self.add(f'<g transform="translate({x},{y}) scale({s})" fill="none" stroke="{color}" stroke-width="1.8">'
                 f'<rect x="2" y="10" width="18" height="13" rx="2"/><path d="M6 10 V6 C6 1 16 1 16 6 V10"/><circle cx="11" cy="16.5" r="1.6" fill="{color}"/></g>')

    def icon_warn(self, x, y, color, s=1.0):
        self.add(f'<g transform="translate({x},{y}) scale({s})" fill="none" stroke="{color}" stroke-width="1.8">'
                 f'<path d="M12 2 L23 22 H1 Z" stroke-linejoin="round"/><path d="M12 9 V15"/><circle cx="12" cy="18.5" r="0.9" fill="{color}"/></g>')

    # ---- output -----------------------------------------------------------

    def render(self) -> str:
        c = self.c
        markers = "".join(
            f'<marker id="arrow-{k}" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse">'
            f'<path d="M0 0 L10 5 L0 10 z" fill="{v}"/></marker>'
            for k, v in sorted(self._markers.items())
        )
        style = (
            f".s{{font-family:{SANS};}}"
            f".m{{font-family:{MONO};}}"
            "@media (prefers-reduced-motion: reduce){.motion{display:none;}}"
        )
        head = (
            f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {self.w} {self.h}" width="{self.w}" height="{self.h}" '
            f'role="img" aria-labelledby="t d">'
            f'<title id="t">{e(self.title)}</title><desc id="d">{e(self.desc)}</desc>'
            f"<style>{style}</style><defs>{markers}</defs>"
            f'<rect width="{self.w}" height="{self.h}" rx="14" fill="{c["bg"]}" stroke="{c["stroke"]}"/>'
        )
        return head + "\n".join(self.parts) + "</svg>\n"


def header(s: Svg, kicker: str, title: str, sub: str) -> None:
    c = s.c
    s.text(40, 44, kicker.upper(), size=12, color=c["accent"], weight=700)
    s.text(40, 72, title, size=22, color=c["text"], weight=700)
    s.text(40, 96, sub, size=13.5, color=c["muted"])


# ---------------------------------------------------------------------------
# a) current state
# ---------------------------------------------------------------------------

def current_state(theme: str) -> str:
    s = Svg(1200, 640, theme, "Current state: environments built by hand",
            "Three teams build Azure environments in the portal by hand. Each environment ends up different: "
            "overlapping address ranges, missing tags, public endpoints, and no record of who changed what.")
    c = s.c
    header(s, "Scenario · today", "Every team builds its own environment by hand",
           "Same request, three different results. Problems are marked in red.")

    # Teams
    teams = [("App team A", "needs a dev environment"), ("App team B", "needs a test environment"), ("Ops on call", "fixes prod at 2 a.m.")]
    ty = [140, 250, 360]
    for (name, note), y in zip(teams, ty):
        s.rect(40, y, 220, 80)
        s.icon_person(58, y + 24, c["muted"])
        s.text(96, y + 36, name, size=15, weight=600)
        s.text(96, y + 56, note, size=12.5, color=c["muted"])

    # Portal
    px, py, pw, ph = 380, 205, 230, 170
    s.rect(px, py, pw, ph)
    s.icon_browser(px + 99, py + 26, c["accent"], 1.0)
    s.text(px + pw / 2, py + 86, "Azure portal", size=16, weight=600, anchor="middle")
    s.text(px + pw / 2, py + 108, "manual clicks", size=12.5, color=c["muted"], anchor="middle")
    s.text(px + pw / 2, py + 126, "no review, no history", size=12.5, color=c["muted"], anchor="middle")
    s.pill(px + 40, py + 138, pw - 80, 22, "different every time", c["amber"], size=11.5)

    # Environments
    envs = [
        ("Environment 1 · dev", [("VNet 10.0.0.0/16", "ok"), ("Key Vault open to the internet", "bad"), ("No tags", "bad")]),
        ("Environment 2 · test", [("VNet 10.0.0.0/16 (overlaps env 1)", "bad"), ("Key Vault without purge protection", "bad"), ("Tag: owner only", "warn")]),
        ("Environment 3 · prod", [("VNet 172.16.0.0/20", "ok"), ("VM with a public IP", "bad"), ("Changed in portal, not recorded", "bad")]),
    ]
    ex, ew, eh = 740, 420, 112
    ey = [120, 245, 370]
    problem_points = []
    for (title, rows), y in zip(envs, ey):
        s.rect(ex, y, ew, eh)
        s.text(ex + 18, y + 26, title, size=14.5, weight=600)
        for i, (row, state) in enumerate(rows):
            ry = y + 50 + i * 22
            if state == "ok":
                s.icon_check(ex + 28, ry - 4, c["green"], r=7)
                s.text(ex + 44, ry, row, size=12.5, color=c["text"])
            elif state == "warn":
                s.icon_warn(ex + 21, ry - 11, c["amber"], 0.6)
                s.text(ex + 44, ry, row, size=12.5, color=c["text"])
            else:
                s.icon_cross(ex + 28, ry - 4, c["red"], r=7)
                s.text(ex + 44, ry, row, size=12.5, color=c["text"])
                problem_points.append((ex + ew - 24, ry - 4))

    # Paths: teams -> portal -> environments
    team_paths = []
    for y in ty:
        d = f"M260 {y+40} C320 {y+40} 320 {py+ph/2} {px} {py+ph/2}"
        s.line(d, color=c["stroke"], arrow=True)
        team_paths.append(d)
    env_paths = []
    for y in ey:
        d = f"M{px+pw} {py+ph/2} C{px+pw+60} {py+ph/2} {ex-60} {y+eh/2} {ex} {y+eh/2}"
        s.line(d, color=c["stroke"], arrow=True)
        env_paths.append(d)

    # Clicks travelling (amber = manual change)
    for i, d in enumerate(team_paths):
        s.packet(d, c["amber"], dur=3.0, begin=i * 1.0)
    for i, d in enumerate(env_paths):
        s.packet(d, c["amber"], dur=3.0, begin=1.5 + i * 1.0)

    # Red pulses on each problem
    for i, (x, y) in enumerate(problem_points):
        s.pulse(x, y, c["red"], begin=i * 0.35, dur=2.1, r0=4, r1=13)

    # Business impact strip
    s.text(40, 524, "What this costs the business", size=14, weight=700)
    impacts = [
        ("Drift", "environments differ, so a fix in", "test does not prove prod"),
        ("Missing tags", "nobody can say who owns", "a resource or who pays for it"),
        ("Public endpoints", "secrets and VMs reachable", "from the internet"),
        ("No audit trail", "auditors ask who changed what;", "there is no answer"),
    ]
    iw, gap = 272, 12
    cycle = 8.0
    for i, (t, l1, l2) in enumerate(impacts):
        x = 40 + i * (iw + gap)
        s.rect(x, 540, iw, 78, stroke=c["red"])
        s.add(f'<rect x="{x}" y="540" width="{iw}" height="78" rx="10" fill="{c["red"]}" fill-opacity="{c["tint"]*0.6}"/>')
        s.icon_warn(x + 14, 552, c["red"], 0.8)
        s.text(x + 42, 568, t, size=14, weight=700, color=c["red"])
        s.text(x + 14, 590, l1, size=12, color=c["text"])
        s.text(x + 14, 607, l2, size=12, color=c["text"])
        s.glow(x - 3, 537, iw + 6, 84, c["red"], cycle, i * 0.25, i * 0.25 + 0.2, rx=12)
    return s.render()


# ---------------------------------------------------------------------------
# b) solution
# ---------------------------------------------------------------------------

def solution(theme: str) -> str:
    s = Svg(1200, 640, theme, "Solution: every change goes through a pull request",
            "An engineer changes Terraform code and opens a pull request. Automated checks run: fmt, validate, "
            "unit tests, TFLint, Checkov and a plan. A reviewer approves, the change merges, and a manual, "
            "approval-gated deploy applies the same modules to dev and prod.")
    c = s.c
    header(s, "Scenario · with this repository", "One reviewed path from change to environment",
           "Same modules for dev and prod. Nothing reaches an environment without passing the gates.")

    cycle = 12.0
    row_y, row_h = 140, 130
    cy = row_y + row_h / 2

    # Nodes in row 1
    nodes = {
        "eng": (40, 150, "Engineer", ["edits .tf code", "in a branch"]),
        "pr": (220, 150, "Pull request", ["to main", "template + checklist"]),
        "rev": (800, 170, "Review", ["1 approving review", "reads the plan comment"]),
        "merge": (1030, 130, "Merge", ["only when all", "checks are green"]),
    }
    for key, (x, w, title, lines) in nodes.items():
        s.rect(x, row_y, w, row_h)
        if key == "eng":
            s.icon_person(x + 63, row_y + 18, c["accent"])
        elif key == "pr":
            s.icon_branch(x + 63, row_y + 16, c["accent"])
        elif key == "rev":
            s.icon_check(x + w / 2, row_y + 31, c["green"], r=12)
        else:
            s.icon_branch(x + w / 2 - 12, row_y + 16, c["purple"])
        s.text(x + w / 2, row_y + 70, title, size=15, weight=600, anchor="middle")
        for i, l in enumerate(lines):
            s.text(x + w / 2, row_y + 92 + i * 18, l, size=12, color=c["muted"], anchor="middle")

    # Checks group
    gx, gy, gw, gh = 400, 118, 330, 174
    s.rect(gx, gy, gw, gh, fill=c["bg"], stroke=c["accent"], dash=True)
    s.text(gx + 16, gy + 24, "Automated checks  ·  terraform.yml", size=13, weight=700, color=c["accent"])
    chips = ["fmt", "validate", "test", "TFLint", "Checkov", "plan"]
    chip_pos = []
    for i, name in enumerate(chips):
        col, rowi = i % 3, i // 3
        x = gx + 14 + col * 104
        y = gy + 44 + rowi * 60
        chip_pos.append((x, y))
        dashed = name == "plan"
        s.rect(x, y, 96, 44, rx=8, dash=dashed)
        s.text(x + 48, y + 27, name, size=13, weight=600, anchor="middle", mono=True)
    s.text(gx + gw / 2, gy + gh - 10, "plan runs when Azure OIDC is configured", size=11.5, color=c["muted"], anchor="middle")

    # Gates
    def gate(x, y, label):
        s.add(f'<rect x="{x-11}" y="{y-11}" width="22" height="22" transform="rotate(45 {x} {y})" fill="{c["bg"]}" stroke="{c["amber"]}" stroke-width="1.8"/>')
        s.icon_lock(x - 7, y - 9, c["amber"], 0.62)
        s.text(x, y + 30, label, size=11.5, color=c["amber"], weight=600, anchor="middle")

    # Row 1 connectors
    s.line(f"M190 {cy} H218", color=c["muted"])
    s.line(f"M370 {cy} H398", color=c["muted"])
    s.line(f"M730 {cy} H798", color=c["muted"])
    s.line(f"M970 {cy} H1028", color=c["muted"])
    gate(765, cy, "all green")
    gate(1000, cy, "approved")

    # Row 2: modules, deploy, environments
    mx, my, mw, mh = 40, 370, 470, 230
    s.rect(mx, my, mw, mh)
    s.text(mx + 18, my + 28, "modules/  ·  one module per concern", size=14, weight=700)
    mods = ["naming", "network-hub", "network-spoke", "key-vault", "log-analytics", "policy", "budget"]
    for i, m in enumerate(mods):
        col, rowi = i % 3, i // 3
        x = mx + 18 + col * 148
        y = my + 46 + rowi * 46
        s.pill(x, y, 138, 32, m, c["purple"], mono=True, size=12)
    s.text(mx + 18, my + mh - 18, "each with variables, validation, outputs, README and tests", size=12, color=c["muted"])

    dx, dy, dw, dh = 590, 420, 190, 130
    s.rect(dx, dy, dw, dh)
    s.icon_gear(dx + dw / 2 - 12, dy + 16, c["accent"])
    s.text(dx + dw / 2, dy + 64, "deploy.yml", size=14.5, weight=600, anchor="middle", mono=True)
    s.text(dx + dw / 2, dy + 86, "started by a person", size=12, color=c["muted"], anchor="middle")
    s.text(dx + dw / 2, dy + 104, "plan, then apply", size=12, color=c["muted"], anchor="middle")
    s.text(dx + dw / 2, dy + 122, "the same saved plan", size=12, color=c["muted"], anchor="middle")

    envs = [("dev", 380, "10.10.0.0/22 · 7-day soft delete", c["green"]), ("prod", 500, "10.20.0.0/20 · 90-day soft delete", c["green"])]
    for name, y, note, col in envs:
        s.rect(880, y, 280, 96, stroke=col)
        s.icon_vnet(898, y + 18, col, 0.9)
        s.text(936, y + 36, f"envs/{name}", size=15, weight=600, mono=True)
        s.text(898, y + 62, note, size=12, color=c["muted"])
        s.text(898, y + 82, "same modules, different sizes", size=12, color=c["muted"])

    # Merge -> deploy, deploy -> envs, modules -> deploy
    s.line(f"M1095 {row_y+row_h} V330 H685 V418", color=c["muted"])
    s.line(f"M780 {dy+40} C830 {dy+40} 830 428 878 428", color=c["muted"])
    s.line(f"M780 {dy+90} C830 {dy+90} 830 548 878 548", color=c["muted"])
    s.line(f"M510 {my+115} H588", color=c["purple"], dash=True)
    gate(835, 500, "prod reviewer")

    # The change travelling through the whole flow (one packet per cycle).
    # One continuous path: engineer -> checks -> review -> merge -> deploy -> prod.
    # Segment lengths decide where the dot pauses (at the checks, then at review).
    segs = [565 - 115, 885 - 565, 1095 - 885, 330 - cy, 1095 - 685, 485 - 330, 360]
    total = float(sum(segs))
    at_checks = segs[0] / total
    at_review = (segs[0] + segs[1]) / total
    main_path = f"M115 {cy} L565 {cy} L885 {cy} L1095 {cy} L1095 330 L685 330 L685 485 C830 485 830 548 1020 548"
    s.packet(main_path, c["accent"], dur=cycle, r=5,
             key_points=f"0;{at_checks:.4f};{at_checks:.4f};{at_review:.4f};{at_review:.4f};1",
             key_times=kt(0.10, 0.40, 0.46, 0.54))

    # Check chips light up green one after another while the packet waits.
    for i, (x, y) in enumerate(chip_pos):
        on = 0.11 + i * 0.045
        s.glow(x - 2, y - 2, 100, 48, c["green"], cycle, on, 0.70, rx=9)
    # Review lights up after checks, then merge.
    s.glow(798, row_y - 2, 174, row_h + 4, c["green"], cycle, 0.44, 0.70)
    s.glow(1028, row_y - 2, 134, row_h + 4, c["purple"], cycle, 0.55, 0.72)
    s.glow(878, 378, 284, 100, c["green"], cycle, 0.85, 0.99)
    s.glow(878, 498, 284, 100, c["green"], cycle, 0.92, 0.99)
    return s.render()


# ---------------------------------------------------------------------------
# c) architecture
# ---------------------------------------------------------------------------

def architecture(theme: str) -> str:
    s = Svg(1200, 830, theme, "Architecture: hub-and-spoke landing zone on Azure",
            "GitHub Actions signs in to Microsoft Entra ID with OIDC through a federated credential, with no stored secret. "
            "Terraform state is kept in an Azure Storage account. The subscription has Azure Policy assignments and a budget. "
            "A hub virtual network holds shared services: the platform Key Vault private endpoint, private DNS, and optional "
            "Azure Firewall and Azure Bastion. Dev and prod spoke virtual networks peer with the hub. All logs go to Log Analytics.")
    c = s.c
    header(s, "Architecture", "Hub-and-spoke landing zone on Azure",
           "Dashed boxes are optional and off by default (billed per hour). Moving dots show sign-in, state and log flows.")

    # Left column: GitHub, Entra, state
    s.rect(30, 130, 250, 110)
    s.icon_gear(48, 148, c["text"])
    s.text(84, 166, "GitHub Actions", size=15, weight=600)
    s.text(48, 192, "terraform.yml · deploy.yml", size=12, color=c["muted"], mono=True)
    s.text(48, 212, "requests a short-lived", size=12, color=c["muted"])
    s.text(48, 228, "OIDC token per job", size=12, color=c["muted"])

    s.rect(30, 290, 250, 120)
    s.icon_id(48, 306, c["accent"])
    s.text(86, 326, "Microsoft Entra ID", size=15, weight=600)
    s.text(48, 352, "app registration with", size=12, color=c["muted"])
    s.text(48, 370, "federated credentials", size=12, color=c["muted"])
    s.pill(48, 380, 140, 22, "no client secret", c["green"], size=11.5)

    s.rect(30, 600, 250, 150)
    s.icon_db(48, 618, c["amber"])
    s.text(84, 636, "Terraform state", size=15, weight=600)
    s.text(48, 662, "Azure Storage account", size=12.5, color=c["text"])
    s.text(48, 682, "blob versioning · soft delete", size=12, color=c["muted"])
    s.text(48, 700, "Entra ID auth, no shared keys", size=12, color=c["muted"])
    s.text(48, 718, "blob lease = state lock", size=12, color=c["muted"])
    s.text(48, 738, "one key per root", size=12, color=c["muted"])

    # Subscription boundary
    sx, sy, sw, sh = 320, 124, 850, 650
    s.rect(sx, sy, sw, sh, fill=c["bg"], stroke=c["accent"], sw=1.6)
    s.text(sx + 18, sy + 26, "Azure subscription", size=15, weight=700, color=c["accent"])
    s.text(sx + 168, sy + 26, "(management group optional)", size=12, color=c["muted"])

    # Policy banner
    s.rect(sx + 16, sy + 40, sw - 32, 52, stroke=c["purple"])
    s.icon_shield(sx + 30, sy + 52, c["purple"], 0.9)
    s.text(sx + 62, sy + 62, "Azure Policy (built-in definitions)", size=13.5, weight=700, color=c["purple"])
    s.text(sx + 62, sy + 81, "allowed locations · required tags on resource groups · no public IP on NICs · Key Vault deletion protection",
           size=12, color=c["text"])
    s.glow(sx + 14, sy + 38, sw - 28, 56, c["purple"], 6.0, 0.05, 0.35)

    # Management column (Log Analytics, Budget)
    lx, ly = sx + 16, sy + 220
    s.rect(lx, ly, 230, 128)
    s.icon_logs(lx + 16, ly + 16, c["purple"])
    s.text(lx + 50, ly + 34, "Log Analytics", size=15, weight=600)
    s.text(lx + 16, ly + 62, "workspace, 30-day retention", size=12, color=c["muted"])
    s.text(lx + 16, ly + 80, "Activity Log export", size=12, color=c["muted"])
    s.text(lx + 16, ly + 98, "Key Vault audit logs", size=12, color=c["muted"])
    s.text(lx + 16, ly + 116, "firewall logs (when on)", size=12, color=c["muted"])

    bx, by = sx + 16, sy + 110
    s.rect(bx, by, 230, 96)
    s.icon_coin(bx + 16, by + 14, c["amber"])
    s.text(bx + 50, by + 32, "Cost budget", size=15, weight=600)
    s.text(bx + 16, by + 60, "monthly, email alerts at", size=12, color=c["muted"])
    s.text(bx + 16, by + 78, "50/80/100 % and forecast", size=12, color=c["muted"])

    # Hub
    hx, hy, hw, hh = sx + 264, sy + 110, 570, 238
    s.rect(hx, hy, hw, hh, stroke=c["accent"], sw=1.6)
    s.icon_vnet(hx + 16, hy + 14, c["accent"])
    s.text(hx + 52, hy + 32, "Hub VNet", size=15, weight=700)
    s.text(hx + 132, hy + 32, "10.0.0.0/22 · envs/platform", size=12, color=c["muted"], mono=True)

    # Shared services subnet
    ssx, ssy, ssw, ssh = hx + 16, hy + 50, 290, 172
    s.rect(ssx, ssy, ssw, ssh, fill=c["bg"])
    s.text(ssx + 14, ssy + 22, "snet-shared-services", size=12.5, weight=600, mono=True)
    s.text(ssx + 14, ssy + 40, "10.0.1.0/24 · NSG attached", size=11.5, color=c["muted"], mono=True)
    s.rect(ssx + 14, ssy + 54, ssw - 28, 50, stroke=c["green"])
    s.icon_key(ssx + 26, ssy + 67, c["green"], 0.85)
    s.text(ssx + 58, ssy + 75, "Key Vault (platform)", size=12.5, weight=600)
    s.text(ssx + 58, ssy + 93, "private endpoint · RBAC mode", size=11, color=c["muted"])
    s.rect(ssx + 14, ssy + 114, ssw - 28, 44)
    s.text(ssx + 26, ssy + 134, "Private DNS zone", size=12.5, weight=600)
    s.text(ssx + 26, ssy + 150, "privatelink.vaultcore.azure.net", size=11, color=c["muted"], mono=True)

    # Optional firewall / bastion
    fx, fw = hx + 322, 232
    s.rect(fx, hy + 50, fw, 80, dash=True, fill=c["bg"])
    s.text(fx + 14, hy + 74, "Azure Firewall", size=13, weight=600)
    s.text(fx + 14, hy + 92, "AzureFirewallSubnet /26", size=11.5, color=c["muted"], mono=True)
    s.text(fx + 14, hy + 112, "enable_firewall = false", size=11.5, color=c["amber"], mono=True)
    s.rect(fx, hy + 142, fw, 80, dash=True, fill=c["bg"])
    s.text(fx + 14, hy + 166, "Azure Bastion", size=13, weight=600)
    s.text(fx + 14, hy + 184, "AzureBastionSubnet /26", size=11.5, color=c["muted"], mono=True)
    s.text(fx + 14, hy + 204, "enable_bastion = false", size=11.5, color=c["amber"], mono=True)

    # Spokes
    def spoke(x, y, w, name, cidr, subnets, kv):
        s.rect(x, y, w, 250, stroke=c["green"], sw=1.6)
        s.icon_vnet(x + 16, y + 14, c["green"])
        s.text(x + 52, y + 32, f"Spoke VNet · {name}", size=15, weight=700)
        s.text(x + 16, y + 54, cidr, size=12, color=c["muted"], mono=True)
        for i, (sn, pfx) in enumerate(subnets):
            yy = y + 68 + i * 42
            s.rect(x + 16, yy, w - 32, 34, fill=c["bg"], rx=7)
            s.text(x + 28, yy + 22, sn, size=12, weight=600, mono=True)
            s.text(x + w - 28, yy + 22, pfx, size=11.5, color=c["muted"], mono=True, anchor="end")
        s.rect(x + 16, y + 196, w - 32, 40, stroke=c["green"], rx=7)
        s.icon_key(x + 26, y + 205, c["green"], 0.8)
        s.text(x + 58, y + 221, kv, size=12, weight=600)
        s.text(x + w - 28, y + 221, "NSG per subnet", size=11, color=c["muted"], anchor="end")

    spy = sy + 398
    spoke(sx + 16, spy, 380, "dev", "10.10.0.0/22 · envs/dev",
          [("snet-app", "10.10.0.0/24"), ("snet-data", "10.10.1.0/24"), ("snet-private-endpoints", "10.10.2.0/26")],
          "Key Vault (dev) · private endpoint")
    spoke(sx + 454, spy, 380, "prod", "10.20.0.0/20 · envs/prod",
          [("snet-app", "10.20.0.0/22"), ("snet-data", "10.20.4.0/23"), ("snet-private-endpoints", "10.20.6.0/26")],
          "Key Vault (prod) · private endpoint")

    # Peering lines hub <-> spokes
    p1 = f"M{hx+150} {hy+hh} C{hx+150} {spy-25} {sx+206} {spy-25} {sx+206} {spy}"
    p2 = f"M{hx+430} {hy+hh} C{hx+430} {spy-25} {sx+644} {spy-25} {sx+644} {spy}"
    for d in (p1, p2):
        s.line(d, color=c["accent"], sw=2, arrow=False)
        s.dash_flow(d, c["accent"], dur=1.4, sw=2)
    s.text(hx + 66, spy - 16, "VNet peering", size=12, color=c["accent"], weight=600)
    s.text(hx + 446, spy - 16, "VNet peering", size=12, color=c["accent"], weight=600)
    # no spoke-to-spoke path
    mid_x = sx + 425
    s.icon_cross(mid_x, spy + 125, c["red"], r=9)
    s.text(mid_x, spy + 150, "no", size=11, color=c["red"], anchor="middle", weight=600)
    s.text(mid_x, spy + 164, "dev↔prod", size=11, color=c["red"], anchor="middle", weight=600)

    # Sign-in flow: GitHub -> Entra -> subscription
    s.line("M155 240 V288", color=c["green"])
    s.line(f"M280 350 C300 350 300 {sy+20} {sx} {sy+20}", color=c["green"])
    s.text(160, 270, "OIDC token", size=11.5, color=c["green"], weight=600)
    s.packet("M155 240 L155 288 L155 350 L280 350 C300 350 300 144 320 144", c["green"], dur=4.0, r=4.5)

    # State flow: GitHub <-> storage
    s.line("M40 240 V560 C40 580 60 598 80 598", color=c["amber"], dash=True, arrow=False)
    s.text(48, 500, "state read/write", size=11.5, color=c["amber"], weight=600)
    s.text(48, 516, "+ lock", size=11.5, color=c["amber"], weight=600)
    s.packet("M40 240 L40 560 C40 580 60 598 80 598", c["amber"], dur=3.0, begin=0.8, r=4)

    # Log flows (purple) to Log Analytics
    log_paths = [
        f"M{ssx+14} {ssy+79} C{ssx-10} {ssy+79} {lx+250} {ly+40} {lx+230} {ly+40}",
        f"M{sx+110} {spy} L{sx+110} {ly+128}",
        f"M{sx+474} {spy} C{sx+474} {spy-40} {lx+270} {ly+100} {lx+230} {ly+100}",
    ]
    for i, d in enumerate(log_paths):
        s.packet(d, c["purple"], dur=3.4, begin=i * 1.1, r=3.8)

    # Policy scanning down over the subscription
    s.add(f'<line class="motion" x1="{sx+8}" x2="{sx+sw-8}" y1="{sy+100}" y2="{sy+100}" stroke="{c["purple"]}" stroke-width="1.5" opacity="0">'
          f'<animate attributeName="y1" values="{sy+100};{sy+sh-8}" keyTimes="0;1" dur="6s" repeatCount="indefinite"/>'
          f'<animate attributeName="y2" values="{sy+100};{sy+sh-8}" keyTimes="0;1" dur="6s" repeatCount="indefinite"/>'
          f'<animate attributeName="opacity" values="0;0.25;0.25;0" keyTimes="{kt(0.1, 0.85)}" dur="6s" repeatCount="indefinite"/>'
          f"</line>")

    # Legend
    lgy = 808
    items = [(c["green"], "OIDC sign-in"), (c["amber"], "state + lock"), (c["purple"], "logs"), (c["accent"], "peering")]
    x = 330
    for col, label in items:
        s.add(f'<circle cx="{x}" cy="{lgy-4}" r="5" fill="{col}"/>')
        s.text(x + 12, lgy, label, size=12, color=c["muted"])
        x += 140
    return s.render()


# ---------------------------------------------------------------------------
# d) pipeline
# ---------------------------------------------------------------------------

def pipeline(theme: str) -> str:
    s = Svg(1200, 720, theme, "CI/CD pipeline as implemented in terraform.yml and deploy.yml",
            "Triggers: pull request, push to main, manual. Five jobs run in parallel without Azure access: "
            "fmt, validate, test, TFLint, Checkov. The plan job runs only when Azure OIDC is configured and posts "
            "the plan to the pull request. deploy.yml is manual: plan, environment approval, apply.")
    c = s.c
    header(s, "CI/CD", "What runs on every change",
           ".github/workflows/terraform.yml (automatic) and deploy.yml (manual only)")

    cycle = 9.0
    # Triggers
    trig = [("pull_request", 150), ("push: main", 205), ("workflow_dispatch", 260)]
    for name, y in trig:
        s.pill(40, y, 180, 34, name, c["accent"], mono=True, size=12.5)
    s.text(40, 330, "no Azure credentials", size=12, color=c["muted"])
    s.text(40, 348, "needed for these jobs", size=12, color=c["muted"])

    # Parallel jobs
    jobs = [
        ("fmt", "terraform fmt -check -recursive", "1 job"),
        ("validate", "init -backend=false + validate", "10 jobs (7 modules, 3 envs)"),
        ("test", "terraform test, mock_provider", "7 jobs, one per module"),
        ("tflint", "terraform + azurerm rulesets", "1 job, --recursive"),
        ("checkov", "policy-as-code scan, pinned", "1 job, fails on findings"),
    ]
    jx, jw, jh = 320, 400, 52
    job_y = []
    for i, (name, what, count) in enumerate(jobs):
        y = 130 + i * 66
        job_y.append(y)
        s.rect(jx, y, jw, jh)
        s.text(jx + 16, y + 22, name, size=14, weight=700, mono=True)
        s.text(jx + 16, y + 41, what, size=12, color=c["muted"])
        s.text(jx + jw - 16, y + 22, count, size=11.5, color=c["muted"], anchor="end")
        s.icon_check(jx + jw - 26, y + 36, c["green"], r=7)

    # Fan-out / fan-in paths
    src = (250, 222)
    for _, y in trig:
        s.line(f"M220 {y+17} C236 {y+17} 236 222 250 222", color=c["stroke"], arrow=False)
    fan = []
    for y in job_y:
        d = f"M{src[0]} {src[1]} C270 {src[1]} 270 {y+jh/2} {jx} {y+jh/2}"
        s.line(d, color=c["stroke"])
        fan.append(d)
    fan_in = []
    for y in job_y:
        d = f"M{jx+jw} {y+jh/2} C{jx+jw+50} {y+jh/2} {jx+jw+50} 286 {jx+jw+88} 286"
        s.line(d, color=c["stroke"], arrow=False)
        fan_in.append(d)

    # Gate
    gx, gy = 820, 286
    s.add(f'<rect x="{gx-12}" y="{gy-12}" width="24" height="24" transform="rotate(45 {gx} {gy})" fill="{c["bg"]}" stroke="{c["amber"]}" stroke-width="1.8"/>')
    s.icon_lock(gx - 7, gy - 9, c["amber"], 0.62)
    s.text(gx, gy + 34, "needs: all five", size=11.5, color=c["amber"], anchor="middle", weight=600)
    s.line(f"M{gx+16} {gy} H866", color=c["muted"])

    # Plan job (conditional)
    px, py, pw, ph = 868, 200, 300, 172
    s.rect(px, py, pw, ph, dash=True, stroke=c["accent"])
    s.text(px + 16, py + 26, "plan", size=14, weight=700, mono=True)
    s.text(px + 66, py + 26, "× platform, dev, prod", size=12, color=c["muted"])
    s.pill(px + 16, py + 40, 268, 24, "runs when Azure OIDC is configured", c["accent"], size=11.5)
    s.text(px + 16, py + 86, "if: vars.AZURE_CLIENT_ID != ''", size=11.5, color=c["muted"], mono=True)
    s.text(px + 16, py + 108, "azure/login (OIDC) → init → plan", size=12, color=c["text"])
    s.text(px + 16, py + 128, "plan posted as a PR comment", size=12, color=c["text"])
    s.text(px + 16, py + 148, "skipped, not failed, when unset", size=12, color=c["muted"])

    # Packets: trigger -> each job -> gate -> plan
    for i, d in enumerate(fan):
        s.packet(d, c["accent"], dur=cycle, begin=0, r=4,
                 key_points="0;1;1", key_times=kt(0.18 + i * 0.02))
    for i, d in enumerate(fan_in):
        s.packet(d, c["green"], dur=cycle, begin=0, r=4,
                 key_points="0;0;1;1", key_times=kt(0.30 + i * 0.03, 0.50 + i * 0.01))
    s.packet(f"M{gx+16} {gy} L{px} {gy}", c["green"], dur=cycle, r=4.5,
             key_points="0;0;1;1", key_times=kt(0.58, 0.68))
    for i, y in enumerate(job_y):
        s.glow(jx - 2, y - 2, jw + 4, jh + 4, c["green"], cycle, 0.26 + i * 0.03, 0.62, rx=11)
    s.glow(px - 2, py - 2, pw + 4, ph + 4, c["accent"], cycle, 0.68, 0.95, rx=11)

    # deploy.yml lane
    ly = 545
    s.rect(40, ly - 40, 1128, 180, fill=c["bg"], stroke=c["stroke"])
    s.text(56, ly - 14, "deploy.yml", size=14, weight=700, mono=True)
    s.text(150, ly - 14, "manual only (workflow_dispatch from main). Never triggered by a push.", size=12, color=c["muted"])
    steps = [
        ("choose root", "platform · dev · prod", c["accent"]),
        ("plan", "read-only identity", c["accent"]),
        ("approval", "GitHub environment, required reviewer", c["amber"]),
        ("apply", "deploy identity, saved plan", c["green"]),
    ]
    sx0, sw_, sh_ = 56, 250, 76
    for i, (t, sub, col) in enumerate(steps):
        x = sx0 + i * 280
        s.rect(x, ly + 10, sw_, sh_, stroke=col)
        if t == "approval":
            s.icon_lock(x + 16, ly + 22, col, 0.8)
        elif t == "apply":
            s.icon_check(x + 26, ly + 34, col, r=10)
        else:
            s.icon_gear(x + 14, ly + 22, col, 0.85)
        s.text(x + 48, ly + 40, t, size=14, weight=700)
        s.text(x + 16, ly + 68, sub, size=12, color=c["muted"])
        if i < len(steps) - 1:
            s.line(f"M{x+sw_} {ly+48} H{x+278}", color=c["muted"])
    s.packet(f"M{sx0+sw_/2} {ly+10} L{sx0+3*280+sw_/2} {ly+10}", c["amber"], dur=8.0, r=4.5,
             key_points="0;0.6667;0.6667;1", key_times=kt(0.45, 0.75))
    s.text(56, ly + 124, "prod and platform need a reviewer before apply; the reviewer sees the same plan the job will apply",
           size=12, color=c["muted"])
    return s.render()


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    builders = {
        "current-state": current_state,
        "solution": solution,
        "architecture": architecture,
        "pipeline": pipeline,
    }
    for name, fn in builders.items():
        for theme in THEMES:
            path = OUT / f"{name}-{theme}.svg"
            path.write_text(fn(theme), encoding="utf-8")
            print(f"wrote {path.relative_to(OUT.parent.parent)} ({path.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    main()
