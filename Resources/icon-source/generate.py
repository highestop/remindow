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

本图标为 Apple Event Reminder 项目原创绘制，图形由时间区间两端与完成路径构成。
未使用图标库、第三方图形或已有品牌标志作为图形来源。

许可：允许随本项目使用、修改和分发本图形及其生成资源。
本文件记录图形来源，不改变项目其他代码或依赖的许可。
'''
(BUNDLE/'LICENSE.txt').write_text(license_text)
readme='''# Apple Event Reminder 原创图标

以两条竖向边界表示时间窗口，完成路径的终点与右侧边界重合。左边界是实体，右边界退为柔和的底层，主路径保持清楚。蓝色底与柔白几何形成简洁轮廓，没有日历装订、格线、数字或图标库图形。

- `AppIcon.icns`：当前 macOS App 使用的图标，包含全部 10 个 1x／2x 表示。
- `AppIcon-1024.png`：带透明外边距的 sRGB 主图。
- `AppIcon.appiconset/`：16、32、128、256、512 pt 的 1x／2x 资产。
- `AppIcon.iconset/`：可用系统 `iconutil` 重新打包 ICNS 的 PNG 集合。
- `Source/AppIcon.svg`：完整静态矢量构图；`Source/symbol.svg` 是透明原创前景。
- `LICENSE.txt`：原创资产来源与项目使用说明。

2026-12-07 按 [Apple 当前图标指南](https://developer.apple.com/design/human-interface-guidelines/app-icons) 的简洁、大块几何、可缩放和小尺寸识别原则绘制。图标源自本项目自己的几何设计，未使用图标技能的设计方案或图标库路径。

所有 PNG 尺寸独立从 SVG 渲染，16／32 pt 进行了小幅光学校正；ICNS 由 macOS `iconutil` 打包。PNG／ICNS 是静态兼容图标；未创建或声称验证 Icon Composer 原生 Liquid Glass 效果，未安装完整 Xcode。
'''
(BUNDLE/'README.md').write_text(readme)
manifest={'name':'Apple Event Reminder — Interval','created':'2026-12-07','artwork_origin':'original project geometry','rendering':'independent SVG rasterization; macOS iconutil packaging','source_sha256':hashlib.sha256((SOURCE/'AppIcon.svg').read_bytes()).hexdigest(),'representations':entries,'native_icon_composer':'not used','xcode_icon_compile':'not run'}
(BUNDLE/'BUILD.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n')
print(BUNDLE)
