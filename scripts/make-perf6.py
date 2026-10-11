"""Package a prototype activation without editing PERF5 release archives."""
from pathlib import Path
from zipfile import ZipFile,ZipInfo,ZIP_DEFLATED
import argparse
root=Path(__file__).resolve().parent.parent
p=argparse.ArgumentParser();p.add_argument('--mode',choices=('none','objects','graphics','both','batch','both-batch'),required=True)
p.add_argument('--ui',choices=('New','Legacy'),default='New');a=p.parse_args()
source=root/'.tools/perf6-control'/('new.love' if a.ui=='New' else 'legacy.love')
out=root/'.tools'/('perf6-'+a.mode+'-'+a.ui.lower()+'.love')
with ZipFile(source) as z,ZipFile(out,'w',ZIP_DEFLATED) as dest:
 def write(name,data):
  info=ZipInfo(name,(1980,1,1,0,0,0));info.compress_type=ZIP_DEFLATED;dest.writestr(info,data)
 for name in z.namelist():
  data=z.read(name)
  if name=='main.lua':
   data+=b"\nlocal p6load=love.load\nfunction love.load(...) p6load(...);require('perf6').install(require('perf6_config')) end\n"
  write(name,data)
 write('perf6.lua',(root/'port/perf6.lua').read_bytes())
 write('perf6_config.lua',f"return {{objects={str(a.mode in ('objects','both','both-batch')).lower()},graphics={str(a.mode in ('graphics','both','batch','both-batch')).lower()},batch={str(a.mode in ('batch','both-batch')).lower()}}}\n")
print(out)
