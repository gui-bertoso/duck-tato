extends Reference
var bot
var panel
var title
var progress_label
var decision_label
var chart
var world
var last_refresh = -10.0
func build(owner, canvas):
 bot = owner
 var ui = load(bot.bot_root().plus_file("ui.gd")).new()
 world = load(bot.bot_root().plus_file("debug_world.gd")).new()
 world.z_index = 1000
 bot.add_child(world)
 world.hide()
 panel = PanelContainer.new()
 panel.rect_min_size.x = 800
 panel.add_stylebox_override("panel",ui.style())
 ui.apply_theme(panel)
 canvas.add_child(panel)
 var box = VBoxContainer.new()
 box.add_constant_override("separation",8)
 panel.add_child(box)
 ui.text(box,"Developer view (F7)",Color.white)
 title = ui.text(box,"Current objective: waiting",Color("f0ede5"))
 title.autowrap = true
 title.rect_min_size = Vector2(730,40)
 progress_label = ui.text(box,"",Color("b8b5ad"))
 progress_label.autowrap = true
 progress_label.rect_min_size = Vector2(730,35)
 decision_label = ui.text(box,"",Color("b8b5ad"))
 decision_label.autowrap = true
 decision_label.rect_min_size = Vector2(730,32)
 ui.text(box,"Pink: enemy · Orange: projectile")
 ui.text(box,"Halo: clearance · Blue: target · Green: choice")

 ui.text(box,"Runs per achievement (scroll for more)",Color("ffff00"))
 chart = load(bot.bot_root().plus_file("debug_chart.gd")).new()
 chart.rect_min_size = Vector2(730,420)
 ui.apply_theme(chart)
 box.add_child(chart)
 ui.text(box,"Bars: runs · Orange: deaths",Color("cccccc"))
 ui.text(box,"Recorded attempts; scroll to see more.",Color("b8b5ad"))
 panel.hide()
func toggle():
 panel.visible = not panel.visible
 world.visible = panel.visible
 if panel.visible:
  bot.menu.hide()
  last_refresh = -10
func tick():
 if not panel.visible: return
 var size = bot.get_viewport().get_texture().get_size() / bot.get_viewport().get_final_transform().get_scale()
 panel.rect_position = Vector2(max(16,size.x-panel.rect_size.x-16),max(40,(size.y-panel.rect_size.y)*0.5))
 var scene = bot.get_tree().current_scene
 world.visible = bot.enabled and is_instance_valid(scene) and scene.has_method("_get_live_players") and not scene._cleaning_up
 var name = "Win with " + (tr(bot.available_characters[bot.character_picker.selected].name) if not bot.available_characters.empty() else "character") if bot.objective == null else bot.objective.get_name_text()
 title.text = ("Pursuing: " if bot.enabled else "Objective: ") + name
 progress_label.text = bot.goals.progress(0,scene) if RunData.get_player_count()>0 else "Waiting for a run"
 if bot.prerequisite_run: progress_label.text += " · prerequisite / Danger %d" % bot.difficulty
 if not world.snapshot.empty():
  decision_label.text = "%d candidates · %s · %d threats\n0.32s prediction · %.1f× measured · %.0f FPS" % [world.snapshot.candidates.size(),world.snapshot.get("policy","avoidance"),world.snapshot.threats.size(),bot.realised_speed,Engine.get_frames_per_second()]
 if bot.age-last_refresh<5: return
 last_refresh = bot.age
 var output=[]
 if not bot.workshop: OS.execute("python3",[bot.bot_root().plus_file("telemetry.py")],false,output,false)
 if bot.workshop:
  chart.rows = bot.metrics.rows()
 else:
  var file=File.new()
  if file.open(bot.bot_root().plus_file("telemetry.json"),File.READ)!=OK: return
  var parsed=JSON.parse(file.get_as_text())
  file.close()
  if parsed.error!=OK or not parsed.result is Dictionary or not parsed.result.has("goals"): return
  chart.rows=parsed.result.goals.values()
 chart.rows.sort_custom(self,"sort_rows")
 for c in ChallengeService.challenges: chart.names[c.my_id]=c.get_name_text()
 for c in ItemService.characters: chart.names["win_"+c.my_id]="Win with "+tr(c.name)
 chart.offset=min(chart.offset,max(0,chart.rows.size()-6))
 chart.update()
func sort_rows(a,b):
 if a.id==b.id: return false
 if a.id==bot.goals.id: return true
 if b.id==bot.goals.id: return false
 return a.attempts>b.attempts if a.attempts != b.attempts else a.id<b.id
