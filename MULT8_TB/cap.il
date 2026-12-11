; Report captures. Load in the CIW:  load("/home/ecegridfs/a/559mg109/final/MULT8_TB/cap.il")
; m8Layout("ENC" 2400 1600)  opens final/ENC/layout (all levels) and exports it to report/cap/ENC_layout.png
procedure(m8Layout(m8Cell m8W m8H)
  let((m8Win m8File m8Ok)
    m8Win = geOpen(?lib "final" ?cell m8Cell ?view "layout" ?mode "r")
    when(m8Win
      m8Win~>stopLevel = 32
      hiRedraw(m8Win)
      m8File = strcat(getShellEnvVar("HOME") "/final/report/cap/" m8Cell "_layout.png")
      m8Ok = errset(hiExportImage(?fileName m8File ?window m8Win ?width m8W ?height m8H ?exportRegion 'entireDesign) t)
      printf("m8Layout %s -> %s %L\n" m8Cell m8File m8Ok))
    m8Win))
