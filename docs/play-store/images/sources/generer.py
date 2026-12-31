"""Génère l'icône (Play Store + Android) et la bannière. Dessin original.

Usage : python generer.py   (Edge et Pillow requis)
"""
import subprocess, tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from PIL import Image

ICI = Path(__file__).resolve().parent
IMAGES = ICI.parent
RES = ICI.parents[3] / "android/app/src/main/res"
EDGE = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"

DEFS = """<defs>
<radialGradient id="fond" cx="50%" cy="48%" r="72%"><stop offset="0" stop-color="#2b4a2c"/><stop offset=".5" stop-color="#14201a"/><stop offset="1" stop-color="#080b09"/></radialGradient>
<linearGradient id="cuir" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#9a3a30"/><stop offset=".55" stop-color="#6e221d"/><stop offset="1" stop-color="#451210"/></linearGradient>
<linearGradient id="metal" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#f0dca6"/><stop offset=".5" stop-color="#b98f4a"/><stop offset="1" stop-color="#6f4f22"/></linearGradient>
<radialGradient id="halo"><stop offset="0" stop-color="#a5ff83" stop-opacity=".85"/><stop offset=".45" stop-color="#5fbf4a" stop-opacity=".38"/><stop offset="1" stop-color="#5fbf4a" stop-opacity="0"/></radialGradient>
</defs>"""

# Livre centré sur (0,0), environ 200 x 246 : tient dans la zone sûre.
def coin(sx, sy, x, y):
    return (f'<g transform="translate({x} {y}) scale({sx} {sy})">'
            '<path d="M0 8Q0 0 8 0H50L40 16L20 20L16 40L0 50Z" fill="url(#metal)" stroke="#2c1c0c" stroke-width="3" stroke-linejoin="round"/>'
            '<circle cx="13" cy="13" r="4.5" fill="#4b3416"/></g>')

CRISTAL = """
<g stroke="#0c2a10" stroke-width="3" stroke-linejoin="round">
<path d="M-20 44L-44 14L-38 -14L-22 -4L-8 40Z" fill="#3f9434"/>
<path d="M-38 -14L-22 -4L-20 44L-44 14Z" fill="#6fce57"/>
<path d="M18 46L42 20L40 -24L24 -10L8 38Z" fill="#2f7a2a"/>
<path d="M40 -24L24 -10L18 46L8 38L16 -4Z" fill="#59b546"/>
<path d="M0 -74L-22 -40L-18 34L0 56Z" fill="#b6f79a"/>
<path d="M0 -74L22 -40L18 34L0 56Z" fill="#4fae3d"/>
<path d="M0 -74L22 -40L4 -28L-22 -40Z" fill="#e2ffd3"/>
</g>"""

FISSURES = ('<g fill="none" stroke="#8df06e" stroke-width="4.5" stroke-linejoin="round" stroke-linecap="round">'
            '<path d="M0 -70L-8 -88L4 -100L-2 -118"/><path d="M34 26L52 38L56 58L74 66"/>'
            '<path d="M-34 24L-46 44L-42 62L-58 78"/></g>')

LIVRE = f"""
<rect x="-88" y="-111" width="190" height="236" rx="9" fill="#2a0b0a"/>
<rect x="-84" y="-114" width="180" height="230" rx="4" fill="#e9dcb6"/>
<g stroke="#b39f72" stroke-width="2"><path d="M91 -108V112M96 -108V112M-80 111H94"/></g>
<rect x="-100" y="-123" width="188" height="230" rx="10" fill="url(#cuir)" stroke="#260908" stroke-width="4"/>
<path d="M-100 -113Q-100 -123 -90 -123H-74V107H-90Q-100 107 -100 97Z" fill="#3d100e"/>
<g fill="url(#metal)"><rect x="-103" y="-74" width="31" height="11" rx="3"/><rect x="-103" y="47" width="31" height="11" rx="3"/></g>
<g transform="translate(7 -8)"><circle r="104" fill="url(#halo)" clip-path="inset(0)"/>{FISSURES}{CRISTAL}</g>
{coin(-1,1,88,-123)}{coin(-1,-1,88,107)}"""

MONO = """<path fill-rule="evenodd" fill="#fff" d="M-88 -123H76Q88 -123 88 -111V113Q88 125 76 125H-88Q-100 125 -100 113V-111Q-100 -123 -88 -123ZM-70 -105V84H70V-105ZM-82 98V109H72V98Z"/>
<g transform="translate(0 -4)" fill="#fff"><path d="M-4 -70L-22 -40L-18 34L-4 52ZM4 -70L22 -40L18 34L4 52Z"/><path d="M-30 -4L-46 -12L-50 14L-28 40ZM30 -10L46 -22L48 20L28 42Z"/></g>"""

def svg(w, h, corps):
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">{DEFS}{corps}</svg>'

def rendre(source, w, h, sortie, alpha=False):
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as t:
        page = Path(t) / "p.html"
        page.write_text("<meta charset=utf-8><style>*{margin:0}svg{display:block}</style>" + source, encoding="utf-8")
        brut = Path(t) / "o.png"
        subprocess.run([EDGE, "--headless=new", "--disable-gpu", "--hide-scrollbars",
                        f"--user-data-dir={t}/profil", "--default-background-color=00000000",
                        f"--window-size={w},{max(h, 600)}", f"--screenshot={brut}", page.as_uri()],
                       check=True, capture_output=True, timeout=60)
        with Image.open(brut) as im:
            im = im.convert("RGBA").crop((0, 0, w, h))
        im = im if alpha else im.convert("RGB")
        if sortie: im.save(sortie, optimize=True)
        return im

def fond(w, h): return f'<rect width="{w}" height="{h}" fill="url(#fond)"/>'

icone = svg(1024, 1024, fond(1024, 1024) + f'<g transform="translate(508 510) scale(3)">{LIVRE}</g>')
(ICI / "icone.svg").write_text(icone, encoding="utf-8")
# Icône adaptative : 108 dp, zone sûre = cercle de 66 dp de diamètre.
def centre(corps): return svg(1024, 1024, f'<g transform="translate(511 511) scale(1.93)">{corps}</g>')
with ThreadPoolExecutor(4) as pool:
    grande, avant, mono, arriere = pool.map(lambda a: rendre(a[0], 1024, 1024, None, a[1]), [
        (icone, False), (centre(LIVRE), True), (centre(MONO), True), (svg(1024, 1024, fond(1024, 1024)), False)])
grande.resize((512, 512), Image.LANCZOS).convert("RGBA").save(IMAGES / "icone-512.png", optimize=True)
for nom, k in dict(mdpi=1, hdpi=1.5, xhdpi=2, xxhdpi=3, xxxhdpi=4).items():
    d = RES / f"mipmap-{nom}"
    c = int(108 * k)
    for f, im in (("foreground", avant), ("monochrome", mono), ("background", arriere)):
        im.resize((c, c), Image.LANCZOS).save(d / f"ic_launcher_{f}.png", optimize=True)
    c = int(48 * k)
    grande.resize((c, c), Image.LANCZOS).save(d / "ic_launcher.png", optimize=True)
x = RES / "mipmap-anydpi-v26"; x.mkdir(exist_ok=True)
(x / "ic_launcher.xml").write_text("""<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@mipmap/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
    <monochrome android:drawable="@mipmap/ic_launcher_monochrome"/>
</adaptive-icon>
""", encoding="utf-8")

# Bannière : ville en ruine originale, livre à droite, titre à gauche.
ruines = """<g fill="#101a14"><path d="M0 500V360L30 350V300L52 268L74 300V372L120 360V318L150 330V390L210 372V290L226 296V240L244 200L262 240V310L280 300V380L350 396V340L372 352V322L400 330V400L470 380V310L492 262L514 310V392L590 404V350L612 340V300L640 316V380L700 366V270L720 220L740 270V360L800 390V330L830 318V282L856 300V370L920 350V260L944 210L968 260V352L1024 336V500Z"/></g>
<g fill="#070b08"><path d="M0 500V430L60 420V392L90 404V440L170 428V400L200 380V436L300 450V416L330 424V452L440 440V410L470 398V446L580 456V420L610 430V450L720 436V404L750 392V440L860 450V412L890 402V440L1024 424V500Z"/></g>
<g fill="#8df06e" opacity=".75"><rect x="488" y="324" width="8" height="15"/><rect x="940" y="276" width="8" height="16"/></g>"""
banniere = svg(1024, 500, '<defs><radialGradient id="ciel" cx="77%" cy="48%" r="75%"><stop offset="0" stop-color="#3d6b3b"/><stop offset=".45" stop-color="#1a2a1f"/><stop offset="1" stop-color="#0a0e0b"/></radialGradient></defs>'
    '<rect width="1024" height="500" fill="url(#ciel)"/>' + ruines +
    f'<g transform="translate(792 248) rotate(6) scale(1.45)">{LIVRE}</g>'
    '<g font-family="Palatino Linotype, Georgia, serif" fill="#f1ead6"><text x="64" y="172" font-size="46">Le</text>'
    '<text x="60" y="244" font-size="84" font-weight="700">Registre</text>'
    '<text x="60" y="326" font-size="84" font-weight="700" fill="#8df06e">maudit</text></g>')
(ICI / "banniere.svg").write_text(banniere, encoding="utf-8")
rendre(banniere, 1024, 500, IMAGES / "banniere-1024x500.png")
