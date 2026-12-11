; Report captures. Load in the CIW:  load("/home/ecegridfs/a/559mg109/final/MULT8_TB/cap.il")
; m8Layout("ENC" 1450 1010)  uses an open final/ENC/layout window (or opens one), shows all
; hierarchy levels and exports the whole design to report/cap/ENC_layout.png
procedure(m8Win(m8Cell)
  let((m8Found)
    foreach(m8W hiGetWindowList()
      when(!m8Found && m8W~>cellView && m8W~>cellView~>libName == "final"
           && m8W~>cellView~>cellName == m8Cell && m8W~>cellView~>viewName == "layout"
        m8Found = m8W))
    or(m8Found geOpen(?lib "final" ?cell m8Cell ?view "layout" ?mode "r"))))
procedure(m8Layout(m8Cell m8Wd m8Ht)
  let((m8W m8File m8Ok)
    m8W = m8Win(m8Cell)
    when(m8W
      errset(m8W~>stopLevel = 32)
      hiRedraw(m8W)
      m8File = strcat(getShellEnvVar("HOME") "/final/report/cap/" m8Cell "_layout.png")
      m8Ok = errset(hiExportImage(?fileName m8File ?window m8W ?width m8Wd ?height m8Ht ?exportRegion 'entireDesign) t)
      printf("m8Layout %s window %L stopLevel %L -> %L\n" m8Cell m8W m8W~>stopLevel m8Ok))
    m8W))

; Command poller: every 2 s, if report/cap/cmd.il exists it is renamed and loaded.
; Lets the terminal send SKILL to this Virtuoso session:  cp x.il ~/final/report/cap/cmd.il
procedure(m8Poll()
  let((m8F m8G)
    m8F = strcat(getShellEnvVar("HOME") "/final/report/cap/cmd.il")
    m8G = strcat(m8F ".run")
    when(isFile(m8F)
      errset(sh(sprintf(nil "mv -f %s %s" m8F m8G)))
      printf("m8Poll: loading %s\n" m8G)
      errset(load(m8G) t))
    when(m8PollOn hiRegTimer("m8Poll()" 20))))
m8PollOn = t
hiRegTimer("m8Poll()" 20)
printf("cap.il loaded, poller on\n")
