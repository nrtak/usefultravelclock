from PIL import Image, ImageDraw, ImageFont
from pathlib import Path
import math, subprocess, textwrap, os
ROOT=Path(__file__).resolve().parent
SCREENS=Path(os.environ.get('TRIP_TUTORIAL_SCREENS', ROOT/'screens'))
OUT=(ROOT.parent/'App'/'Resources' if ROOT.name=='scripts' else ROOT)/'Trip_Info_Quick_Tour.mp4'
OUT.parent.mkdir(parents=True, exist_ok=True)
W,H=600,1400
FPS=24
BLUE='#187CF5'; INK='#192637'
def font(n,bold=False):
    return ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans'+('-Bold' if bold else '')+'.ttf',n)
chapters=[
 ('Currency',['01-currency'], 'Choose two currencies and enter a price on either side.', 'Tap the arrows to swap currencies.', (.38,.32)),
 ('Multiple prices',['02-multiple'], 'Choose Add prices. Check + or −, then use the total.', 'Example: ¥500 + ¥400 + ¥650 = ¥1,550', (.43,.48)),
 ('Camera and photos',['03-camera','04-prices'], 'In Scan, point at marked prices and review the results.', 'Generated camera scene · check the From currency.', (.50,.64)),
 ('Save a conversion',['05-save','05-save-note'], 'Keep the photo, enter a useful note, then tap Save.', 'Example: Coffee at the station cafe', (.48,.64)),
 ('Open a saved entry',['06-saved','06-saved-detail'], 'Open Saved and select the entry to revisit its photo and note.', 'The original amount and dated estimate stay together.', (.40,.32)),
 ('Clocks',['00-home'], 'Tap a clock to choose a city. Use the slider to compare local times.', 'Home and destination show their own local dates.', (.28,.38)),
 ('Compare times',['08-world-now','08-world-compare','08-world-now'], 'Move the slider to compare. Return to now restores live clocks.', 'Zero is centered. Every displayed city shifts together.', (.54,.77)),
 ('Full-screen clock',['00-home'], 'Tap the expand button for the time on this iPhone.', 'Swipe to change faces or tap the moon for Bedside mode.', (.08,.10)),
 ('Alarms',['28-alarms','28-city-alarm'], 'Choose a city and its local time.', 'Check both dates before saving your alarm.', (.5,.42)),
 ('Reorder cities and tabs',['13-reorder'], 'Hold an extra city or a bottom tab. Drag it, then tap Done.', 'Home and Destination remain the two main clock cards.', (.50,.94)),
 ('Settings',['15-settings','15-settings-help'], 'Choose appearance and clock options. Enable Lock app if wanted.', 'Open Help & about for the app guide and version.', (.52,.43)),
 ('Before you go offline',['16-offline'], 'Refresh exchange rates.', 'Saved entries and clocks work offline.', (.48,.55)),
]
images={name:Image.open(SCREENS/(name+'.png')).convert('RGB') for _,names,*_ in chapters for name in names}
def draw_hand(im,x,y,t):
    d=ImageDraw.Draw(im)
    radius=16+3*math.sin(t*5)
    d.ellipse((x-radius,y-radius,x+radius,y+radius),outline=BLUE,width=3)
    # Clear outlined pointing finger, with its fingertip at the target.
    points=[(x-7,y+40),(x-7,y+7),(x-5,y+1),(x,y-2),(x+5,y+1),(x+7,y+7),(x+7,y+26),(x+13,y+20),(x+18,y+21),(x+22,y+26),(x+28,y+23),(x+34,y+29),(x+39,y+29),(x+44,y+36),(x+43,y+60),(x+32,y+78),(x+4,y+78),(x-15,y+53),(x-16,y+44),(x-11,y+40)]
    d.polygon(points,fill='white',outline=INK,width=3)
    d.line([(x+7,y+27),(x+7,y+47)],fill=INK,width=2)
    d.line([(x+22,y+29),(x+22,y+48)],fill=INK,width=2)
    d.line([(x+34,y+33),(x+34,y+48)],fill=INK,width=2)
process=subprocess.Popen(['ffmpeg','-y','-v','error','-f','rawvideo','-pix_fmt','rgb24','-s',f'{W}x{H}','-r',str(FPS),'-i','-','-an','-c:v','libx264','-preset','fast','-crf','23','-pix_fmt','yuv420p','-movflags','+faststart',str(OUT)],stdin=subprocess.PIPE)
contact=[]
for frame in range(len(chapters)*6*FPS):
    t=frame/FPS; index=int(t//6); local=t%6
    title,names,body,detail,target=chapters[index]
    name=names[min(len(names)-1,int(local/6*len(names)))]
    original=images[name]
    # Video framing removes the empty OS status-bar area. Camera chapters zoom
    # to the working controls and sample scene; simulator-only errors are below.
    bottom=2200 if name in ['03-camera','04-prices'] else original.height-60
    original=original.crop((0,140,original.width,bottom))
    screen=original.copy();screen.thumbnail((W-24,1100),Image.Resampling.LANCZOS)
    left=(W-screen.width)//2;top=100
    im=Image.new('RGB',(W,H),'#F6F8FB');im.paste(screen,(left,top))
    d=ImageDraw.Draw(im)
    d.text((20,18),f'{index+1:02d} / {len(chapters)}',font=font(16),fill=BLUE)
    d.text((20,43),title,font=font(25,True),fill=INK)
    d.text((W-20,20),'Example data · silent',font=font(14),fill='#607088',anchor='ra')
    y=1220
    for line in textwrap.wrap(body,width=49):
        d.text((20,y),line,font=font(20,True),fill=INK);y+=29
    for line in textwrap.wrap(detail,width=57):
        d.text((20,y+8),line,font=font(17),fill='#59697D');y+=25
    d.rectangle((20,H-15,W-20,H-10),fill='#DCE4EF')
    d.rectangle((20,H-15,20+(W-40)*t/(len(chapters)*6),H-10),fill=BLUE)
    x=left+screen.width*target[0];y=top+screen.height*target[1]
    if local>.5:draw_hand(im,x,y,local)
    if frame%144==80:contact.append(im.resize((180,420)))
    process.stdin.write(im.tobytes())
process.stdin.close()
if process.wait():raise SystemExit('Video encoding failed')
sheet=Image.new('RGB',(5*180,math.ceil(len(chapters)/5)*420),'white')
for i,im in enumerate(contact):sheet.paste(im,((i%5)*180,(i//5)*420))
sheet.save(ROOT/'tutorial-contact.jpg',quality=90)
print(OUT)
