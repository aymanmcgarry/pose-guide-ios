import json,sys
D=json.load(open('/home/user/pose-guide-ios/App/Resources/poses.json'))
O=[('#1B3BFF','#fff','#F2C3A2','#FF4A1C','#fff','#FFB21A','#0B0F2E','#fff','#2A1712'),('#00704F','#fff','#8A4B2F','#CDBBFF','#fff','#FFB21A','#0B0F2E','#fff','#140C0C'),('#FFC4BB','#0B0F2E','#B9744C','#6D0F33','#6D0F33','#1B3BFF','#0B0F2E','#0B0F2E','#3A2018'),('#FFB21A','#0B0F2E','#5B2F21','#0B0F2E','#1B3BFF','#fff','#6D0F33','#0B0F2E','#0F0A0B'),('#6D0F33','#fff','#E3A982','#FF4A1C','#CDBBFF','#fff','#1B3BFF','#fff','#1C0A0A'),('#CDBBFF','#0B0F2E','#8A4B2F','#1B3BFF','#0B0F2E','#FF4A1C','#fff','#0B0F2E','#140C0C'),('#FF4A1C','#0B0F2E','#5B2F21','#fff','#0B0F2E','#CDBBFF','#1B3BFF','#0B0F2E','#0F0A0B')]
h=''
for i,p in enumerate(D):
    o=O[i%7];b=''.join(f'<path d="{p[k]}" fill="{c}" fill-rule="evenodd"/>' for k,c in zip(('outline','top','bottom','top2','bottom2','shoes','hair'),o[2:]) if k in p)
    h+=f'<div style="background:{o[0]};color:{o[1]};width:200px;height:230px;padding:10px;box-sizing:border-box;font:700 14px Archivo"><div style="height:22px">{p["title"]}</div><svg viewBox="0 0 {p["w"]} {p["h"]}" style="width:180px;height:185px">{b}</svg></div>'
open('/tmp/w/p/sheet.html','w').write(f'<style>@font-face{{font-family:Archivo;src:url(/tmp/w/font/PSArchivo-Bold.ttf)}}*{{margin:0}}</style><div style="display:flex;flex-wrap:wrap;width:2000px">{h}</div>')
