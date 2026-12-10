#!/usr/bin/env bash
# Read-only analysis of existing MULT8 results. Does not launch Spectre.
set -euo pipefail
TB="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SIM_ROOT="${SIM_ROOT:-$HOME/simulation/final/MULT8_TB}"
LOG=""; VECTOR=""
usage() { echo "Usage: $0 [--log /path/to/input_tran.veclog] [--vector /path/to/matching.vec]"; }
die() { echo "ERROR: $*" >&2; exit 1; }
while (($#)); do
  case "$1" in
    --log) (($# >= 2)) || die 'Missing --log value'; LOG="$2"; shift 2;;
    --vector) (($# >= 2)) || die 'Missing --vector value'; VECTOR="$2"; shift 2;;
    -h|--help) usage; exit 0;;
    *) usage; die "Unknown argument $1";;
  esac
done
command -v python3 >/dev/null || die 'python3 not found'
command -v ocean >/dev/null || die 'ocean not found; launch from your Cadence-configured shell'
if [[ -z "$LOG" ]]; then
  [[ -d "$SIM_ROOT" ]] || die "No simulation directory: $SIM_ROOT"
  LOG=$(find "$SIM_ROOT" -name '*.veclog' -printf '%T@ %p\n' | sort -nr | sed -n '1s/^[^ ]* //p')
fi
[[ -n "$LOG" && -f "$LOG" ]] || die 'No vector check log found'
LOG=$(realpath "$LOG")
NETDIR=$(dirname "$LOG")
PSF="$(dirname "$NETDIR")/psf"
NETLIST="$NETDIR/input.scs"
[[ -f "$NETLIST" && -f "$PSF/logFile" ]] || die "Missing matching netlist or PSF in $(dirname "$NETDIR")"
[[ -f "$PSF/spectre.out" ]] || die 'Missing Spectre completion log'
grep -Eq 'spectre completes with 0 errors' "$PSF/spectre.out" || die 'Spectre has not completed successfully (or completion format differs)'
if [[ -z "$VECTOR" ]]; then
  VECTOR="$TB/input.vec"
  [[ -f "$VECTOR" ]] || die 'Missing input.vec'
  [[ ! "$VECTOR" -nt "$LOG" ]] || die 'input.vec is newer than simulation log; use --vector with the matching saved vector file'
fi
VECTOR=$(realpath "$VECTOR")
[[ -f "$VECTOR" ]] || die 'Vector file not found'
mkdir -p "$TB/results"
OUT=$(mktemp -d "$TB/results/ppa_$(date +%Y%m%d_%H%M%S)_XXXXXX")
mkdir "$OUT/waves"
cp "$VECTOR" "$OUT/input.vec"
cp "$LOG" "$OUT/vector_check.txt"
cp "$NETLIST" "$OUT/input.scs"
printf 'PSF: %s\nVector: %s\nNetlist: %s\nOutput: %s\n' "$PSF" "$VECTOR" "$NETLIST" "$OUT" | tee "$OUT/source.txt"
grep -i 'view name' "$NETLIST" | sort | uniq -c | tee -a "$OUT/source.txt" || true
cat > "$OUT/export_ppa.il" <<'SKILL_EOF'
; Read-only export of one completed transient result; no simulator run.
procedure(m8DumpWave(w path)
  let((x y fp n k)
    unless(w error("Missing waveform for %s\n" path))
    x=drGetWaveformXVec(w)
    y=drGetWaveformYVec(w)
    n=drVectorLength(x)
    unless(n==drVectorLength(y) error("Mismatched waveform vectors\n"))
    fp=outfile(path "w")
    unless(fp error("Cannot write %s\n" path))
    fprintf(fp "time_s,value\n")
    for(k 0 n-1
      fprintf(fp "%.16g,%.16g\n" drGetElem(x k) drGetElem(y k))
    )
    close(fp)
  )
)
procedure(m8Export(psfDir outDir)
  let((name wave prefix j)
    openResults(psfDir)
    selectResult('tran)
    printf("Available signals: %L\n" outputs())
    printf("Exporting from %s\n" psfDir)
    foreach(prefix list("a" "b" "p")
      for(j 0 if(prefix=="p" then 15 else 7)
        name=sprintf(nil "%s%d" prefix j)
        wave=v(strcat("/" name))
        m8DumpWave(wave strcat(outDir "/" name ".csv"))
      )
    )
    printf("32 voltage waveforms exported.\n")
  )
)
; Optional current export, only after confirming source terminal name with outputs().
procedure(m8ExportCurrent(psfDir outDir terminal)
  openResults(psfDir)
  selectResult('tran)
  m8DumpWave(i(terminal) strcat(outDir "/supply.csv"))
)
SKILL_EOF
cat > "$OUT/analyze_ppa.py" <<'PY_EOF'
#!/usr/bin/env python3
"""Analyze MULT8 voltage waveforms exported by export_ppa.il. Python standard library only."""
import argparse, csv, math
from bisect import bisect_left, bisect_right
from pathlib import Path

class Wave:
    def __init__(self, path):
        self.t, self.y = [], []
        with path.open() as f:
            for row in csv.DictReader(f):
                t, y = float(row['time_s']), float(row['value'])
                if not (math.isfinite(t) and math.isfinite(y)):
                    raise ValueError(f'Nonfinite sample: {path}')
                if self.t and t <= self.t[-1]:
                    raise ValueError(f'Non-increasing sample times: {path}')
                self.t.append(t); self.y.append(y)
        if len(self.t) < 2: raise ValueError(f'Too few samples: {path}')
    def at(self,t):
        if t < self.t[0]-1e-18 or t > self.t[-1]+1e-18:
            raise ValueError(f'Waveform does not cover {t:g} s')
        k=bisect_left(self.t,t)
        if k==0: return self.y[0]
        if k==len(self.t): return self.y[-1]
        a,b=self.t[k-1],self.t[k]
        return self.y[k-1]+(self.y[k]-self.y[k-1])*(t-a)/(b-a)
    def window(self,a,b):
        l,r=bisect_right(self.t,a),bisect_left(self.t,b)
        return [(a,self.at(a)), *zip(self.t[l:r],self.y[l:r]), (b,self.at(b))]
    def crossings(self,a,b,threshold):
        pts=self.window(a,b); found=[]
        for (t0,y0),(t1,y1) in zip(pts,pts[1:]):
            if y0<threshold<=y1: direction=1
            elif y0>threshold>=y1: direction=-1
            else: continue
            found.append((t0+(t1-t0)*(threshold-y0)/(y1-y0),direction))
        return found
    def integral(self,a,b):
        pts=self.window(a,b)
        return sum((t1-t0)*(y0+y1)/2 for (t0,y0),(t1,y1) in zip(pts,pts[1:]))

def parse_vec(path):
    rows=[]; vdd=None; names=None; tunit=None; voh=None; vol=None
    for line in path.read_text().splitlines():
        f=line.split()
        if not f: continue
        if f[0]=='vname': names=f[1:]
        if f[0]=='vih': vdd=float(f[1])
        if f[0]=='voh': voh=float(f[1])
        if f[0]=='vol': vol=float(f[1])
        if f[0]=='tunit': tunit=f[1]
        try: t=float(f[0])*1e-9
        except ValueError: continue
        if len(f)!=33 or any(x not in ('0','1') for x in f[1:]):
            raise ValueError(f'Invalid vector row: {line}')
        rows.append((t,dict(zip(names,map(int,f[1:])))))
    expected={f'{p}{j}' for p,n in [('a',8),('b',8),('p',16)] for j in range(n)}
    if tunit!='ns' or not names or set(names)!=expected or len(names)!=32 or not vdd or voh is None or vol is None or len(rows)<2:
        raise ValueError('Unsupported vector header or insufficient rows')
    dt=rows[1][0]-rows[0][0]
    if dt<=0 or any(abs(t1-t0-dt)>1e-15 for (t0,_),(t1,_) in zip(rows,rows[1:])):
        raise ValueError('Expected uniform positive vector interval')
    return rows,vdd,voh,vol,dt

def operand(bits,p):
    n=sum(bits[f'{p}{i}']<<i for i in range(8)); return n if n<128 else n-256

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('vector',type=Path); p.add_argument('waves',type=Path)
    p.add_argument('--report',type=Path,default=Path('ppa_transitions.csv'))
    p.add_argument('--current-sign',type=int,choices=[-1,1],help='Required to report energy if supply.csv exists; -1 for current entering positive terminal of VDD source, +1 for current into DUT.')
    args=p.parse_args()
    rows,vdd,voh,vol,dt=parse_vec(args.vector)
    inputs=[f'{p}{j}' for p in 'ab' for j in range(8)]; outputs=[f'p{j}' for j in range(16)]
    waves={name:Wave(args.waves/f'{name}.csv') for name in inputs+outputs}
    current=Wave(args.waves/'supply.csv') if args.current_sign is not None else None
    results=[]; problems=[]; skipped=0; same_product=0
    half=vdd/2; guard=.1e-9
    def valid(w,t,bit): return w.at(t)>=voh if bit else w.at(t)<=vol
    for idx in range(1,len(rows)):
        t,new=rows[idx]; _,old=rows[idx-1]; a,b=t-guard,t+dt-guard
        label=f'row {idx}, {t*1e9:.6g} ns'
        bad=[n for n in inputs+outputs if not valid(waves[n],a,old[n]) or not valid(waves[n],b,new[n])]
        if bad:
            problems.append(f'{label}: initial/final logic invalid: {", ".join(bad)}'); continue
        changed=[n for n in inputs if old[n]!=new[n]]
        changed_out=[n for n in outputs if old[n]!=new[n]]
        if not changed: skipped+=1; continue
        if not changed_out: same_product+=1; continue
        triggers=[]; invalid=[]
        for n in changed:
            c=waves[n].crossings(a,b,half)
            if len(c)!=1 or c[0][1]!=(1 if new[n] else -1): invalid.append(n)
            else: triggers.append((c[0][0],n))
        if invalid:
            problems.append(f'{label}: ambiguous input crossing: {", ".join(invalid)}'); continue
        start,trigger=min(triggers); measured=[]
        for n in changed_out:
            c=waves[n].crossings(a,b,half)
            if not c or c[-1][1]!=(1 if new[n] else -1) or c[-1][0]<start:
                invalid.append(n)
            else: measured.append((c[-1][0]-start,n,len(c)))
        if invalid:
            problems.append(f'{label}: invalid output crossing: {", ".join(invalid)}'); continue
        delay,out,count=max(measured)
        energy='' if current is None else args.current_sign*vdd*current.integral(t,t+dt)*1e15
        results.append(dict(row=idx,time_ns=t*1e9,a0=operand(old,'a'),b0=operand(old,'b'),a1=operand(new,'a'),b1=operand(new,'b'),input=trigger,output=out,delay_ns=delay*1e9,output_crossings=count,energy_fJ=energy))
    fields=['row','time_ns','a0','b0','a1','b1','input','output','delay_ns','output_crossings','energy_fJ']
    results.sort(key=lambda r:r['delay_ns'],reverse=True)
    with args.report.open('w') as f:
        writer=csv.DictWriter(f,fieldnames=fields); writer.writeheader(); writer.writerows(results)
    print(f'Measured {len(results)} transitions; {same_product} unchanged products; {skipped} repeated inputs; {len(problems)} invalid transitions.')
    for problem in problems: print('INVALID:',problem)
    if not results: raise SystemExit('No valid measured transitions.')
    print('Top 5 measured delays:')
    for r in results[:5]:
        print(f"{r['delay_ns']:.6f} ns, ({r['a0']},{r['b0']}) -> ({r['a1']},{r['b1']}), {r['input']} -> {r['output']}, t={r['time_ns']:.6g} ns, output crossings={r['output_crossings']}")
    r=results[0]
    print(f"Worst measured transition: --mode worst --transition {r['a0']} {r['b0']} {r['a1']} {r['b1']}")
    if current is not None: print(f"Energy for worst measured transition over one vector period: {r['energy_fJ']:.6g} fJ (includes leakage; verify current sign and integration window).")
    print('CSV:',args.report)
    if problems: raise SystemExit('WARNING: incomplete measurement; do not treat the ranking as final.')

if __name__=='__main__': main()
PY_EOF
# Confirm all 16 outputs passed the expected number of checks before analyzing.
python3 - "$OUT" <<'PY_CHECK'
import sys,re
from pathlib import Path
out=Path(sys.argv[1]); sys.path.insert(0,str(out))
from analyze_ppa import parse_vec
rows,*_=parse_vec(out/'input.vec')
s=(out/'vector_check.txt').read_text()
blocks=re.split(r'\*+VectorCheck of logic state for (p\d+):',s)
found={}
for pin,body in zip(blocks[1::2],blocks[2::2]):
    counts=re.search(r'Number of total vector checks\s*=\s*(\d+)',body)
    errors=re.search(r'Number of total errors\s*=\s*(\d+)',body)
    if not counts or not errors or pin in found: sys.exit('Invalid vector log: '+pin)
    found[pin]=(int(counts[1]),int(errors[1]))
if found!={f'p{i}':(len(rows),0) for i in range(16)}:
    sys.exit('Vector log does not match expected passing results: '+str(found))
print(f'Functional checks: {len(rows)} vectors, {16*len(rows)} output-bit checks, zero errors.')
PY_CHECK
# Construct a batch script with safely quoted SKILL strings.
python3 - "$OUT" "$PSF" <<'PY_DRIVER'
import sys,json
from pathlib import Path
out=Path(sys.argv[1]); q=lambda s: json.dumps(str(s),ensure_ascii=False)
(out/'run.ocn').write_text(f'load({q(out/"export_ppa.il")})\nm8Export({q(sys.argv[2])} {q(out/"waves")})\nexit()\n')
PY_DRIVER
printf '\nExporting 32 signals using OCEAN...\n'
# Run from the project root so the existing cds.lib can be found.
(cd "$TB/.."; ocean -nograph -restore "$OUT/run.ocn" </dev/null) > "$OUT/ocean.log" 2>&1 || { tail -40 "$OUT/ocean.log" >&2; die "OCEAN failed; see $OUT/ocean.log"; }
for prefix in a b p; do
  n=8; [[ "$prefix" == p ]] && n=16
  for ((i=0;i<n;i++)); do
    [[ -s "$OUT/waves/$prefix$i.csv" ]] || { tail -40 "$OUT/ocean.log" >&2; die "Missing $prefix$i waveform; see $OUT/ocean.log"; }
  done
done
printf '\nAnalyzing measured transitions...\n'
python3 "$OUT/analyze_ppa.py" "$OUT/input.vec" "$OUT/waves" --report "$OUT/ppa_transitions.csv" | tee "$OUT/summary.txt"
printf '\nResults saved: %s\n' "$OUT"

