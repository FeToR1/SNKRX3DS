"""Convert the test's actual 3DS BGR framebuffers into native-resolution PNGs."""
import os
from pathlib import Path
from PIL import Image

root = Path(__file__).resolve().parent.parent
source = Path(os.environ['APPDATA']) / 'Azahar/sdmc/save/snkrx3ds-benchmark'
target = root / 'docs/screenshots'
target.mkdir(parents=True, exist_ok=True)
for name in ('shop', 'team', 'arena', 'classes', 'items', 'options', 'passives', 'full-team', 'hero-info', 'artifact-info', 'battle-artifact', 'arena-clear'):
    for screen in ('top', 'bottom'):
        stem = 'ui-' + name + '-' + screen
        width, height = map(int, (source / (stem + '.size')).read_text().split(','))
        bitmap = Image.frombytes('RGB', (width, height), (source / (stem + '.bgr')).read_bytes(), 'raw', 'BGR')
        bitmap = bitmap.transpose(Image.Transpose.ROTATE_90)
        bitmap.save(target / (name + '-' + screen + '.png'))
print('Exported actual GPU captures: 400x240 top / 320x240 bottom.')
