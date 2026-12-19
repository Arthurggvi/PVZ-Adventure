"""下载已核实 CC0 的公开音频；无需账户、不付费、不播放。"""
from pathlib import Path
import hashlib, json, re, urllib.request
root = Path(__file__).parent  # 独立音频工作目录。
folder = root / 'sources'  # 原始素材保存位置。
folder.mkdir(exist_ok=True)
entries = []  # 保存来源、许可及校验和，便于重建。
base = 'https://opengameart.org/sites/default/files/'
for name in ['clank1','lightclunk1','lightclunk2','rattle1','squeakyclick1','squeakyclick2','mechanical1','mechanical2']:
 entries.append({'name':name+'.wav','url':base+name+'.wav','page':'https://opengameart.org/content/mechanical-sounds','author':'Brian MacIntosh (BMacZero)','license':'CC0-1.0','kind':'published mechanical impacts and ratchets; recording method unspecified'})
freesound = [
 ('zap','egomassive',536741,'Jacobs Ladder arc recording; edit of Parabolix CC0 recording'),
 ('heavy_metal','magnuswaker',614063,'XY microphone bedframe hit; processed by original author'),
 ('motor_struggle','Janosch-JR',479417,'Electric motor struggling against approximately 33 Hz relay'),
 ('motor_run','onursamli',846904,'Electric motor recorded with Zoom H5'),
]
for name, author, number, kind in freesound:
 page = f'https://freesound.org/people/{author}/sounds/{number}/'
 req = urllib.request.Request(page, headers={'User-Agent':'Mozilla/5.0'})
 body = urllib.request.urlopen(req, timeout=30).read().decode('utf-8')
 assert 'creativecommons.org/publicdomain/zero/1.0' in body, page
 (folder/(name+'_source.html')).write_text(body, encoding='utf-8')
 preview = re.search(r'https://cdn.freesound.org/previews/[^\s\"<>]+-hq\.mp3', body).group(0)
 entries.append({'name':name+'.mp3','url':preview,'page':page,'author':author,'license':'CC0-1.0','kind':kind,'download_type':'public HQ preview; original requires login'})
for item in entries:
 destination = folder/item['name']
 if not destination.exists():
  request = urllib.request.Request(item['url'], headers={'User-Agent':'Mozilla/5.0'})
  destination.write_bytes(urllib.request.urlopen(request, timeout=30).read())
 item['bytes'] = destination.stat().st_size
 item['sha256'] = hashlib.sha256(destination.read_bytes()).hexdigest()
 print(item['name'], item['bytes'], flush=True)
(root/'sources.json').write_text(json.dumps(entries, ensure_ascii=False, indent=2), encoding='utf-8')
