extends Control
var rows = []
var offset = 0
var names = {}
func _gui_input(event):
 if event is InputEventMouseButton and event.pressed:
  if event.button_index == BUTTON_WHEEL_DOWN: offset = min(max(0,rows.size()-6),offset+1)
  if event.button_index == BUTTON_WHEEL_UP: offset = max(0,offset-1)
  update()
func _draw():
 var font = load("res://resources/fonts/actual/base/font_22.tres")
 var maximum = 1.0
 for row in rows: maximum = max(maximum,float(row.attempts))
 for i in range(offset,min(rows.size(),offset+6)):
  var row = rows[i]
  var y = 32.0+(i-offset)*70
  var title = names.get(row.id,row.id.replace("chal_", ""))
  if title.length()>36: title=title.substr(0,33)+"…"
  draw_string(font,Vector2(0,y),title,Color("f0ede5"))
  var width = 650.0*row.attempts/maximum
  draw_rect(Rect2(0,y+8,width,10),Color("456f9a"))
  draw_rect(Rect2(0,y+8,width*float(row.failed)/max(1,row.attempts),10),Color("e7a563"))
  var result = "%d runs" % row.attempts
  if not row.completion_attempts.empty(): result += " · completed on run %d" % row.completion_attempts[0]
  else: result += " · no completion"
  draw_string(font,Vector2(0,y+55),result,Color("b8b5ad"))
 if rows.empty(): draw_string(font,Vector2(0,25),"No recorded runs yet.",Color("b8b5ad"))
