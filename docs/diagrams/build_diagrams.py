#!/usr/bin/env python3
"""Build the animated SVG diagrams used in the README.

Writes docs/images/<name>-dark.svg and docs/images/<name>-light.svg for:
current-state (the business case, with each problem lit up in turn),
architecture (hub and spoke with the three app patterns) and
flow (Excel workbook to Azure through pull request and pipeline).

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

    def icon_search(self, x, y, color, s=1.0):
        self.add(f'<g transform="translate({x},{y}) scale({s})" fill="none" stroke="{color}" stroke-width="1.8">'
                 f'<circle cx="10" cy="10" r="7.5"/><path d="M15.5 15.5 L23 23"/></g>')

    def icon_mail(self, x, y, color, s=1.0):
        self.add(f'<g transform="translate({x},{y}) scale({s})" fill="none" stroke="{color}" stroke-width="1.8">'
                 f'<rect x="1" y="4" width="26" height="18" rx="2.5"/><path d="M2 6 L14 15 L26 6"/></g>')

    def icon_clock(self, x, y, color, s=1.0):
        self.add(f'<g transform="translate({x},{y}) scale({s})" fill="none" stroke="{color}" stroke-width="1.8">'
                 f'<circle cx="12" cy="12" r="11"/><path d="M12 5 V12 L17 15"/></g>')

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
# business case: how environments are built today, with the problems lit up
# ---------------------------------------------------------------------------

def current_state(theme: str) -> str:
    s = Svg(1200, 680, theme,
            "Current state: every app environment is built by hand, and each one is different",
            "Scenario. A product team emails a request for a new app; it waits weeks in the platform team's queue; "
            "an engineer builds the network, database and virtual machines by hand in the Azure portal. Four example "
            "apps end up different: two share an IP range, two databases are reachable from the internet, tags are "
            "missing and some VMs use a shared admin password. The yearly audit finds this months later. Cost: slow "
            "onboarding, audit findings, security exposure and resources nobody owns.")
    c = s.c
    header(s, "Business case · today", "Every app environment is built by hand, and no two are the same",
           "Legal-services company, 100+ three-tier apps, a small platform team. Requests arrive by email; nothing checks the result.")

    cycle = 12.0
    y, h = 128, 118
    cy = y + h / 2
    # The request: quick to send, then stuck in the queue, then built, then the audit.
    s.packet(f"M150 {cy} L440 {cy} L740 {cy} L1040 {cy}", c["amber"], dur=cycle, r=5,
             key_points="0;0.33;0.33;0.66;0.66;1", key_times=kt(0.06, 0.40, 0.48, 0.60, 0.72))
    nodes = [
        (40, 220, "Product team", ["emails a request", "for a new app"], "mail", c["accent"], None),
        (320, 240, "Ticket queue", ["waits behind every", "other team's request"], "clock", c["amber"], c["amber"]),
        (620, 240, "Platform engineer", ["builds network, DB and", "VMs by hand in the portal"], "person", c["accent"], None),
        (920, 240, "Yearly audit", ["finds the gaps", "after go-live"], "search", c["red"], c["red"]),
    ]
    for x, w, title, lines, icon, col, stroke in nodes:
        s.rect(x, y, w, h, stroke=stroke)
        getattr(s, f"icon_{icon}")(x + w / 2 - 13, y + 14, col)
        s.text(x + w / 2, y + 64, title, size=15, weight=600, anchor="middle")
        for j, l in enumerate(lines):
            s.text(x + w / 2, y + 86 + j * 18, l, size=12, color=c["muted"], anchor="middle")
    s.line(f"M260 {cy} H318", color=c["muted"])
    s.line(f"M560 {cy} H618", color=c["amber"], dash=True)
    s.text(589, cy - 12, "weeks", size=11, color=c["amber"], anchor="middle", weight=600)
    s.line(f"M860 {cy} H918", color=c["red"], dash=True)
    s.text(889, cy - 12, "months", size=11, color=c["red"], anchor="middle", weight=600)
    s.text(889, cy + 22, "later", size=11, color=c["red"], anchor="middle", weight=600)

    # Four hand-built apps. Each problem lights up in turn, with its audit finding.
    gx, gy, gw, gh = 40, 276, 600, 236
    s.rect(gx, gy, gw, gh)
    s.text(gx + 18, gy + 28, "Four apps, built four different ways", size=14, weight=700)
    cols = [(gx + 18, "App"), (gx + 172, "IP range"), (gx + 304, "Database"), (gx + 394, "Tags"), (gx + 486, "VM sign-in")]
    for x, label in cols:
        s.text(x, gy + 56, label, size=11.5, color=c["muted"], weight=600)
    # (app, ip, ip_ok, db, db_ok, tags_ok, signin, signin_ok); problem order matches the findings list
    rows = [
        ("Case management", "10.1.0.0/16", False, "private", True, True, "Entra ID", True),
        ("Settlement payments", "10.1.0.0/16", False, "public", False, True, "shared pwd", False),
        ("Documents", "10.2.0.0/16", True, "private", True, False, "shared pwd", False),
        ("Client portal", "10.3.0.0/16", True, "public", False, False, "Entra ID", True),
    ]
    finding_of = {"ip": 0, "db": 1, "signin": 2, "tags": 3}
    steps = 5  # four findings plus "no change history"
    on = lambda i: 0.06 + i * 0.18  # noqa: E731
    for r, (app, ip, ip_ok, db, db_ok, tags_ok, signin, signin_ok) in enumerate(rows):
        yy = gy + 88 + r * 38
        s.text(cols[0][0], yy, app, size=12.5)
        cells = [(cols[1][0], ip, ip_ok, "ip", 120), (cols[2][0], db, db_ok, "db", 72),
                 (cols[3][0], "complete" if tags_ok else "missing", tags_ok, "tags", 72),
                 (cols[4][0], signin, signin_ok, "signin", 92)]
        for x, label, ok, key, w in cells:
            (s.icon_check if ok else s.icon_cross)(x + 6, yy - 4, c["green"] if ok else c["red"], r=6)
            s.text(x + 17, yy, label, size=11.5, mono=(key == "ip"), color=c["text"] if ok else c["red"])
            if not ok:
                i = finding_of[key]
                s.glow(x - 4, yy - 17, w + 8, 26, c["red"], cycle, on(i), on(i) + 0.15, rx=6, sw=2)

    # What the audit finds
    fx, fy, fw, fh = 660, 276, 500, 236
    s.rect(fx, fy, fw, fh, stroke=c["red"])
    s.text(fx + 18, fy + 28, "Found in the audit, not when the app was built", size=14, weight=700, color=c["red"])
    finds = ["Two apps share 10.1.0.0/16: they can't both peer to the hub",
             "Payment and portal databases reachable from the internet",
             "VMs use a shared admin password; no record of who signed in",
             "Resources without an owner or cost centre keep billing",
             "No record of who changed what, or when"]
    for i, f in enumerate(finds):
        yy = fy + 62 + i * 36
        s.icon_cross(fx + 26, yy - 4, c["red"], r=7)
        s.text(fx + 42, yy, f, size=12.2)
        s.glow(fx + 8, yy - 20, fw - 16, 30, c["red"], cycle, on(i), on(i) + 0.15, rx=6, sw=2)
    assert len(finds) == steps

    # Business impact
    s.text(40, 546, "What this costs the business", size=14, weight=700)
    impacts = [("Slow onboarding", "every new app is a ticket", "queue and a hand-built build"),
               ("Audit findings", "no common controls and no", "change history across 100+ apps"),
               ("Security exposure", "public databases and shared", "passwords are found late"),
               ("Cost leakage", "nobody owns untagged", "resources, so they keep running")]
    iw, gap = 272, 12
    for i, (t, l1, l2) in enumerate(impacts):
        x = 40 + i * (iw + gap)
        s.rect(x, 562, iw, 84, stroke=c["red"])
        s.add(f'<rect x="{x}" y="562" width="{iw}" height="84" rx="10" fill="{c["red"]}" fill-opacity="{c["tint"]*0.6}"/>')
        s.icon_warn(x + 14, 574, c["red"], 0.8)
        s.text(x + 42, 590, t, size=14, weight=700, color=c["red"])
        s.text(x + 14, 613, l1, size=12)
        s.text(x + 14, 631, l2, size=12)
        s.glow(x - 3, 559, iw + 6, 90, c["red"], 8.0, i * 0.25, i * 0.25 + 0.2, rx=12)
    return s.render()


# ---------------------------------------------------------------------------
# a) architecture: hub and spoke with the three app patterns
# ---------------------------------------------------------------------------

def architecture(theme: str) -> str:
    s = Svg(1200, 940, theme,
            "Landing zone architecture",
            "A platform subscription holds the hub network (Azure Firewall and Bastion on the production profile, "
            "private DNS zones) and Log Analytics. Azure Policy, budgets and activity logs cover every subscription. "
            "Three example app spokes peer with the hub: IaaS (Application Gateway WAF, web and app VM scale sets, "
            "Azure SQL by private endpoint), PaaS (WAF, web and API App Service apps with private endpoints, "
            "PostgreSQL) and serverless (Functions Flex Consumption, storage and Cosmos DB by private endpoint). "
            "Spoke egress goes through the hub firewall.")
    c = s.c
    header(s, "Architecture", "One platform, one spoke per app",
           "Every app row in Excel becomes its own resource group, network and Terraform state, peered to a shared hub.")

    # Governance band
    s.rect(40, 118, 1120, 50, stroke=c["purple"])
    s.icon_shield(56, 130, c["purple"], 0.95)
    s.text(92, 140, "Governance on every subscription", size=14, weight=700)
    s.text(92, 158, "Azure Policy (allowed regions, required tags, no public data endpoints, HTTPS only, MCSB audit) · budgets · activity logs",
           size=12, color=c["muted"])

    # Platform subscription
    s.rect(40, 186, 1120, 236, fill=c["bg"], stroke=c["stroke"], dash=True)
    s.text(56, 208, "Platform subscription", size=13, weight=700, color=c["muted"])

    # Management
    s.rect(60, 222, 250, 180)
    s.icon_logs(76, 236, c["accent"], 0.9)
    s.text(110, 254, "Management", size=14, weight=700)
    s.text(76, 284, "Log Analytics workspace", size=12)
    s.text(76, 304, "Entra ID sign-in only", size=11.5, color=c["muted"])
    s.text(76, 330, "Action group + budget", size=12)
    s.text(76, 356, "Terraform state storage", size=12)
    s.text(76, 376, "versioned, no keys (bootstrap)", size=11.5, color=c["muted"])

    # Hub
    hx, hy, hw, hh = 330, 222, 810, 180
    s.rect(hx, hy, hw, hh, stroke=c["accent"])
    s.icon_vnet(hx + 16, hy + 16, c["accent"], 0.9)
    s.text(hx + 52, hy + 32, "Hub VNet  10.0.0.0/22", size=14, weight=700)
    s.text(hx + 300, hy + 32, "Microsoft AVM module", size=11.5, color=c["muted"])
    boxes = [
        ("Azure Firewall", "egress for all spokes", "production profile", c["red"]),
        ("Azure Bastion", "admin access, no public IPs", "production profile", c["amber"]),
        ("Private DNS zones", "SQL, PostgreSQL, Cosmos,", "Key Vault, sites, storage", c["green"]),
    ]
    for i, (t, a, b, col) in enumerate(boxes):
        bx = hx + 16 + i * 262
        s.rect(bx, hy + 52, 246, 110, fill=c["bg"], stroke=col)
        s.text(bx + 14, hy + 78, t, size=13.5, weight=700, color=col)
        s.text(bx + 14, hy + 102, a, size=12)
        s.text(bx + 14, hy + 122, b, size=12, color=c["muted"])
    fw_x, fw_y = hx + 16 + 123, hy + 162

    # Spokes
    spokes = [
        ("IaaS app spoke", "shop-prod  10.64.3.0/24", c["accent"],
         [("snet-appgw", "Application Gateway WAF"), ("snet-web", "web VM scale set"),
          ("snet-app", "internal LB + app VM scale set"), ("snet-data", "private endpoint: Azure SQL")]),
        ("PaaS app spoke", "crm-prod  10.64.1.0/24", c["green"],
         [("snet-appgw", "Application Gateway WAF"), ("snet-integration", "web + API apps (VNet integration)"),
          ("snet-data", "private endpoints: apps, Key Vault"), ("snet-data", "private endpoint: PostgreSQL")]),
        ("Serverless app spoke", "events-dev  10.64.2.0/24", c["purple"],
         [("snet-functions", "Functions Flex Consumption"), ("snet-data", "private endpoint: function app"),
          ("snet-data", "private endpoints: blob, queue, table"), ("snet-data", "private endpoint: Cosmos DB")]),
    ]
    sy, sw_, sh_ = 470, 360, 350
    tops = []
    for i, (title, sub, col, rows) in enumerate(spokes):
        x = 40 + i * 380
        s.rect(x, sy, sw_, sh_, stroke=col)
        s.text(x + 16, sy + 28, title, size=14.5, weight=700, color=col)
        s.text(x + 16, sy + 48, sub, size=12, color=c["muted"], mono=True)
        for j, (sn, what) in enumerate(rows):
            ry = sy + 66 + j * 62
            s.rect(x + 16, ry, sw_ - 32, 50, fill=c["bg"])
            s.text(x + 30, ry + 21, sn, size=11.5, color=c["muted"], mono=True)
            s.text(x + 30, ry + 40, what, size=12.5)
            if j < len(rows) - 1:
                s.line(f"M{x + sw_/2} {ry + 50} V{ry + 62}", color=col, sw=1.4)
        s.text(x + 16, sy + sh_ - 16, "Key Vault · App Insights · NSG per subnet · budget", size=11.5, color=c["muted"])
        tops.append((x + sw_ / 2, sy))
        # Peering to the hub
        s.line(f"M{x + sw_/2} {sy} V{hy + hh + 26} H{fw_x if i == 0 else hx + 140 + i * 262} V{hy + hh}",
               color=c["muted"], sw=1.4, dash=True, arrow=False)
        # Request flowing down the tiers
        s.packet(f"M{x + sw_/2} {sy + 66} V{sy + 66 + 3 * 62 + 25}", col, dur=4.0, begin=i * 1.3, r=4)
    s.text(240, hy + hh + 50, "VNet peering both ways · 0.0.0.0/0 to the firewall (production)",
           size=12, color=c["muted"])

    # Egress through the firewall
    x0 = tops[0][0]
    s.packet(f"M{x0} {sy} V{hy + hh + 26} H{fw_x} V{fw_y - 40}", c["red"], dur=5.0, r=3.5)

    s.text(40, sy + sh_ + 40, "Trial profile: same layout without firewall and Bastion, small SKUs, no zones.  "
           "prod rows: zone-redundant, 2+ instances.", size=12.5, color=c["muted"])
    s.text(40, sy + sh_ + 62, "100+ apps: one /24 per app from a /12 pool (4,096 spokes); hub peering limit 500 by default.",
           size=12.5, color=c["muted"])
    return s.render()


# ---------------------------------------------------------------------------
# b) flow: Excel to Azure
# ---------------------------------------------------------------------------

def flow(theme: str) -> str:
    s = Svg(1200, 600, theme,
            "From Excel to Azure",
            "An architect fills one row per app in the Excel workbook. A Python tool validates it, gives each app a "
            "fixed IP range from a lock file, and writes one tfvars file per app. A pull request carries the workbook "
            "and the generated files; CI checks them, plans every app against mocks and plans changed apps in Azure. "
            "After merge, the deploy workflow applies the platform, then the changed apps, each after its environment's "
            "approval.")
    c = s.c
    header(s, "Delivery flow", "From a row in Excel to a running landing zone",
           "Architects never write Terraform. Reviewers read the generated JSON and the plan.")

    steps = [
        ("1  Excel", "landing-zone.xlsx", ["one row per app", "dropdowns + help", "Platform sheet"], c["green"]),
        ("2  Converter", "tools/lzconfig", ["validates every row", "IPAM lock: fixed /24", "writes tfvars.json"], c["accent"]),
        ("3  Pull request", "CI (ci.yml)", ["workbook = files?", "120-app scale test", "plan every app (mocks)"], c["purple"]),
        ("4  Deploy", "deploy.yml", ["platform, then apps", "only what changed", "approval per env"], c["amber"]),
        ("5  Azure", "one state per app", ["resource group", "spoke + pattern", "logs + budget"], c["green"]),
    ]
    x0, y0, w, h, gap = 40, 140, 204, 250, 25
    for i, (t, sub, lines, col) in enumerate(steps):
        x = x0 + i * (w + gap)
        s.rect(x, y0, w, h, stroke=col)
        s.text(x + 16, y0 + 32, t, size=15, weight=700, color=col)
        s.text(x + 16, y0 + 54, sub, size=12, color=c["muted"], mono=True)
        for j, line in enumerate(lines):
            s.icon_check(x + 26, y0 + 92 + j * 46, col, r=8)
            s.text(x + 42, y0 + 97 + j * 46, line, size=12.5)
        s.glow(x, y0, w, h, col, cycle=10.0, on=i * 0.2, off=i * 0.2 + 0.18)
        if i < len(steps) - 1:
            s.line(f"M{x + w} {y0 + h/2} H{x + w + gap - 2}", color=c["muted"])
    s.packet(f"M{x0 + w/2} {y0 + h + 24} H{x0 + 4 * (w + gap) + w/2}", c["accent"], dur=10.0, r=5)
    s.line(f"M{x0 + w/2} {y0 + h + 24} H{x0 + 4 * (w + gap) + w/2}", color=c["stroke"], sw=1.2, arrow=False)

    ny = y0 + h + 70
    notes = [
        ("Bad row?", "The converter stops with the sheet, row and reason. Nothing is generated.", c["red"]),
        ("New app?", "Gets the lowest free range; existing apps never move. Removed rows stay reserved.", c["accent"]),
        ("Changed module?", "Every app is planned and redeployed, five at a time, each behind its approval.", c["amber"]),
    ]
    for i, (t, text, col) in enumerate(notes):
        y = ny + i * 34
        s.pill(40, y, 140, 24, t, col, size=12)
        s.text(196, y + 17, text, size=12.5)
    return s.render()


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for name, fn in {"current-state": current_state, "architecture": architecture, "flow": flow}.items():
        for theme in THEMES:
            path = OUT / f"{name}-{theme}.svg"
            path.write_text(fn(theme), encoding="utf-8")
            print(f"wrote {path.relative_to(OUT.parent.parent)} ({path.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    main()
