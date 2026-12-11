; List top-level terminals, pin figures and labels of final/MULT8 (layout and av_extracted).
; Run from ~/final: virtuoso -nograph -replay MULT8_TB/pins.il -log /tmp/pins.log
procedure(m8Line(fp fmt @rest args)
  errset(apply('fprintf append(list(fp fmt) args)) t)
  drain(fp))
procedure(m8Pins(fp lib cell view)
  let((cv labs)
    cv = car(errset(dbOpenCellViewByType(lib cell view nil "r") t))
    if(cv then
      m8Line(fp "== %s/%s/%s: %d terminals, %d nets, %d instances\n" lib cell view length(cv~>terminals) length(cv~>nets) length(cv~>instances))
      foreach(t cv~>terminals
        if(t~>pins then
          foreach(p t~>pins
            m8Line(fp "term %s %s fig=%L lpp=%L bbox=%L\n" t~>name t~>direction p~>fig~>objType p~>fig~>lpp p~>fig~>bBox))
        else m8Line(fp "term %s %s NO PIN FIGURE\n" t~>name t~>direction)))
      labs = setof(s cv~>shapes s~>objType == "label")
      m8Line(fp "labels %d\n" length(labs))
      foreach(s labs m8Line(fp "label %s lpp=%L xy=%L\n" s~>theLabel s~>lpp s~>xy))
      m8Line(fp "layer-purpose pairs: %L\n" mapcar(lambda((l) list(l~>layerName l~>purpose)) cv~>lpps))
      dbClose(cv)
    else m8Line(fp "== %s/%s/%s: cannot open\n" lib cell view))))
let((fp)
  fp = outfile(strcat(getShellEnvVar("HOME") "/final/report/pv/pins_layout.txt") "w")
  m8Line(fp "start\n")
  m8Pins(fp "final" "MULT8" "layout")
  m8Pins(fp "final" "MULT8" "av_extracted")
  m8Pins(fp "final" "RCA" "layout")
  close(fp))
exit()
