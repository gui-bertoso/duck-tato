extends Reference
# Reference the installed game's assets; never redistribute them in the mod.
const TEXT = Color.white
const DIM = Color("cccccc")
const ACCENT = Color("ffff00")
var native_theme = load("res://resources/themes/base_theme.tres")
var body_font = load("res://resources/fonts/actual/base/font_menus.tres")
func apply_theme(node):
 node.theme = native_theme
 node.add_font_override("font",body_font)
 return node
func style(_color = Color.black, _border = Color.white, _radius = 0):
 return native_theme.get_stylebox("panel","PanelContainer")
func text(parent,value,color = TEXT):
 var label = Label.new()
 apply_theme(label)
 label.text = value
 label.add_color_override("font_color",color)
 parent.add_child(label)
 return label
func button(parent,title,owner,callback,binds = [],_primary = false):
 var node = Button.new()
 apply_theme(node)
 node.text = title
 node.rect_min_size.y = 42
 node.connect("pressed",owner,callback,binds)
 parent.add_child(node)
 return node
func card(parent):
 var box = VBoxContainer.new()
 box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 box.add_constant_override("separation",8)
 parent.add_child(box)
 return box
func picker(parent):
 var node = OptionButton.new()
 apply_theme(node)
 node.get_popup().theme = native_theme
 node.get_popup().add_font_override("font",body_font)
 node.clip_text = true
 node.rect_min_size.y = 42
 parent.add_child(node)
 return node
func build(bot, canvas):
 bot.backdrop = ColorRect.new()
 bot.backdrop.color = Color(0,0,0,0.7)
 bot.backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
 canvas.add_child(bot.backdrop)
 bot.menu = PanelContainer.new()
 bot.menu.rect_min_size = Vector2(1700, 0)
 bot.menu.add_stylebox_override("panel", style())
 apply_theme(bot.menu)
 canvas.add_child(bot.menu)
 var root = VBoxContainer.new()
 root.add_constant_override("separation", 10)
 bot.menu.add_child(root)
 var header = HBoxContainer.new()
 root.add_child(header)
 var title = text(header, "Brotato Bot")
 title.add_font_override("font",load("res://resources/fonts/actual/base/font_60_outline.tres"))
 title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 button(header, "Close (F6)", bot, "hide_menu")
 var subtitle = text(root, "Choose a run or pursue pending achievements.", DIM)
 subtitle.autowrap = true
 var scroll = ScrollContainer.new()
 scroll.rect_min_size.y = 700
 bot.menu_scroll = scroll
 scroll.scroll_horizontal_enabled = false
 root.add_child(scroll)
 var columns = HBoxContainer.new()
 columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 columns.add_constant_override("separation", 24)
 scroll.add_child(columns)
 var left = card(columns)
 left.rect_min_size.x = 800
 text(left, "Run", ACCENT)
 text(left, "Character", DIM)
 bot.character_picker = picker(left)
 for character in ItemService.characters:
  if character.unlocked_by_default or ProgressData.characters_unlocked.has(character.my_id_hash):
   bot.available_characters.append(character)
   bot.character_picker.add_item(tr(character.name))
   if character.my_id == bot.character_id: bot.character_picker.selected = bot.available_characters.size() - 1
 bot.character_picker.connect("item_selected", bot, "show_character_profile")
 bot.profile_label = text(left, "", DIM)
 bot.profile_label.autowrap = true
 bot.profile_label.rect_min_size = Vector2(780, 30)
 bot.show_character_profile(bot.character_picker.selected)
 text(left, "Objective", DIM)
 bot.objective_picker = picker(left)
 bot.objective_picker.add_item("Win with this character")
 bot.objective_picker.set_item_metadata(0, null)
 for challenge in ChallengeService.challenges:
  if challenge.my_id.begins_with("chal_") and (not bot.goals.completed(challenge) or challenge.my_id == OS.get_environment("BROTATO_OBJECTIVE_ID")):
   bot.objective_picker.add_item(challenge.get_name_text() + " · " + bot.goals.kind(challenge))
   bot.objective_picker.set_item_metadata(bot.objective_picker.get_item_count() - 1, challenge)
   if challenge.my_id == OS.get_environment("BROTATO_OBJECTIVE_ID"): bot.objective_picker.selected = bot.objective_picker.get_item_count() - 1
 bot.objective_label = text(left, "", DIM)
 bot.objective_label.autowrap = true
 bot.objective_label.rect_min_size = Vector2(780, 38)
 bot.auto_character = CheckBox.new()
 apply_theme(bot.auto_character)
 bot.auto_character.text = "Choose character automatically"
 bot.auto_character.pressed = true
 left.add_child(bot.auto_character)
 bot.campaign_box = CheckBox.new()
 apply_theme(bot.campaign_box)
 bot.campaign_box.text = "Pursue pending achievements"
 bot.campaign_box.pressed = OS.get_environment("BROTATO_CAMPAIGN") == "1"
 left.add_child(bot.campaign_box)
 bot.objective_picker.connect("item_selected", bot, "objective_selected")
 bot.objective_selected(bot.objective_picker.selected)
 text(left, "Difficulty", DIM)
 bot.danger_picker = picker(left)
 for d in range(7): bot.danger_picker.add_item("Nightmare" if d == 6 else "Danger %d" % d, d)
 bot.danger_picker.selected = clamp(bot.difficulty, 0, 6)
 bot.live_stats = text(left, "Waiting for a run", DIM)
 bot.live_stats.autowrap = true
 bot.live_stats.rect_min_size = Vector2(780, 26)
 var right = card(columns)
 right.rect_min_size.x = 740
 text(right, "Speed", ACCENT)
 bot.speed_readout = text(right, "Requested speed: 1.0×", TEXT)
 bot.speed_slider = HSlider.new()
 apply_theme(bot.speed_slider)
 bot.speed_slider.min_value = 0.5
 bot.speed_slider.max_value = 30.0
 bot.speed_slider.step = 0.5
 bot.speed_slider.rect_min_size.y = 24
 bot.speed_slider.value = float(OS.get_environment("BROTATO_SPEED")) if OS.get_environment("BROTATO_SPEED") != "" else 1.0
 bot.speed_slider.connect("value_changed", bot, "set_speed")
 right.add_child(bot.speed_slider)
 var presets = HBoxContainer.new()
 right.add_child(presets)
 for speed in [1, 5, 10, 20, 30]:
  var preset = button(presets, "%d×" % speed, bot, "speed_preset", [speed])
  preset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 bot.performance_label = text(right, "Measured speed: waiting for a run", DIM)
 bot.performance_label.autowrap = true
 bot.performance_label.rect_min_size = Vector2(720, 36)
 text(right, "Additional runs", ACCENT)
 var worker_row = HBoxContainer.new()
 right.add_child(worker_row)
 bot.instances_box = SpinBox.new()
 apply_theme(bot.instances_box)
 bot.instances_box.min_value = 1
 bot.instances_box.max_value = 3
 bot.instances_box.value = 1
 bot.instances_box.rect_min_size = Vector2(120, 60)
 worker_row.add_child(bot.instances_box)
 var spawn = button(worker_row, "Open windows", bot, "spawn_windows")
 spawn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 button(right, "Developer view (F7)", bot, "toggle_developer")
 text(right, "Audio muted", ACCENT)
 var windows_note = text(right, "Separate saves; up to 4 windows", DIM)
 windows_note.autowrap = true
 if bot.workshop:
  worker_row.hide()
  windows_note.text = "Extra windows use the Linux launcher."
 var actions = HBoxContainer.new()
 actions.add_constant_override("separation", 10)
 root.add_child(actions)
 var start = button(actions, "Start run", bot, "start_run", [], true)
 start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 button(actions, "Pause / Resume (F8)", bot, "toggle_pause")
 button(actions, "Stop bot", bot, "stop_bot")
 bot.status = text(root, "Start run replaces the current run in this window.", DIM)
 bot.status.autowrap = true
 bot.status.rect_min_size.x = 1600
 bot.set_speed(bot.speed_slider.value)
