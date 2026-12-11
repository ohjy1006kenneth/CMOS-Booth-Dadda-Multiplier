#!/usr/bin/env bash
# Command-line PVS DRC and LVS of final/MULT8 (same rule decks as the GUI flow).
# Run work goes to $HOME/simulation/pv_check; short text summaries go to report/pv/
# and are pushed to GitHub.
#
# Usage (from a Cadence shell):  bash MULT8_TB/pv_check.sh [plain|convpin]
#   convpin: stream out with pin names written as text (-convertPin geomAndText)
#   pintext: add a text label at every top-level pin (as the PVS GUI does) before DRC/LVS
set -uo pipefail
VARIANT="${1:-plain}"
case "$VARIANT" in
  convpin) STRMOPTS="-convertPin geomAndText";;
  *) STRMOPTS="";;
esac
TB="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$TB/.." && pwd)"
LIB=final; TOP=MULT8
P=/package/eda/cadence/gpdk045/gpdk045_v_6_0
D="${PVROOT:-$HOME/simulation/pv_check}/$VARIANT"
OUT="$ROOT/report/pv/$VARIANT"
rm -rf "$D" "$OUT"; mkdir -p "$D" "$OUT"

# cds.lib that defines the library (the one Virtuoso/OCEAN use from the repo directory).
CDSLIB=""
for c in "$ROOT/cds.lib" "$ROOT/../cds.lib" "$HOME/cds.lib" "$HOME/cadence/cds.lib"; do
  [[ -f "$c" ]] && grep -qiE "^\s*(DEFINE|INCLUDE)" "$c" && { CDSLIB="$(cd "$(dirname "$c")" && pwd)/$(basename "$c")"; break; }
done
echo "cds.lib: ${CDSLIB:-not found}" | tee "$OUT/env.txt"
[[ -n "$CDSLIB" ]] && grep -iE "^\s*(DEFINE|INCLUDE).*" "$CDSLIB" >> "$OUT/env.txt"
echo "INCLUDE $CDSLIB" > "$D/cds.lib"

cd "$D"
# 1. Layout -> GDS
strmout -library $LIB -strmFile $D/$TOP.gds -topCell $TOP -view layout \
  -layerMap $P/gpdk045/gpdk045.layermap $STRMOPTS -logFile $D/strmout.txt > /dev/null 2>&1
echo "strmout: $(ls -l $D/$TOP.gds 2>&1)" | tee -a "$OUT/env.txt"
tail -15 $D/strmout.txt > "$OUT/strmout_tail.txt" 2>/dev/null
grep -iE "warn|error" $D/strmout.txt | head -10 >> "$OUT/strmout_tail.txt"
if [[ "$VARIANT" == pintext ]]; then
  (cd "$ROOT"; virtuoso -nograph -replay "$TB/pins.il" -log $D/pins_virtuoso.txt > /dev/null 2>&1)
  cp "$ROOT/report/pv/pins_layout.txt" "$OUT/pins_layout.txt"
  python3 "$TB/gds_add_pin_text.py" $D/$TOP.gds $D/${TOP}_pt.gds $TOP "$OUT/pins_layout.txt" > "$OUT/pin_text.txt" 2>&1 \
    && mv $D/${TOP}_pt.gds $D/$TOP.gds
fi
python3 "$TB/gds_texts.py" $D/$TOP.gds $TOP > "$OUT/gds_texts.txt" 2>&1
grep -n -iE "text|label|attach|port" $P/pvs/pvlLVS.rul | head -80 > "$OUT/rul_text.txt"
grep -iE "pin|label|text" $P/gpdk045/gpdk045.layermap | head -80 > "$OUT/layermap_pins.txt"

# 2. Schematic -> CDL (auCdl)
cat > si.env <<EOF
simLibName = "$LIB"
simCellName = "$TOP"
simViewName = "schematic"
simSimulator = "auCdl"
simNotIncremental = 't
simReNetlistAll = 't
simViewList = '("auCdl" "schematic" "symbol")
simStopList = '("auCdl")
simNetlistHier = 't
hnlNetlistFileName = "$TOP.cdl"
resistorModel = ""
shortRES = 2000.0
preserveRES = 't
checkRESVAL = 't
checkRESSIZE = 'nil
preserveCAP = 't
checkCAPVAL = 't
checkCAPAREA = 'nil
preserveDIO = 't
checkDIOAREA = 't
checkDIOPERI = 't
checkCAPPERI = 'nil
simPrintInhConnAttributes = 'nil
checkScale = "meter"
checkLDD = 'nil
pinMAP = 'nil
preserveBangInNetNames = 'nil
globalPowerSig = ""
globalGndSig = ""
displayPININFO = 't
preserveALL = 't
setEQUIV = ""
incFILE = ""
auCdlDefNetlistProc = "ansCdlSubcktCall"
EOF
si -batch -command netlist -cdslib $D/cds.lib > $D/si_run.txt 2>&1
echo "si: $(ls -l $D/$TOP.cdl 2>&1)" | tee -a "$OUT/env.txt"
tail -15 $D/si_run.txt > "$OUT/si_tail.txt"
grep -E "^\.SUBCKT|^\.GLOBAL" $D/$TOP.cdl > "$OUT/cdl_subckts.txt" 2>/dev/null

# 3. DRC
cat > $TOP.drc.ctl <<EOC
text_depth -primary;
report_summary -drc "$D/$TOP.drc.sum" -replace;
max_results -drc 1000;
results_db -drc "$D/$TOP.drc.ascii" -ascii;
keep_layers -none;
layout_format gdsii;
layout_path "$D/$TOP.gds";
EOC
pvs -drc -top_cell $TOP -control $TOP.drc.ctl $P/pvs/pvlDRC.rul > $D/drc_run.txt 2>&1
cp $D/$TOP.drc.sum "$OUT/drc_summary.txt" 2>/dev/null
grep -iE "Total DRC Results|Total number of|Run Result|PVS .* (finished|completed)" $D/drc_run.txt $D/$TOP.drc.sum 2>/dev/null | head -20 > "$OUT/drc_key.txt"
tail -25 $D/drc_run.txt > "$OUT/drc_run_tail.txt"

# 4. LVS
cp $P/pvs/pvs_control_file . 2>/dev/null
cat > $TOP.lvs.ctl <<EOC
text_depth -primary;
virtual_connect -colon no;
virtual_connect -noname;
lvs_ignore_ports no;
lvs_report_file "$D/$TOP.lvs.rep";
lvs_report_max 50 -mismatched_net_limit 100;
lvs_run_erc_checks no;
report_summary -erc "$D/$TOP.erc.sum" -replace;
keep_layers -none;
schematic_format cdl;
schematic_path "$D/$TOP.cdl";
layout_format gdsii;
layout_path "$D/$TOP.gds";
EOC
pvs -lvs -top_cell $TOP -source_top_cell $TOP -control $TOP.lvs.ctl $P/pvs/pvlLVS.rul > $D/lvs_run.txt 2>&1
cp $D/$TOP.lvs.rep "$OUT/lvs_report.txt" 2>/dev/null
grep -iE "Comparison|Run Result|MATCH|Extraction|ERC Results|errors?" $D/lvs_run.txt | grep -v LMF | head -20 > "$OUT/lvs_key.txt"
tail -30 $D/lvs_run.txt > "$OUT/lvs_run_tail.txt"
head -120 $D/$TOP.lvs.rep.cls > "$OUT/lvs_cls_head.txt" 2>/dev/null
grep -n -iE -A3 "pin|port|mismatch" $D/$TOP.lvs.rep.cls | sed -n 1,200p > "$OUT/lvs_cls_pins.txt" 2>/dev/null

echo "---- DRC ----"; cat "$OUT/drc_key.txt"
echo "---- LVS ----"; cat "$OUT/lvs_key.txt"; head -60 "$OUT/lvs_report.txt" 2>/dev/null

cd "$ROOT"
git add -f report/pv && git commit -q -m "PVS DRC/LVS summaries for MULT8 ($VARIANT)" && git push -q && echo "pushed to GitHub"
