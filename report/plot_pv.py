"""DRC/LVS figure: key lines from the PVS reports in report/pv/pintext."""
import os, re
import matplotlib; matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.patches import FancyBboxPatch
H = os.path.dirname(os.path.abspath(__file__)); P = os.path.join(H, 'pv', 'pintext')
drc = open(os.path.join(P, 'drc_summary.txt')).read()
cls = open(os.path.join(P, 'lvs_cls_head.txt')).read()
run = open(os.path.join(P, 'lvs_key.txt')).read()
g = lambda pat, s: re.search(pat, s, re.M).group(1).strip()
drc_lines = [
    ('Rule deck', 'gpdk045 pvlDRC.rul'),
    ('Primary cell', g(r'Layout Primary Cell\s*:\s*(\S+)', drc)),
    ('Rule checks', g(r'Total DRC RuleChecks\s*:\s*(.+)', drc)),
    ('Original geometry', g(r'^Total Original Geometry\s*:\s*(.+)$', drc)),
    ('Total DRC results', g(r'Total DRC Results\s*:\s*(.+)', drc)),
]
m = re.search(r'(\d+) insts vs (\d+) insts', run)
pins = re.search(r'MULT8\s*\|\s*(\d+)\s*:\s*(\d+)\s*\|\s*(\d+)\s*:\s*(\d+)\s*\|\s*(\w+)', cls)
lvs_lines = [
    ('Rule deck', 'gpdk045 pvlLVS.rul'),
    ('Top cell', g(r'Top Cell\s*:\s*(.+)', cls)),
    ('Devices lay:sch', f'{m.group(1)} : {m.group(2)}'),
    ('Pins lay:sch', f'{pins.group(1)} : {pins.group(2)} ({pins.group(5)})'),
    ('ERC / extraction', 'empty / clean'),
    ('Run result', g(r'Run Result\s*:\s*(\S+)', cls)),
]
TXT, SEC, BG = '#191919', '#666666', '#f4f4f4'
fig, axs = plt.subplots(1, 2, figsize=(7.2, 2.1))
for ax, title, lines, key in [(axs[0], 'PVS DRC summary', drc_lines, 'Total DRC results'),
                              (axs[1], 'PVS LVS comparison', lvs_lines, 'Run result')]:
    ax.set_axis_off(); ax.set_xlim(0, 1); ax.set_ylim(0, 1)
    ax.add_patch(FancyBboxPatch((0.01, 0.02), 0.98, 0.8, boxstyle='round,pad=0,rounding_size=0.03', fc=BG, ec='#d0d0d0', lw=0.8))
    ax.text(0.02, 0.92, title, fontsize=9.5, fontweight='bold', color=TXT, va='center')
    y = 0.72
    for k, v in lines:
        bold = k == key
        ax.text(0.05, y, k, family='DejaVu Sans Mono', fontsize=7.6, color=SEC, va='center')
        ax.text(0.46, y, v, family='DejaVu Sans Mono', fontsize=7.6, color=TXT, va='center', fontweight='bold' if bold else 'normal')
        y -= 0.115
fig.tight_layout(pad=0.3)
fig.savefig(os.path.join(H, 'figs', 'fig_drc_lvs.png'), dpi=220)
print(drc_lines, lvs_lines)
