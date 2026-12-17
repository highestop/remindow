from pathlib import Path
from PIL import Image, ImageCms
import hashlib
import io
import json
import shutil
import subprocess
import resvg_py

import argparse

parser = argparse.ArgumentParser(description="Render the original Apple Event Reminder icon")
parser.add_argument("--output", type=Path, default=Path.cwd() / "AppIcon-rendered")
BUNDLE = parser.parse_args().output
BUNDLE.mkdir(parents=True,exist_ok=True)
SOURCE = BUNDLE / 'Source'
SOURCE.mkdir(exist_ok=True)
ICONSET = BUNDLE / 'AppIcon.iconset'
ICONSET.mkdir(exist_ok=True)
CATALOG = BUNDLE / 'AppIcon.appiconset'
CATALOG.mkdir(exist_ok=True)
ICC = ImageCms.ImageCmsProfile(ImageCms.createProfile('sRGB')).tobytes()

# Original geometry: a start and an end boundary frame a completion circle.
# Colors follow the system palette used by Reminders: orange, red and blue on a light surface.
symbol = '''<rect x="232" y="330" width="64" height="364" rx="32" fill="#FF9500"/>
<rect x="728" y="330" width="64" height="364" rx="32" fill="#FF3B30"/>
<circle cx="512" cy="512" r="168" fill="url(#done)"/>
<path d="M 436 516 L 492 572 L 596 460" fill="none" stroke="#FFFFFF" stroke-width="52" stroke-linecap="round" stroke-linejoin="round"/>'''
gradients = '''<linearGradient id="done" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#2A93FF"/><stop offset="1" stop-color="#0068E0"/></linearGradient>'''
background = '''<linearGradient id="surface" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#FFFFFF"/><stop offset="1" stop-color="#ECECF1"/></linearGradient>'''
surface = '''<rect x="96" y="96" width="832" height="832" rx="186" fill="url(#surface)"/>
<rect x="97" y="97" width="830" height="830" rx="185" fill="none" stroke="#000000" stroke-opacity="0.08" stroke-width="2"/>'''
def document(scale=1, background_on=True):
    defs = f'<defs>{gradients}{background if background_on else ""}</defs>'
    content = defs + (surface if background_on else '') + f'<g transform="translate(512 512) scale({scale}) translate(-512 -512)">{symbol}</g>'
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">\n{content}\n</svg>\n'

(SOURCE/'AppIcon.svg').write_text(document())
(SOURCE/'symbol.svg').write_text(document(background_on=False))

def render(svg, pixels, dest):
    # Each representation is rasterized independently from the original vector geometry.
    raw = resvg_py.svg_to_bytes(svg_string=svg,width=pixels*3,height=pixels*3,skip_system_fonts=True)
    image = Image.open(io.BytesIO(raw)).convert('RGBA').resize((pixels,pixels), Image.Resampling.LANCZOS)
    image.save(dest,optimize=True,icc_profile=ICC)
    assert image.getpixel((0,0))[3] == 0
    return image

entries=[]
for size in [16,32,128,256,512]:
    for scale in [1,2]:
        filename=f'icon_{size}x{size}'+('@2x' if scale == 2 else '')+'.png'
        optical = 1.10 if size == 16 else (1.04 if size == 32 else 1)
        render(document(optical),size*scale,ICONSET/filename)
        shutil.copy2(ICONSET/filename,CATALOG/filename)
        entries.append({'idiom':'mac','size':f'{size}x{size}','scale':f'{scale}x','filename':filename})
(CATALOG/'Contents.json').write_text(json.dumps({'images':entries,'info':{'version':1,'author':'xcode'}},indent=2)+'\n')
render(document(),1024,BUNDLE/'AppIcon-1024.png')
subprocess.run(['/usr/bin/iconutil','-c','icns',str(ICONSET),'-o',str(BUNDLE/'AppIcon.icns')],check=True)

shutil.copy2(Path(__file__).with_name('LICENSE.txt'), BUNDLE / 'LICENSE.txt')
readme='''# Apple Event Reminder Original Icon

An orange start boundary and a red end boundary frame a blue completion circle with a white check. The light surface and system orange, red and blue follow the palette of Apple Reminders without reusing its artwork.

- `AppIcon.icns` contains all ten 1x and 2x representations used by the macOS app.
- `AppIcon-1024.png` is the sRGB master image with a transparent margin.
- `AppIcon.appiconset/` contains 1x and 2x assets at 16, 32, 128, 256, and 512 points.
- `AppIcon.iconset/` contains the PNGs that macOS `iconutil` can package as an ICNS.
- `Source/AppIcon.svg` contains the complete static vector artwork. `Source/symbol.svg` contains the original foreground on a transparent background.
- `LICENSE.txt` records the original asset provenance and terms of use.

The project drew the icon on December 7, 2026, and redrew it on December 17, 2026, with simple, large shapes that remain recognizable at small sizes. The geometry is original to this project. [Apple app icon guidelines](https://developer.apple.com/design/human-interface-guidelines/app-icons)

Each PNG size renders directly from SVG. The 16- and 32-point versions use minor optical adjustments. macOS `iconutil` packages the ICNS. The build produces static PNG and ICNS assets using Command Line Tools. It does not use Icon Composer or validate native Liquid Glass rendering.
'''
(BUNDLE/'README.md').write_text(readme)
manifest={'name':'Apple Event Reminder — Interval','created':'2026-12-07','updated':'2026-12-17','artwork_origin':'original project geometry','rendering':'independent SVG rasterization; macOS iconutil packaging','source_sha256':hashlib.sha256((SOURCE/'AppIcon.svg').read_bytes()).hexdigest(),'representations':entries,'native_icon_composer':'not used','xcode_icon_compile':'not run'}
(BUNDLE/'BUILD.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n')
print(BUNDLE)
