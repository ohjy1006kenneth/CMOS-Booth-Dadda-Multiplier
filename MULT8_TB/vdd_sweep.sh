#!/usr/bin/env bash
# Supply-voltage sweep for MULT8 using the team testbench (MULT8_TB).
# For each VDD: make the worst-case vectors, netlist the testbench with OCEAN,
# run Spectre, measure delay with run_ppa.sh and energy with sweep_analyze.py.
# Results (small text files only) go to report/sweep/ and are pushed to GitHub.
#
# Usage (from a Cadence shell):  bash MULT8_TB/vdd_sweep.sh
#   VDDS="1.1 0.9"  bash MULT8_TB/vdd_sweep.sh     # subset of voltages
#   VIEW=schematic  bash MULT8_TB/vdd_sweep.sh     # pre-layout instead of post-layout
#   INTERVAL=40 VDDS=0.7 bash MULT8_TB/vdd_sweep.sh # longer vector period for slow low-VDD runs
set -uo pipefail
TB="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$TB/.." && pwd)"
VDDS="${VDDS:-1.1 1.0 0.9 0.8 0.7}"
INTERVAL="${INTERVAL:-10}"        # ns per vector; outputs are checked from INTERVAL/2
VIEW="${VIEW:-config}"            # config = post-layout (MULT8 bound to av_extracted)
MODEL="/package/eda/cadence/gpdk045/gpdk045_v_6_0/gpdk045/../models/spectre/gpdk045.scs"
SIMROOT="${SIMROOT:-$HOME/simulation/vdd_sweep}"
OUTROOT="$ROOT/report/sweep"
mkdir -p "$OUTROOT" "$SIMROOT"
# Slowest transition found by the team search, then four gate-level candidates.
TRANSITIONS=( "127 127 -1 127" "5 -4 -3 -8" "-92 93 -92 89" "69 -115 69 -119" "125 -65 125 -66" )
log() { echo "[$(date +%H:%M:%S)] $*" | tee -a "$OUTROOT/sweep.log"; }

for V in $VDDS; do
  TAG="${VIEW}_${V}"
  RUN="$SIMROOT/$TAG"; OUT="$OUTROOT/$TAG"
  rm -rf "$RUN" "$OUT"; mkdir -p "$RUN" "$OUT"
  log "=== $TAG ==="

  # 1. Vectors at this VDD (generate_vectors.py always writes MULT8_TB/input.vec).
  args=(); for t in "${TRANSITIONS[@]}"; do args+=(--transition $t); done
  python3 "$TB/generate_vectors.py" --mode worst --vdd "$V" --interval-ns "$INTERVAL" "${args[@]}" > "$OUT/gen.txt" 2>&1 || { log "vector generation failed"; cat "$OUT/gen.txt"; continue; }
  cp "$TB/input.vec" "$RUN/input.vec"; cp "$TB/input.vec" "$OUT/input.vec"
  NROWS=$(grep -c '^[0-9]' "$RUN/input.vec"); STOP=$((NROWS * INTERVAL))

  # 2. Netlist with OCEAN (same testbench, config and model section as Maestro).
  cat > "$RUN/net.ocn" <<EOF
envSetVal("asimenv.startup" "projectDir" 'string "$RUN/proj")
simulator('spectre)
design("final" "MULT8_TB" "$VIEW")
modelFile('("$MODEL" "mc"))
analysis('tran ?stop "${STOP}n")
temp(27)
createNetlist(?recreateAll t)
exit()
EOF
  (cd "$ROOT"; ocean -nograph -restore "$RUN/net.ocn" </dev/null) > "$OUT/ocean_netlist.log" 2>&1
  NET=$(find "$RUN/proj" -name input.scs 2>/dev/null | head -1)
  if [[ -z "$NET" ]]; then log "netlist not found; see $OUT/ocean_netlist.log"; tail -30 "$OUT/ocean_netlist.log"; continue; fi
  NETDIR=$(dirname "$NET")
  log "netlist: $NET"

  # 3. Set the supply, add the vector file and the supply-current save.
  grep -n -E '^V0 ' "$NET" > "$OUT/v0_before.txt" || true
  sed -i -E "/^V0 /s/dc=[^ ]+/dc=$V/" "$NET"
  grep -n -E '^V0 ' "$NET" > "$OUT/v0_after.txt" || true
  printf '\nvec_include "%s"\nsave V0:p\n' "$RUN/input.vec" >> "$NET"
  grep -n -iE 'view name|^V0 |vec_include|^save|^tran' "$NET" > "$OUT/netlist_summary.txt" || true

  # 4. Spectre.
  mkdir -p "$NETDIR/../psf"
  (cd "$NETDIR"; spectre -64 input.scs +escchars +log ../psf/spectre.out -format psfxl -raw ../psf +lqtimeout 900 -maxw 5 -maxn 5) > "$OUT/spectre_run.log" 2>&1
  tail -5 "$NETDIR/../psf/spectre.out" > "$OUT/spectre_tail.txt" 2>/dev/null || true
  if ! grep -q 'spectre completes with 0 errors' "$NETDIR/../psf/spectre.out" 2>/dev/null; then
    log "spectre failed; see $OUT/spectre_run.log"; tail -30 "$OUT/spectre_run.log"; continue
  fi
  VECLOG=$(find "$NETDIR" "$NETDIR/../psf" -name '*.veclog' 2>/dev/null | head -1)
  [[ -n "$VECLOG" ]] && cp "$VECLOG" "$OUT/vector_check.txt"

  # 5. Delay per transition (team script) and supply current export.
  BEFORE=$(ls -d "$TB"/results/ppa_* 2>/dev/null | sort | tail -1)
  SIM_ROOT="$RUN" bash "$TB/run_ppa.sh" --vector "$RUN/input.vec" > "$OUT/run_ppa.log" 2>&1 || log "run_ppa reported a problem; see $OUT/run_ppa.log"
  PPA=$(ls -d "$TB"/results/ppa_* 2>/dev/null | sort | tail -1)
  if [[ -n "$PPA" && "$PPA" != "$BEFORE" ]]; then
    cp "$PPA/ppa_transitions.csv" "$OUT/" 2>/dev/null || true
    cp "$PPA/summary.txt" "$OUT/run_ppa_summary.txt" 2>/dev/null || true
    if [[ "$V" == "1.1" ]]; then
      for s in a7 b2 p13 p15; do cp "$PPA/waves/$s.csv" "$OUT/wave_$s.csv" 2>/dev/null || true; done
    fi
  fi
  cat > "$RUN/cur.ocn" <<EOF
openResults("$NETDIR/../psf")
selectResult('tran)
w=i("/V0/PLUS")
unless(w w=getData("V0:p"))
x=drGetWaveformXVec(w) y=drGetWaveformYVec(w) fp=outfile("$OUT/wave_supply.csv" "w")
fprintf(fp "time_s,value\n")
for(k 0 drVectorLength(x)-1 fprintf(fp "%.16g,%.16g\n" drGetElem(x k) drGetElem(y k)))
close(fp)
exit()
EOF
  (cd "$ROOT"; ocean -nograph -restore "$RUN/cur.ocn" </dev/null) > "$OUT/ocean_current.log" 2>&1
  python3 "$TB/sweep_analyze.py" "$OUT" "$V" | tee "$OUT/summary.txt"
done

git -C "$ROOT" checkout -- MULT8_TB/input.vec 2>/dev/null || true
python3 "$TB/sweep_analyze.py" --collect "$OUTROOT" | tee "$OUTROOT/sweep_table.txt"

# Push the small result files so the report can use them.
cd "$ROOT"
git add report/sweep report/figs 2>/dev/null
git commit -qm "VDD sweep results ($VIEW)" && git push -q && log "pushed to GitHub" || log "nothing pushed"
