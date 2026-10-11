"""Reproducible payload: sorted entries, fixed ZIP metadata and build provenance."""
import argparse
import hashlib
import json
import subprocess
from pathlib import Path
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED, ZIP_STORED

root = Path(__file__).resolve().parent.parent
parser = argparse.ArgumentParser()
parser.add_argument('archive', type=Path)
parser.add_argument('--runtime', type=Path, required=True)
parser.add_argument('--ui', required=True)
parser.add_argument('--optimizations', choices=('On', 'Off'), required=True)
args = parser.parse_args()
sha = lambda data: hashlib.sha256(data).hexdigest()
with ZipFile(args.archive) as source:
    entries = {name: source.read(name) for name in source.namelist()}
manifest = {
    'upstream_commit': subprocess.check_output(['git', '-C', str(root/'upstream/SNKRX'), 'rev-parse', 'HEAD'], text=True).strip(),
    'runtime_sha256': sha(args.runtime.read_bytes()),
    'ui': args.ui,
    'optimizations': args.optimizations,
    'payload_sha256': {name: sha(data) for name, data in sorted(entries.items())},
}
entries['build_manifest.json'] = (json.dumps(manifest, sort_keys=True, indent=2)+'\n').encode()
temporary = args.archive.with_suffix('.normalized.tmp')
with ZipFile(temporary, 'w', compression=ZIP_DEFLATED, compresslevel=9) as target:
    for name, data in sorted(entries.items()):
        info = ZipInfo(name, date_time=(2000, 1, 1, 0, 0, 0))
        info.create_system = 3
        info.external_attr = 0o100644 << 16
        # OGG is already compressed. Store it so music seeks do not repeatedly
        # inflate the whole ZIP member during Vorbis startup/streaming.
        info.compress_type = ZIP_STORED if name.endswith('.ogg') else ZIP_DEFLATED
        target.writestr(info, data, compress_type=info.compress_type, compresslevel=9)
temporary.replace(args.archive)
print('Reproducible payload SHA256: '+sha(args.archive.read_bytes()))
