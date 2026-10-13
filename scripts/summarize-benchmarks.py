"""Summarize recorded complete-frame CSVs; keep raw samples alongside the summary."""
import csv
import json
import math
from pathlib import Path
from statistics import mean

root = Path(__file__).resolve().parent.parent
folder = root / 'docs/performance/perf-04/benchmarks'
result = {}
for path in sorted(folder.glob('*-frame-metrics.csv')):
    case = path.name.removesuffix('-frame-metrics.csv')
    phases = {}
    with path.open(encoding='utf-8-sig', newline='') as stream:
        for row in csv.DictReader(stream):
            phases.setdefault(row.pop('phase'), []).append({k: float(v) for k, v in row.items()})
    result[case] = {}
    for phase, rows in phases.items():
        frames = sorted(row['frame_ms'] for row in rows)
        summary = {'samples': len(rows), 'fps': 1000 / mean(frames)}
        for p in (.5, .95, .99):
            summary[f'p{int(p*100)}_ms'] = frames[max(0, math.ceil(len(frames)*p)-1)]
        summary['max_frame_ms'] = frames[-1]
        summary['long_frames'] = sum(t > 16.667 for t in frames)
        summary.update({f'mean_{key}': mean(row[key] for row in rows) for key in rows[0]})
        for key in ('simulation_debt_ms', 'enemies', 'projectiles', 'effects', 'objects', 'lua_mb'):
            summary[f'max_{key}'] = max(row[key] for row in rows)
        for label, window in (('first', rows[:min(60,len(rows))]), ('last', rows[-min(60,len(rows)):])):
            summary[f'{label}_lua_mb'] = mean(row['lua_mb'] for row in window)
            summary[f'{label}_debt_ms'] = mean(row['simulation_debt_ms'] for row in window)
        result[case][phase] = summary
(folder / 'summary.json').write_text(json.dumps(result, indent=2) + '\n', encoding='utf8')
print('Case | FPS | mean ms | p95 | p99 | update | draw | physics | steps | maximum debt ms')
for case, phases in result.items():
    row = phases.get('arena-enemies')
    if row:
        values = [row[k] for k in ('fps','mean_frame_ms','p95_ms','p99_ms','mean_update_ms','mean_draw_ms','mean_physics_ms','mean_steps','max_simulation_debt_ms')]
        print(case + ' | ' + ' | '.join(f'{v:.2f}' for v in values))
