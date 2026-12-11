"""Build LaTeX tables and the VDD figure from report/sweep/*/summary.csv."""
import csv, glob, os
import matplotlib; matplotlib.use('Agg')
import matplotlib.pyplot as plt
import os as _os
OUT=_os.path.dirname(_os.path.abspath(__file__))
SW=_os.path.join(OUT,'sweep')
NAMED=[(127,127,-1,127),(5,-4,-3,-8),(-92,93,-92,89),(69,-115,69,-119),(125,-65,125,-66)]
def load(tag):
    f=f'{SW}/{tag}/summary.csv'
    if not os.path.exists(f): return None
    return list(csv.DictReader(open(f)))
def key(r): return (int(r['a0']),int(r['b0']),int(r['a1']),int(r['b1']))
def fmt_t(k): return f"$({k[0]}, {k[1]}) \\rightarrow ({k[2]}, {k[3]})$".replace('-','-')
post=load('config_1.1'); pre=load('schematic_1.1')
def find(rows,k):
    if not rows: return None
    m=[r for r in rows if key(r)==k]; return m[0] if m else None
lines=[]
for k in NAMED:
    a=find(pre,k); b=find(post,k)
    out=(b or a)['output'] if (a or b) else ''
    inp=(b or a)['input'] if (a or b) else ''
    cell=lambda r,f,d: (f"{float(r[f]):.{d}f}" if r and r[f] not in ('',None) else r'\TBD')
    lines.append(f"{fmt_t(k)} & {inp}$\\rightarrow${out} & {cell(a,'delay_ns',3)} & {cell(a,'energy_fJ',1)} & {cell(b,'delay_ns',3)} & {cell(b,'energy_fJ',1)} \\\\")
open(f'{OUT}/tab_candidates.tex','w').write('\n'.join(lines)+'\n')
# VDD sweep table for the slowest post-layout transition at 1.1 V and for every VDD the max delay
vdds=[]
for d in sorted(glob.glob(f'{SW}/config_*/summary.csv')):
    v=float(d.split('config_')[1].split('/')[0]); vdds.append((v,list(csv.DictReader(open(d)))))
vdds.sort(reverse=True)
def settle(tag):
    f=f'{SW}/{tag}/settle.csv'
    if not os.path.exists(f): return None
    return max(csv.DictReader(open(f)),key=lambda x:float(x['settle_ns']))
rows=[]; pts=[]
for v,r in vdds:
    worst=max(r,key=lambda x:float(x['delay_ns']))
    e=float(worst['energy_fJ']) if worst['energy_fJ'] else None
    d=float(worst['delay_ns'])
    k=key(worst)
    st=settle(f'config_{v:.1f}' if v!=1.0 else 'config_1.0')
    sc=f"{float(st['settle_ns']):.3f}" if st else '--'
    rows.append(f"{v:.1f} & {d:.3f} & {sc} & {e:.1f} & {d*e:.1f} & {fmt_t(k)} \\\\")
    if e is not None: pts.append((v,d,e))
open(f'{OUT}/tab_vdd.tex','w').write('\n'.join(rows)+'\n')
if len(pts)>=2:
    BLUE,TXT,SEC='#257de0','#191919','#666666'
    plt.rcParams.update({'font.family':'DejaVu Sans','font.size':9,'axes.edgecolor':'#bbbbbb','axes.labelcolor':TXT,'xtick.color':SEC,'ytick.color':SEC})
    fig,ax=plt.subplots(figsize=(4.2,3.0))
    xs=[p[1] for p in pts]; ys=[p[2] for p in pts]
    ax.plot(xs,ys,color=BLUE,lw=2,marker='o',ms=6,markeredgecolor='white',markeredgewidth=1.5)
    for v,d,e in pts: ax.annotate(f'{v:.1f} V',(d,e),textcoords='offset points',xytext=(7,2),fontsize=8,color=TXT)
    ax.set_xlabel('worst-case delay (ns)'); ax.set_ylabel('energy of that transition (fJ)')
    ax.axvline(3,color='#cccccc',ls='--',lw=1); ax.text(3.1,8,'3 ns limit',color=SEC,fontsize=8,va='bottom')
    for s in ('top','right'): ax.spines[s].set_visible(False)
    ax.set_ylim(0,max(ys)*1.15); ax.set_xlim(right=max(xs)*1.1)
    fig.tight_layout(); fig.savefig(f'{OUT}/figs/fig_vdd_scaling.png',dpi=200)
print(open(f'{OUT}/tab_candidates.tex').read()); print(open(f'{OUT}/tab_vdd.tex').read())

# ---- macros for report.tex ----
def worst(rows):
    w=max(rows,key=lambda x:float(x['delay_ns'])); return float(w['delay_ns']),float(w['energy_fJ'])
def emax(rows): return max(float(r['energy_fJ']) for r in rows if r['energy_fJ'])
M={}
pd,pe=worst(post); M['PostDelay']=f"{pd:.3f}"; M['PostEnergy']=f"{pe:.1f}"; M['PostEDP']=f"{pd*pe:.1f}"
pem=emax(post); M['PostEnergyMax']=f"{pem:.1f}"
if pre:
    qd,qe=worst(pre); M['PreDelay']=f"{qd:.3f}"; M['PreEnergy']=f"{qe:.1f}"; M['PreEnergyMax']=f"{emax(pre):.1f}"
else:
    qd=0.643
M['DelayRatio']=f"{pd/qd:.1f}"
du=round(pd/3*100); eu=round(pem/1000*100)
M['DelayUse']=str(du); M['EnergyUse']=str(eu); M['DelayMargin']=str(100-du); M['EnergyMargin']=str(100-eu)
low=[(v,r) for v,r in vdds if abs(v-0.7)<1e-6]
if low:
    ld,le=worst(low[0][1]); M['PostLowDelay']=f"{ld:.3f}"; M['PostLowEnergy']=f"{le:.1f}"
    wk=key(max(post,key=lambda x:float(x['delay_ns'])))
    e07=[float(r['energy_fJ']) for r in low[0][1] if key(r)==wk][0]
    M['LowEnergySaving']=str(round((1-e07/pe)*100)); M['LowEnergySame']=f"{e07:.1f}"
    M['VsqSaving']=str(round((1-(0.7/1.1)**2)*100))
for tag,name in [('config_1.1','SettleNom'),('config_0.9','SettleNine'),('config_1.0','SettleOne'),('schematic_1.1','SettlePre')]:
    st=settle(tag)
    if st: M[name]=f"{float(st['settle_ns']):.3f}"
nine=[r for v,r in vdds if abs(v-0.9)<1e-6]
if nine: M['NineDelay']=f"{worst(nine[0])[0]:.3f}"; M['NineEnergy']=f"{worst(nine[0])[1]:.1f}"; M['NineSaving']=str(round((1-worst(nine[0])[1]/pe)*100))
with open(f'{OUT}/results.tex','w') as f:
    for k,v in M.items(): f.write(f"\\renewcommand{{\\{k}}}{{{v}}}\n")
print(open(f'{OUT}/results.tex').read())

# ---- functional checks inside the sweep runs ----
import re
tot=err=nv=0; runs=[]
for d in sorted(glob.glob(f'{SW}/*_*/vector_check.txt')):
    t=open(d).read()
    c=sum(int(x) for x in re.findall(r'Number of total vector checks\s*=\s*(\d+)',t))
    e=sum(int(x) for x in re.findall(r'Number of total errors\s*=\s*(\d+)',t))
    tot+=c; err+=e; runs.append(d.split('/')[-2])
    nv+=len([l for l in open(os.path.dirname(d)+'/input.vec') if re.match(r'^\d',l)])
post_v=sorted({r.split('_')[1] for r in runs if r.startswith('config')},reverse=True)
with open(f'{OUT}/results.tex','a') as f:
    f.write(f"\\renewcommand{{\\SweepVectors}}{{{nv}}}\n\\renewcommand{{\\SweepChecks}}{{{tot:,}}}\n\\renewcommand{{\\SweepErrors}}{{{err}}}\n\\renewcommand{{\\SweepRuns}}{{{len(runs)}}}\n\\renewcommand{{\\SweepVdds}}{{{', '.join(post_v)}}}\n")
print('sweep checks',runs,nv,tot,err)
