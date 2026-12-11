; List top-level terminals, pin figures and labels of final/MULT8 layout and schematic.
; Run: virtuoso -nograph -replay MULT8_TB/pins.il -log /tmp/pins.log   (from ~/final)
let((cv fp out labs)
  out = strcat(getShellEnvVar("HOME") "/final/report/pv/pins_layout.txt")
  fp = outfile(out "w")
  foreach(view list("layout" "av_extracted")
    cv = dbOpenCellViewByType("final" "MULT8" view nil "r")
    if(cv then
      fprintf(fp "== %s: %d terminals, %d nets, %d instances\n" view length(cv~>terminals) length(cv~>nets) length(cv~>instances))
      foreach(t cv~>terminals
        if(t~>pins then
          foreach(p t~>pins
            fprintf(fp "term %s %s fig=%L lpp=%L bbox=%L\n" t~>name t~>direction p~>fig~>objType p~>fig~>lpp p~>fig~>bBox))
        else fprintf(fp "term %s %s NO PIN FIGURE\n" t~>name t~>direction)))
      labs = setof(s cv~>shapes s~>objType == "label")
      fprintf(fp "labels %d\n" length(labs))
      foreach(s labs fprintf(fp "label %s lpp=%L xy=%L\n" s~>theLabel s~>lpp s~>xy))
      fprintf(fp "lpps used: %L\n" cv~>lpps~>layerName)
      fprintf(fp "purposes used: %L\n" cv~>lpps~>purpose)
      dbClose(cv)
    else fprintf(fp "== %s: cannot open\n" view)))
  close(fp))
exit()
