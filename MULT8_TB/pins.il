; List top-level terminals, pin figures and labels of final/MULT8 (layout and av_extracted).
; Run from ~/final: virtuoso -nograph -replay MULT8_TB/pins.il -log /tmp/pins.log
; All variables carry an m8 prefix: SKILL is dynamically scoped and the PDK
; libInit.il (loaded when the first cellview opens) assigns common names such as fp.
procedure(m8Line(m8Port m8Fmt @rest m8Args)
  errset(apply('fprintf append(list(m8Port m8Fmt) m8Args)) t)
  drain(m8Port))
procedure(m8Pins(m8Port m8Lib m8Cell m8View)
  let((m8Cv m8Labs)
    m8Cv = car(errset(dbOpenCellViewByType(m8Lib m8Cell m8View nil "r") t))
    if(m8Cv then
      m8Line(m8Port "== %s/%s/%s: %d terminals, %d nets, %d instances\n" m8Lib m8Cell m8View
             length(m8Cv~>terminals) length(m8Cv~>nets) length(m8Cv~>instances))
      foreach(m8T m8Cv~>terminals
        if(m8T~>pins then
          foreach(m8P m8T~>pins
            m8Line(m8Port "term %s %s fig=%L lpp=%L bbox=%L\n" m8T~>name m8T~>direction
                   m8P~>fig~>objType m8P~>fig~>lpp m8P~>fig~>bBox))
        else m8Line(m8Port "term %s %s NO PIN FIGURE\n" m8T~>name m8T~>direction)))
      m8Labs = setof(m8S m8Cv~>shapes m8S~>objType == "label")
      m8Line(m8Port "labels %d\n" length(m8Labs))
      foreach(m8S m8Labs m8Line(m8Port "label %s lpp=%L xy=%L\n" m8S~>theLabel m8S~>lpp m8S~>xy))
      m8Line(m8Port "layer-purpose pairs: %L\n" mapcar(lambda((m8L) list(m8L~>layerName m8L~>purpose)) m8Cv~>lpps))
      dbClose(m8Cv)
    else m8Line(m8Port "== %s/%s/%s: cannot open\n" m8Lib m8Cell m8View))))
let((m8Out)
  m8Out = outfile(strcat(getShellEnvVar("HOME") "/final/report/pv/pins_layout.txt") "w")
  m8Line(m8Out "start\n")
  m8Pins(m8Out "final" "MULT8" "layout")
  m8Pins(m8Out "final" "MULT8" "av_extracted")
  m8Pins(m8Out "final" "RCA" "layout")
  close(m8Out))
exit()
