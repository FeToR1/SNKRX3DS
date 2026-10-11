"""Prepare native-resolution pen.dev layers from SNKRX fonts and sprite assets.

Writes MCP execute arguments; pen-client.py applies them to the live canvas.
Pixel text remains a separate layer with source font/content metadata.
"""
import argparse
import hashlib
import json
import math
import re
from pathlib import Path
from PIL import Image, ImageColor, ImageDraw, ImageFont

root = Path(__file__).resolve().parent.parent
assets = root / 'design/pen-assets'
assets.mkdir(parents=True, exist_ok=True)
parser = argparse.ArgumentParser()
parser.add_argument('stage', choices=['components','shop','items','battle','inspect','passives','victory','export'])
args = parser.parse_args()
design_source = (root/'port/design.lua').read_text(encoding='utf8')
geometry = {name: {key:int(value) for key,value in re.findall(r'(\w+)\s*=\s*(\d+)',body)}
            for name,body in re.findall(r'(\w+)\s*=\s*\{([^}]*)\}',design_source)}
palette = {'bg':'#303030','fg':'#dadada','yellow':'#facf00','green':'#8bbf40',
           'red':'#e91d39','blue':'#019bd6','orange':'#f07021','purple':'#8e559e',
           'button':'#363636','muted':'#9f9f9f'}

def rect(name,x,y,w,h,fill,radius=0,**kw):
    return dict(type='rectangle',name=name,x=x,y=y,width=w,height=h,fill=fill,
                **({'cornerRadius':radius} if radius else {}),**kw)

def text(content,x,y,size=16,tint='fg',heading=False,width=None):
    layername = content
    color = palette.get(tint,tint)
    fontname = 'FatPixelFont.ttf' if heading else 'PixulBrush.ttf'
    font = ImageFont.truetype(str(root/'upstream/SNKRX/assets/fonts'/fontname),8)
    scale = size/(24 if heading else 16) * (.9 if heading else 1)
    if width:
        if font.getlength(content)*scale>width: scale=12/16
        while font.getlength(content)*scale>width and len(content)>1: content=content[:-1]
    bbox=font.getbbox(content)
    w=max(1,math.ceil(font.getlength(content)))
    h=max(1,bbox[3]-min(0,bbox[1]))
    name=hashlib.sha256(f'pixel-v2|{content}|{fontname}|{size}|{scale}|{color}'.encode()).hexdigest()[:16]+'.png'
    image=Image.new('RGBA',(w,h))
    ImageDraw.Draw(image).text((0,-min(0,bbox[1])),content,font=font,fill=color)
    image=image.resize((max(1,round(w*scale)),max(1,round(h*scale))),Image.Resampling.NEAREST)
    w,h=image.size
    image.save(assets/name)
    return rect(layername,x,y,w,h,{'type':'image','url':'./design/pen-assets/'+name,'mode':'stretch'},
                metadata={'type':'snkrx-text','content':layername,'font':fontname,'fontSize':size,'color':color})

def sprite(name,x,y,size=20,tint=None):
    path=root/'upstream/SNKRX/assets/images'/(name+'.png')
    im=Image.open(path).convert('RGBA')
    url='./upstream/SNKRX/assets/images/'+name+'.png'
    if tint:
        color=palette.get(tint,tint)
        filename=name+'-'+color.lstrip('#')+'.png'
        colored=Image.new('RGBA',im.size,ImageColor.getrgb(color)+(255,))
        colored.putalpha(im.getchannel('A')); colored.save(assets/filename)
        url='./design/pen-assets/'+filename
    w,h=im.size; scale=size/max(w,h)
    return rect(name+' original icon',x-w*scale/2,y-h*scale/2,w*scale,h*scale,
                {'type':'image','url':url,'mode':'contain'})

def frame(name,x,y,w,h,children,fill='bg'):
    return dict(type='frame',name=name,x=x,y=y,width=w,height=h,layout='none',clip=True,
                fill=palette.get(fill,fill),placeholder=True,children=children)

def button(label,x,y,w,h=24,primary=False,selected=False):
    fg='bg' if primary else ('yellow' if selected else 'fg')
    result=[rect(label+' touch target',x,y,w,h-2,palette['green'] if primary else palette['button'],4)]
    if selected: result.append(rect(label+' focus',x,y,w,h-2,'#00000000',4,stroke=palette['yellow'],strokeWidth=1))
    labelnode=text(label,x+5,y+4,tint=fg,width=w-10)
    result.append(labelnode)
    return result

heroes=[('swordsman','yellow','warrior'),('archer','green','ranger'),('chronomancer','blue','mage'),
        ('scout','red','rogue'),('cleric','green','healer'),('engineer','orange','conjurer')]
items=[('centipede','Centipede'),('ouroboros_technique_r','Ouroboros R'),('ouroboros_technique_l','Ouroboros L'),
       ('amplify','Amplify'),('resonance','Resonance'),('ballista','Ballista')]

def party():
    nodes=[text('PARTY  6/12',10,6,24,'yellow',True),text('CLASSES',228,10,20,'fg',True)]
    for i,(hero,tint,cls) in enumerate(heroes):
        d=geometry['party']; x,y=d['x']+(i//6)*d['columnStep'],d['y']+(i%6)*d['rowStep']
        nodes.extend([rect(hero+' tier',x,y+4,10,10,palette[tint],2),
                      text(str(i+1)+'. '+hero,x+13,y,tint=tint,width=d['nameWidth']),
                      text('reserve 0/0',x+13,y+14,12,'muted')])
    for i,(hero,tint,cls) in enumerate(heroes):
        d=geometry['classes']; x,y=d['x']+(i//8)*d['columnStep'],d['y']+(i%8)*d['rowStep']
        nodes.extend([sprite(cls,x+8,y+10,16,'muted'),text(cls,x+21,y,12,tint,width=60),
                      text('1 / L0',x+21,y+12,12,'muted')])
    nodes.append(text('Hold a hero / item to inspect.',10,220,width=205))
    return nodes

def shop(held=False):
    nodes=[text('SHOP  34g  /  Lv.4',8,3,24,'yellow',True)]
    for i,name in enumerate(['shop','team','items']): nodes+=button(name,6+i*105,28,98,27,selected=name=='shop')
    for i,(hero,tint,cls) in enumerate(heroes[:3]):
        d=geometry['shop']; x,y=d['heroX']+i*d['heroStep'],d['heroY']
        nodes.extend([rect(hero+' tier icon',x+38,y+9,22,22,palette[tint],4),
                      text('1',x+45,y+12,tint='bg'),text(hero,x+5,y+35,tint=tint,width=88),
                      rect(cls+' badge',x+40,y+51,18,22,palette[tint],4),sprite(cls,x+49,y+62,14,'bg'),
                      text('1g',x+7,y+72,tint='yellow')])
        if held and i==0:
            nodes.extend([rect('Held hero outline',x,y,98,86,'#00000000',4,stroke=palette['yellow'],strokeWidth=1),
                          rect('Long press progress',x+3,y+85,92,2,palette['yellow'],1)])
    nodes+=button('Reroll 2g',6,157,99,32)+button('Lock',111,157,99,32)+button('Shop Lv.2',216,157,98,32)
    nodes.append(text('items',8,192,12))
    d=geometry['shop']
    for i,(name,title) in enumerate(items): nodes.append(sprite(name,d['itemX']+d['itemW']/2+i*d['itemStep'],d['itemY']+d['itemH']/2-1,18))
    nodes+=button('Options',6,215,135)+button('GO!',216,215,98,primary=True)
    if held: nodes+=button('More',149,215,59)+button('x',286,3,28)
    return nodes

def detail(hero=False):
    title='SWORDSMAN' if hero else 'CENTIPEDE'
    nodes=[rect('Description panel',4,4,392,232,palette['bg'],7,stroke='#434343',strokeWidth=1)]
    if hero: nodes.append(rect('Hero color',13,14,22,22,palette['yellow'],4))
    else: nodes.append(sprite('centipede',25,26,24))
    nodes.append(text(title,46,15,24,'yellow',True,width=335))
    lines=['Warrior','Deals damage in an area; extra damage per unit hit.','Lv.3: the swordsman\'s damage is doubled.'] if hero else ['+10%/+20%/+30% movement speed']
    for i,line in enumerate(lines): nodes.append(text(line,14,48+i*17,width=372))
    nodes.append(text('Hold to inspect / More to turn the page',14,215,tint='muted',width=372))
    return nodes

def itemshop():
    nodes=[text('SHOP  34g  /  Lv.4',8,3,24,'yellow',True)]
    for i,name in enumerate(['shop','team','items']): nodes+=button(name,6+i*105,28,98,27,selected=name=='items')
    for i,(name,title) in enumerate(items):
        x,y=6+(i%2)*157,62+(i//2)*42
        nodes.extend([sprite(name,x+22,y+18,28),text(title,x+42,y+5,width=104),text('Lv.1  0/2',x+42,y+23,tint='yellow',width=104)])
    nodes+=button('Prev',6,192,70,20)+button('Next',81,192,70,20)+button('Sell item',158,192,156,20)
    nodes+=button('Options',6,215,135)+button('More',149,215,59)+button('GO!',216,215,98,primary=True)+button('x',286,3,28)
    return nodes

def battle_top(victory=False):
    im=Image.open(root/'upstream/SNKRX/assets/media/screenshot12.png')
    im.crop((148,110,1680,972)).resize((392,220),Image.Resampling.NEAREST).save(assets/'arena-scene.png')
    nodes=[rect('Arena scene — original game reference',4,10,392,220,
                {'type':'image','url':'./design/pen-assets/arena-scene.png','mode':'stretch'})]
    if victory:
        title=text('ARENA CLEAR!',0,30,32,'green',True)
        title['x']=200-title['width']/2
        nodes.extend([rect('Arena clear banner',35,20,330,53,palette['bg'],8),title])
    return nodes

def battle_bottom():
    nodes=[text('LEVEL 4',8,4,24,'yellow',True),text('Wave 3/5   Gold 34',8,29),*button('Classes',240,27,74,23)]
    for i,(hero,tint,cls) in enumerate(heroes):
        x,y=8+(i//6)*156,52+(i%6)*geometry['battle']['teamRow']
        nodes.extend([rect(hero+' marker',x,y+4,8,8,palette[tint],2),text(str(i+1)+'. '+hero+' Lv.1',x+13,y,tint=tint,width=136),
                      rect(hero+' HP track',x+13,y+15,120,3,'#3b3b42'),rect(hero+' HP',x+13,y+15,120-i*11,3,palette[tint]),
                      rect(hero+' cooldown',x+13,y+19,76,1,palette['yellow'])])
    nodes.append(text('ARTIFACTS',8,168,12,'muted'))
    d=geometry['battle']
    for i,(name,title) in enumerate(items): nodes.append(sprite(name,d['itemX']+d['itemW']/2+i*d['itemStep'],d['itemY']+d['itemH']/2-1,20))
    nodes+=button('LEFT',6,d['controlY'],99,d['controlH'],selected=True)+button('RIGHT',111,d['controlY'],99,d['controlH'])+button('Pause',216,d['controlY'],98,d['controlH'])
    return nodes

def passives():
    nodes=[text('CHOOSE AN ITEM',8,4,24,'yellow',True)]
    for i,(name,title) in enumerate([('ballista','Ballista'),('centipede','Centipede'),('amplify','Amplify')]):
        x,y=6+(i%2)*157,50+(i//2)*65
        nodes.extend([sprite(name,x+22,y+27,30),text(title,x+42,y+5,width=104)])
    nodes+=button('Reroll',6,191,151,34)
    return nodes

data=[]
if args.stage=='components':
    nodes=[dict(type='text',name='Design system heading',x=24,y=20,content='02 / ORIGINAL STYLE • 3DS COMPONENTS',fontFamily='Inter',fontSize=22,fontWeight='700',fill=palette['fg'])]
    for i,(name,tint) in enumerate(palette.items()):
        if name in ['button','muted']: continue
        x=24+i*120
        nodes.extend([rect(name+' color swatch',x,66,72,22,tint,4),dict(type='text',name=name+' color value',x=x,y=99,content=name+'\n'+tint,fontFamily='Inter',fontSize=13,fill=palette['fg'])])
    nodes.extend([text('SHOP / ARENA CLEAR!',24,148,24,'yellow',True),text('Original PixulBrush / hold to inspect',24,194)])
    nodes+=button('Reroll 2g',580,158,99,32)+button('GO!',710,158,98,32,primary=True)+button('LEFT',840,158,99,32,selected=True)
    nodes.append(dict(type='text',name='Hardware and interaction specifications',x=1010,y=148,width=320,textGrowth='fixed-width',content='Top 400 × 240 · Bottom 320 × 240\nHold 450 ms → details on top\nTap → original game action\nLEFT / RIGHT → stylus steering',fontFamily='Inter',fontSize=14,fill=palette['fg']))
    data=[frame('02 — SNKRX palette, typography and touch components',0,1000,1370,260,nodes,'#242424')]
elif args.stage!='export':
    configs={'shop':(0,1360,'03 / SHOP',party,shop),
             'items':(460,1360,'04 / ARTIFACTS',detail,itemshop),
             'battle':(920,1360,'05 / ARENA',battle_top,battle_bottom),
             'inspect':(1380,1360,'06 / HOLD TO INSPECT',lambda:detail(True),lambda:shop(True)),
             'passives':(0,1960,'07 / CHOOSE A PASSIVE',detail,passives),
             'victory':(460,1960,'08 / ARENA CLEAR',lambda:battle_top(True),battle_bottom)}
    x,y,title,top,bottom=configs[args.stage]
    data=[frame(title+' / state label',x,y-40,400,30,[dict(type='text',name=title,x=0,y=3,content=title,fontFamily='Inter',fontSize=17,fontWeight='700',fill=palette['fg'])],'#242424'),
          frame(title+' / TOP 400×240',x,y,400,240,top()),frame(title+' / TOUCH 320×240',x+40,y+260,320,240,bottom())]

if args.stage=='export':
    snippet="const roots=Get((n,c)=>c.depth===0?{id:n.id,name:n.name}:undefined); Print(roots); Get((n,c)=>n.enabled!==false&&c.problems&&Print(n.name,c.problems)); Export(roots.map(n=>n.id),'png','"+(root/'docs/design/pen').as_posix()+"',{scale:2});"
else:
    snippet="const add=(p,n)=>{const {children,...v}=n;const id=Insert(p,v);for(const c of children||[])add(id,c);return id;};const revise=(id,n)=>{const {children,type,...v}=n;Update(id,{...v,enabled:true});const old=Get(id,{depth:1}).children||[];const used=new Set();for(const [i,c] of (children||[]).entries()){const match=old.find(o=>o.name===c.name&&!used.has(o.id))||(!used.has(old[i]?.id)&&old[i]?.type===c.type?old[i]:undefined);if(match){used.add(match.id);revise(match.id,c);}else add(id,c);}for(const o of old)if(!used.has(o.id)&&o.metadata?.type==='snkrx-text')Update(o.id,{enabled:false});};const sections="+json.dumps(data,ensure_ascii=False)+";const ids=[];for(const section of sections){const existing=Get((n,c)=>c.depth===0&&n.name===section.name?n.id:undefined)[0];const id=existing||add(document,section);if(existing)revise(id,section);Get(id,(n,c)=>n.enabled!==false&&c.problems&&Print(n.name,c.problems));Update(id,{placeholder:false});ids.push(id);}TakeScreenshot(ids.slice(-2));"
target=root/'.tools'/('pen-'+args.stage+'.json')
target.write_text(json.dumps({'filePath':str(root/'untitled.pen'),'input':snippet},ensure_ascii=False),encoding='utf8')
print(target)
