"""只读公开素材页面，列出可公开下载的音频地址，不播放。"""
from pathlib import Path
import re, urllib.request
root = Path(__file__).parent  # 音频独立工作目录。
pages = {
 'mechanical':'https://opengameart.org/content/mechanical-sounds',
 'zap':'https://freesound.org/people/egomassive/sounds/536741/',
 'metal':'https://freesound.org/people/magnuswaker/sounds/614063/',
}
for name, url in pages.items():
 try:
  request = urllib.request.Request(url, headers={'User-Agent':'Mozilla/5.0'})
  body = urllib.request.urlopen(request, timeout=25).read().decode('utf-8')
  (root / (name + '_source.html')).write_text(body, encoding='utf-8')
  urls = re.findall(r'(?:https?:)?//[^\s\"<>]+(?:wav|mp3|ogg)(?:\?[^\s\"<>]*)?', body)
  print(name, sorted(set(urls)), flush=True)
 except Exception as error:
  print(name, type(error).__name__, str(error), flush=True)
