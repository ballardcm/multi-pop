"""Check the shipped theme's references and that every placement stays on one RG DDS panel."""

from pathlib import Path
import json
import hashlib
import subprocess
import tempfile
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1] / "multi-pop-rgdds"
WIDTH, HEIGHT = 3120, 720
# The upper and lower panels on the wide canvas; the 960 pixels before them are the hidden margin.
PANELS = ((960, 0, 2160, 720), (2160, 0, 3120, 720))
errors = []
checked = 0


def vector(element, name, default=(0, 0)):
    raw = element.findtext(name)
    return tuple(float(v) for v in raw.split()) if raw else default


for path in sorted(ROOT.rglob("*.xml")):
    tree = ET.parse(path)
    for node in tree.iter():
        if node.tag == "include":
            target = (path.parent / node.text.strip()).resolve()
            if not target.is_file():
                errors.append(f"Missing include: {target}")
        if node.tag in ("path", "default", "fontPath", "systemIcon", "systemCard", "systemHero") and node.text:
            value = node.text.strip().replace("${themePath}", str(ROOT))
            if value.startswith(str(ROOT)) and "${" not in value and not Path(value).is_file():
                errors.append(f"Missing asset: {value}")
    for view in tree.findall("view"):
        if view.attrib.get("name") not in ("screen", "system", "gamecarousel", "system, gamecarousel"):
            continue
        for element in view:
            if element.tag not in ("image", "text", "video", "carousel", "gamecarousel", "batteryIndicator"):
                continue
            if element.findtext("visible") == "false" or element.find("pos") is None:
                continue
            pos = vector(element, "pos")
            size = vector(element, "size", vector(element, "maxSize"))
            if size == (0, 0):
                continue
            origin = vector(element, "origin")
            x, y = (pos[0] - origin[0] * size[0]) * WIDTH, (pos[1] - origin[1] * size[1]) * HEIGHT
            w, h = size[0] * WIDTH, size[1] * HEIGHT
            box = (x, y, x + w, y + h)
            if element.attrib.get("name") == "canvas":
                assert all(abs(a-b) < .01 for a, b in zip(box, (0, 0, WIDTH, HEIGHT)))
                continue
            if not any(box[0] >= p[0]-.01 and box[1] >= p[1]-.01 and box[2] <= p[2]+.01 and box[3] <= p[3]+.01 for p in PANELS):
                errors.append(f"Outside visible panel: {path.name}/{element.attrib.get('name')}: {box}")
            checked += 1

for path in sorted(ROOT.rglob("*.svg")):
    ET.parse(path)

# A registered platform needs its own route and complete artwork so it cannot silently use the library fallback.
platforms = json.loads((ROOT / "platforms.json").read_text())
routes = {node.get("if"): node.text.strip() for node in ET.parse(ROOT / "theme.xml").getroot().findall("include")}
# Two palettes keep the asset names they were contributed under in the RG DS theme, so the
# shared artwork stays name-for-name with that theme; ROCKNIX's theme value differs for these.
theme_values = {"odyssey": "odyssey2", "tic-80": "tic80"}
for key in platforms:
    for folder, extension in (("palettes", "xml"), ("assets/systems", "png"),
                              ("assets/cards", "png"), ("assets/heroes", "png")):
        target = ROOT / folder / f"{key}.{extension}"
        if not target.is_file():
            errors.append(f"Missing platform artwork: {target.relative_to(ROOT)}")
    if key != "default" and routes.get(f"${{system.theme}} == '{theme_values.get(key, key)}'") != f"./palettes/{key}.xml":
        errors.append(f"Missing platform palette route: {key}")
    palette = ET.parse(ROOT / "palettes" / f"{key}.xml")
    for variable, field in (("manufacturer", "manufacturer"), ("hardwareYear", "year")):
        if palette.findtext(f"variables/{variable}") != platforms[key][field]:
            errors.append(f"Platform label differs from metadata: {key}/{variable}")

# The install, launch and removal helpers must at least parse.
for path in sorted((ROOT / "scripts").glob("*.sh")):
    result = subprocess.run(["bash", "-n", str(path)], capture_output=True, text=True)
    if result.returncode:
        errors.append(result.stderr.strip())

def luminance(color):
    channels = [int(color[i:i+2], 16)/255 for i in (0, 2, 4)]
    linear = [c/12.92 if c <= .04045 else ((c+.055)/1.055)**2.4 for c in channels]
    return sum(c*w for c, w in zip(linear, (.2126, .7152, .0722)))


palette_colors = set()
for path in sorted((ROOT / "palettes").glob("*.xml")):
    tree = ET.parse(path)
    color = tree.findtext("variables/accent")[:6]
    foreground = tree.findtext("variables/accentInk")[:6]
    light, dark = sorted([luminance(color), luminance(foreground)], reverse=True)
    if (light+.05)/(dark+.05) < 4.5:
        errors.append(f"Insufficient accent text contrast: {path.name}")
    if color in palette_colors:
        errors.append(f"Reused palette color: {path.name}")
    palette_colors.add(color)

# The Automatic updates row and the updater that reads it must ship together.
if ET.parse(ROOT / "theme.xml").getroot().find("subset[@name='autoupdate']") is None or not (ROOT / "scripts/auto_update.py").is_file():
    errors.append("The Automatic updates setting and scripts/auto_update.py must both be present")

# A frontend built from other sources than the pinned ones must not pass for the validated one.
release = json.loads((ROOT.parent / "frontend-build/release.json").read_text())
for name, expected in release["build_inputs"].items():
    if hashlib.sha256((ROOT.parent / name).read_bytes()).hexdigest() != expected:
        errors.append(f"Compiler input changed; rebuild and validate a new frontend: {name}")

# Compile the frontend's own touch code: window-to-canvas mapping, back arrows, swipes and taps.
with tempfile.TemporaryDirectory() as work:
    for patch, header in (("stacked-panels", "es-core/src/StackedPanels.h"), ("game-paging", "es-core/src/components/ThorTouchGesture.h")):
        text = (ROOT / f"frontend/rgdds-{patch}.patch").read_text()
        body = text.split(f"+++ b/{header}\n", 1)[1].split("\n--- ", 1)[0]
        (Path(work) / Path(header).name).write_text("\n".join(l[1:] for l in body.splitlines() if l.startswith("+")) + "\n")
    (Path(work) / "test.cpp").write_text("""#undef NDEBUG
#include "StackedPanels.h"
#include "ThorTouchGesture.h"
#include <cassert>
void maps(int x, int y, int cx, int cy) { StackedPanels::windowToCanvas(x, y); assert(x == cx && y == cy); }
int main() {
  maps(0, 0, 960, 0); maps(1199, 719, 2159, 719);
  maps(120, 720, 2160, 0); maps(1079, 1439, 3119, 719);
  // Touches beside the narrower lower panel stay on it.
  maps(0, 800, 2160, 80); maps(1199, 800, 3119, 80);
  assert(ThorTouchGesture::libraryBackHit(1000, 40)); assert(ThorTouchGesture::libraryBackHit(2230, 40));
  assert(!ThorTouchGesture::libraryBackHit(2400, 40)); assert(!ThorTouchGesture::libraryBackHit(1000, 200));
  ThorTouchGesture g;
  g.begin(2600, 300, 100); assert(g.move(2607, 303) == 0); assert(g.tap(200));
  g.begin(2600, 300, 100); assert(g.move(2460, 300) == 2); assert(!g.tap(200));
  g.begin(2600, 300, 100); assert(g.move(2600, 360) == 0); assert(!g.tap(200));
  g.begin(2200, 300, 100); g.move(2100, 300); assert(!g.tap(200));
  g.begin(1500, 300, 100, 960, 2160); assert(g.move(1430, 300) == 1);
}""")
    subprocess.run(["c++", "-std=c++11", str(Path(work) / "test.cpp"), "-o", str(Path(work) / "test")], check=True)
    subprocess.run([str(Path(work) / "test")], check=True)

if errors:
    raise SystemExit("\n".join(errors))
print(f"PASS: XML and SVG parse; local references resolve; {checked} placements fit visible panels; touch mapping, palette contrast and shell syntax pass.")
subprocess.run([__import__('sys').executable, str(ROOT.parent / 'tools/check-logo-assets.py'), str(ROOT)], check=True)
