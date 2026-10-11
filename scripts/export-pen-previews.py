"""Name the native pen.dev exports and compose a readable two-screen overview."""
import hashlib
import json
from pathlib import Path
import shutil
from PIL import Image, ImageDraw, ImageFont

root = Path(__file__).resolve().parent.parent
doc_path = root/'untitled.pen'
document = json.loads(doc_path.read_text(encoding='utf8'))
target = root/'docs/design/pen'
sections = ['shop','artifacts','arena','inspect','passives','victory']
names = ['SHOP','ARTIFACTS','ARENA','HOLD TO INSPECT','CHOOSE A PASSIVE','ARENA CLEAR']
overview = Image.new('RGB',(1360,1150),'#242424')
draw = ImageDraw.Draw(overview)
font = ImageFont.truetype('C:/Windows/Fonts/arial.ttf',16)
manifest = {'document':'untitled.pen','document_sha256':hashlib.sha256(doc_path.read_bytes()).hexdigest(),
            'coordinates':'port/design.lua','sections':{}}
for node in document['children']:
    source = target/(node['id']+'.png')
    if node['name'].startswith('01 '): destination=target/'references.png'
    elif node['name'].startswith('02 '): destination=target/'components.png'
    elif '/ TOP ' in node['name'] or '/ TOUCH ' in node['name']:
        i = int(node['name'][:2])-3
        screen = 'top' if '/ TOP ' in node['name'] else 'bottom'
        destination = target/(sections[i]+'-'+screen+'.png')
        manifest['sections'].setdefault(sections[i],{})[screen]={'node':node['id'],'file':destination.name,
            'width':node['width'],'height':node['height']}
        image=Image.open(source).convert('RGB').resize((node['width'],node['height']),Image.Resampling.NEAREST)
        x,y=24+(i%3)*444,20+(i//3)*570
        if screen=='top':
            draw.text((x,y),names[i]+'  /  400x240 + 320x240',font=font,fill='#dadada')
            overview.paste(image,(x,y+42))
        else: overview.paste(image,(x+40,y+302))
    else: continue
    shutil.copy2(source,destination)
overview.save(target/'overview.png')
(target/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2),encoding='utf8')
for node in document['children']:
    exported = target/(node['id']+'.png')
    if exported.resolve().parent != target.resolve(): raise ValueError('Invalid exported node path')
    if exported.exists(): exported.unlink()
print('Exported reference board, design system and six native two-screen mockups.')
