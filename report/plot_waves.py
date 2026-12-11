import csv, os
import matplotlib; matplotlib.use('Agg')
import matplotlib.pyplot as plt
SW = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'sweep') + '/'
POST, PRE = SW + 'config_1.1/', SW + 'schematic_1.1/'
VDD, TH = 1.1, 0.55

def load(d, n):
    f = d + f'wave_{n}.csv'
    if not os.path.exists(f): return None
    t, y = [], []
    for r in csv.DictReader(open(f)):
        t.append(float(r['time_s']) * 1e9); y.append(float(r['value']))
    return t, y

def cross(w, t0, t1, last=False):
    t, y = w; out = None
    for i in range(1, len(t)):
        if t[i] < t0 or t[i - 1] > t1: continue
        if (y[i - 1] - TH) * (y[i] - TH) < 0:
            x = t[i - 1] + (TH - y[i - 1]) * (t[i] - t[i - 1]) / (y[i] - y[i - 1])
            if not last: return x
            out = x
    return out

def window(w, a, b):
    t, y = w
    p = [(x, v) for x, v in zip(t, y) if a <= x <= b]
    return [a] + [x for x, _ in p], [p[0][1]] + [v for _, v in p]

BLUE, ORANGE, AQUA, TXT, SEC = '#257de0', '#f47230', '#00b894', '#191919', '#666666'
plt.rcParams.update({'font.family': 'DejaVu Sans', 'font.size': 9, 'axes.edgecolor': '#bbbbbb',
                     'axes.labelcolor': TXT, 'xtick.color': SEC, 'ytick.color': SEC})
fig, axs = plt.subplots(1, 2, figsize=(7.2, 2.9), sharey=True)
cases = [('a7', 'p15', 10, '(127, 127) → (−1, 127)'), ('b2', 'p13', 50, '(−92, 93) → (−92, 89)')]
have_pre = False
for ax, (i, o, ts, title) in zip(axs, cases):
    a, b = ts - 0.5, ts + 3
    wi, wo = load(POST, i), load(POST, o)
    wp = load(PRE, o)
    ax.plot(*window(wi, a, b), color=BLUE, lw=2, label='input')
    if wp:
        have_pre = True
        ax.plot(*window(wp, a, b), color=AQUA, lw=2, label='output, pre-layout')
    ax.plot(*window(wo, a, b), color=ORANGE, lw=2, label='output, post-layout')
    ax.axhline(TH, color='#cccccc', lw=1, ls='--', zorder=0)
    x0 = cross(wi, a, b); x1 = cross(wo, a, b, last=True)
    ax.annotate('', xy=(x1, TH), xytext=(x0, TH), arrowprops=dict(arrowstyle='<->', color=TXT, lw=1))
    ax.text(x1 + 0.1, TH, f'{x1 - x0:.3f} ns', ha='left', va='center', color=TXT, backgroundcolor='white')
    if wp:
        xp = cross(wp, a, b, last=True)
        ax.annotate('', xy=(xp, 0.27), xytext=(x0, 0.27), arrowprops=dict(arrowstyle='<->', color=TXT, lw=1))
        ax.plot([x0, x0], [0.27, TH], color='#cccccc', lw=0.8, zorder=0)
        ax.plot([xp, xp], [0.27, TH], color='#cccccc', lw=0.8, zorder=0)
        ax.text(xp + 0.1, 0.27, f'{xp - x0:.3f} ns', ha='left', va='center', color=TXT)
    ax.text(a + 0.05, 1.02, i, color=TXT, fontweight='bold')
    ax.text(b - 0.05, 1.02 if window(wo, a, b)[1][-1] > TH else 0.05, o, color=TXT, fontweight='bold', ha='right')
    ax.set_title(title, fontsize=9, color=TXT)
    ax.set_xlim(a, b); ax.set_xticks([ts, ts + 1, ts + 2, ts + 3]); ax.set_xlabel('time (ns)')
    for s in ('top', 'right'): ax.spines[s].set_visible(False)
axs[0].set_ylabel('voltage (V)')
h, l = axs[0].get_legend_handles_labels()
fig.legend(h, l, loc='upper center', ncol=len(l), frameon=False, fontsize=8, bbox_to_anchor=(0.5, 1.0))
fig.tight_layout(rect=(0, 0, 1, 0.92))
fig.savefig(SW + '../figs/fig_postlayout_timing.png', dpi=200)
print('pre-layout waves:', have_pre)
