"""Call the installed pen.dev MCP bridge against the local VS Code canvas."""
import argparse
import json
from pathlib import Path
import queue
import subprocess
import threading
import sys
sys.stdout.reconfigure(encoding='utf8')

p = argparse.ArgumentParser()
p.add_argument('tool', nargs='?', default='list')
p.add_argument('--args', type=Path)
p.add_argument('--output', type=Path)
p.add_argument('--images', type=Path)
a = p.parse_args()
extensions = sorted((Path.home()/'.vscode/extensions').glob('highagency.pencildev-*/out/mcp-server-windows-x64.exe'),
                    key=lambda path: tuple(int(n) for n in path.parent.parent.name.rsplit('-',1)[1].split('.')))
if not extensions: raise SystemExit('The pen.dev VS Code extension is not installed.')
exe = extensions[-1]
startup = subprocess.STARTUPINFO()
startup.dwFlags |= subprocess.STARTF_USESHOWWINDOW
startup.wShowWindow = 0
proc = subprocess.Popen([str(exe), '--app', 'visual_studio_code', '--agent', 'Codex'],
                        stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                        text=True, encoding='utf8', startupinfo=startup)
messages = queue.Queue()
def read():
    for line in proc.stdout:
        try: messages.put(json.loads(line))
        except json.JSONDecodeError: pass
threading.Thread(target=read, daemon=True).start()
def send(message):
    proc.stdin.write(json.dumps(message) + '\n'); proc.stdin.flush()
def request(id, method, params):
    send({'jsonrpc': '2.0', 'id': id, 'method': method, 'params': params})
    while True:
        response = messages.get(timeout=90)
        if response.get('id') == id:
            if 'error' in response: raise RuntimeError(response['error'])
            return response['result']
try:
    request(1, 'initialize', {'protocolVersion': '2024-11-05', 'capabilities': {},
                            'clientInfo': {'name': 'snkrx3ds-design', 'version': '1'}})
    send({'jsonrpc': '2.0', 'method': 'notifications/initialized'})
    if a.tool == 'list': result = request(2, 'tools/list', {})
    else:
        args = json.loads(a.args.read_text(encoding='utf8')) if a.args else {}
        result = request(2, 'tools/call', {'name': a.tool, 'arguments': args})
    if a.output:
        a.output.parent.mkdir(parents=True, exist_ok=True)
        a.output.write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding='utf8')
    for block in result.get('content', []):
        if block.get('type') == 'text': print(block['text'])
        elif block.get('type') == 'image' and a.images:
            import base64
            a.images.mkdir(parents=True, exist_ok=True)
            filename = a.images / f'{a.tool}-{len(list(a.images.glob(a.tool + "-*")))}.png'
            filename.write_bytes(base64.b64decode(block['data']))
            print(f'Screenshot: {filename.resolve()}')
    if a.tool == 'list':
        print(json.dumps(result, ensure_ascii=False, indent=2))
    if result.get('isError'): sys.exit(1)
finally:
    proc.terminate()
    try: proc.wait(timeout=5)
    except subprocess.TimeoutExpired: proc.kill()
