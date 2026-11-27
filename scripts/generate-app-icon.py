#!/usr/bin/env python3
"""Render RepoShell's geometric icon and resize one master for every size (Pillow)."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageCms
import json
ROOT = Path(__file__).resolve().parents[1]
BG, FOREGROUND = '#248288', '#FFFFFF'
PROFILE = ImageCms.ImageCmsProfile(ImageCms.createProfile('sRGB')).tobytes()

def render(size):
    scale = 4
    image = Image.new('RGB', (size * scale, size * scale), BG)
    draw = ImageDraw.Draw(image)
    unit = size * scale / 1024
    def dot(x,y,r,color):
        draw.ellipse(tuple(v*unit for v in (x-r,y-r,x+r,y+r)),fill=color)
    def line(points,color,width=52):
        draw.line([(x*unit,y*unit) for x,y in points],fill=color,width=round(width*unit),joint='curve')
        for x,y in points: dot(x,y,width/2,color)
    # The underscore and graph trunk share their center at (600, 748).
    line([(280,616),(376,682),(280,748)],FOREGROUND,58)
    line([(510,748),(690,748)],FOREGROUND,54)
    line([(600,748),(600,266)],FOREGROUND,54)
    line([(600,524),(448,424),(448,358)],FOREGROUND)
    dot(448,348,43,FOREGROUND)
    line([(600,610),(752,510),(752,454)],FOREGROUND)
    dot(752,444,43,FOREGROUND)
    dot(600,266,65,FOREGROUND)
    return image.resize((size,size),Image.Resampling.LANCZOS)

master = render(1024)

def icon(size):
    return master.resize((size,size),Image.Resampling.LANCZOS)

assets=ROOT/'RepoShell/Assets.xcassets/AppIcon.appiconset'
assets.mkdir(parents=True,exist_ok=True)
master.save(assets/'AppIcon.png',icc_profile=PROFILE)
images=[{'filename':'AppIcon.png','idiom':'universal','platform':'ios','size':'1024x1024'}]
for idiom,points,scales in [('iphone',[20,29,40,60],[2,3]),('ipad',[20,29,40,76],[1,2]),('ipad',[83.5],[2])]:
    for point in points:
        for scale in scales:
            name=f'AppIcon-{idiom}-{point:g}@{scale}x.png'
            # Preserve the same artwork and proportions at every logical size.
            im=icon(round(point*scale))
            im.save(assets/name,icc_profile=PROFILE)
            images.append({'filename':name,'idiom':idiom,'size':f'{point:g}x{point:g}','scale':f'{scale}x'})
(assets/'Contents.json').write_text(json.dumps({'images':images,'info':{'author':'xcode','version':1}},indent=2)+'\n')
output=ROOT/'docs/images'; output.mkdir(parents=True,exist_ok=True)
master.save(output/'reposhell-icon.png',icc_profile=PROFILE)
for size in [60,29]: icon(size).save(output/f'reposhell-icon-{size}.png',icc_profile=PROFILE)
preview=Image.new('RGB',(1200,600),'#E4DED3')
preview.paste(icon(512),(40,44))
preview.paste(icon(60).resize((240,240),Image.Resampling.NEAREST),(650,100))
preview.paste(icon(29).resize((174,174),Image.Resampling.NEAREST),(960,133))
preview.save(output/'reposhell-icon-preview.png',icc_profile=PROFILE)
