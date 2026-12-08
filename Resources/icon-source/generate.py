from pathlib import Path
from math import hypot
from PIL import Image, ImageCms
import hashlib
import io
import json
import shutil
import subprocess
import zipfile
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

# Original geometry: two time boundaries with a completion path meeting the end boundary.
def disk(x, y, r):
    return f'M {x-r} {y} A {r} {r} 0 1 0 {x+r} {y} A {r} {r} 0 1 0 {x-r} {y} Z'

def ribbon(a, b, radius):
    dx, dy = b[0]-a[0], b[1]-a[1]
    length = hypot(dx, dy)
    nx, ny = -dy/length*radius, dx/length*radius
    points = [(a[0]+nx,a[1]+ny),(b[0]+nx,b[1]+ny),(b[0]-nx,b[1]-ny),(a[0]-nx,a[1]-ny)]
    return 'M ' + ' L '.join(f'{x:.4f} {y:.4f}' for x,y in points) + ' Z'

A, B, C = (399,508), (496,605), (716,365)
check = ' '.join([ribbon(A,B,39),ribbon(B,C,39),disk(*A,39),disk(*B,39),disk(*C,39)])
symbol = f'''<rect x="272" y="330" width="72" height="364" rx="36" fill="#E4ECFF"/>
<rect x="680" y="330" width="72" height="364" rx="36" fill="#D9E3FF" opacity="0.28"/>
<path d="{check}" fill="#F8FAFF"/>'''
background = '''<defs><linearGradient id="surface" x1="0.1" y1="0" x2="0.9" y2="1"><stop stop-color="#597BCC"/><stop offset="1" stop-color="#3A55A4"/></linearGradient></defs>
<rect x="96" y="96" width="832" height="832" rx="186" fill="url(#surface)"/>'''
def document(scale=1, background_on=True):
    content = (background if background_on else '') + f'<g transform="translate(512 512) scale({scale}) translate(-512 -512)">{symbol}</g>'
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

license_text='''Apple Event Reminder — Original Icon Artwork

Copyright (c) 2026 Apple Event Reminder project contributors.

The artwork was created for Apple Event Reminder. Its geometry consists of two boundaries for a time window and a completion path.
The artwork does not use an icon library, third-party graphics, or an existing brand mark as its source.

Permission is granted to use, modify, and distribute the artwork and its generated assets with this project.
This file records the origin of the artwork and does not change the terms that apply to other project code or dependencies.
'''
(BUNDLE/'LICENSE.txt').write_text(license_text)
readme='''# Apple Event Reminder Original Icon

Two vertical boundaries represent a time window. The end of the completion path meets the right boundary. The left boundary is solid and the right boundary recedes into a softer layer to keep the main path clear. The blue background and soft white geometry form a simple silhouette.

- `AppIcon.icns` contains all ten 1x and 2x representations used by the macOS app.
- `AppIcon-1024.png` is the sRGB master image with a transparent margin.
- `AppIcon.appiconset/` contains 1x and 2x assets at 16, 32, 128, 256, and 512 points.
- `AppIcon.iconset/` contains the PNGs that macOS `iconutil` can package as an ICNS.
- `Source/AppIcon.svg` contains the complete static vector artwork. `Source/symbol.svg` contains the original foreground on a transparent background.
- `LICENSE.txt` records the original asset provenance and terms of use.

The project drew the icon on December 7, 2026, with simple, large shapes that remain recognizable at small sizes. The geometry is original to this project. [Apple app icon guidelines](https://developer.apple.com/design/human-interface-guidelines/app-icons)

Each PNG size renders directly from SVG. The 16- and 32-point versions use minor optical adjustments. macOS `iconutil` packages the ICNS. The build produces static PNG and ICNS assets using Command Line Tools. It does not use Icon Composer or validate native Liquid Glass rendering.
'''
(BUNDLE/'README.md').write_text(readme)
manifest={'name':'Apple Event Reminder — Interval','created':'2026-12-07','artwork_origin':'original project geometry','rendering':'independent SVG rasterization; macOS iconutil packaging','source_sha256':hashlib.sha256((SOURCE/'AppIcon.svg').read_bytes()).hexdigest(),'representations':entries,'native_icon_composer':'not used','xcode_icon_compile':'not run'}
(BUNDLE/'BUILD.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n')
print(BUNDLE)
