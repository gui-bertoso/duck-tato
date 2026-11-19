extends Reference

# ==============================================================================
# duck-tato - In-Game Control Menu & UI Framework
# ==============================================================================
# Builds a clean, compact, localized F6 control menu matching the game's language.

const COLOR_TEXT: Color = Color.white
const COLOR_DIM: Color = Color("cccccc")
const COLOR_ACCENT: Color = Color("ffff00")
const COLOR_MUTED: Color = Color("888888")

var native_theme: Theme = load("res://resources/themes/base_theme.tres")
var body_font: Font = load("res://resources/fonts/actual/base/font_menus.tres")
var title_font: Font = load("res://resources/fonts/actual/base/font_40_outline.tres")
var small_font: Font = load("res://resources/fonts/actual/base/font_22.tres")

# UI node references for dynamic retranslation
var title_label: Label = null
var subtitle_label: Label = null
var close_btn: Button = null
var campaign_box_ref: CheckBox = null
var run_settings_header: Label = null
var character_label: Label = null
var auto_character_ref: CheckBox = null
var difficulty_label: Label = null
var objective_title_label: Label = null
var speed_header: Label = null
var start_btn: Button = null
var pause_btn: Button = null
var stop_btn: Button = null
var dev_btn: Button = null


# ------------------------------------------------------------------------------
# UI Component Helpers
# ------------------------------------------------------------------------------

func apply_theme(node: Control) -> Control:
	node.theme = native_theme
	node.add_font_override("font", body_font)
	return node


func style(_color: Color = Color.black, _border: Color = Color.white, _radius: int = 0) -> StyleBox:
	return native_theme.get_stylebox("panel", "PanelContainer")


func text(parent: Control, value: String, color: Color = COLOR_TEXT, font: Font = null) -> Label:
	var label: Label = Label.new()
	apply_theme(label)
	label.text = value
	label.add_color_override("font_color", color)
	if font != null:
		label.add_font_override("font", font)
	parent.add_child(label)
	return label


func button(
	parent: Control,
	title: String,
	owner: Object,
	callback: String,
	binds: Array = [],
	is_primary: bool = false
) -> Button:
	var node: Button = Button.new()
	apply_theme(node)
	node.text = title
	node.rect_min_size.y = 44.0
	if is_primary:
		node.add_color_override("font_color", COLOR_ACCENT)
		node.add_color_override("font_color_hover", Color.white)
		node.rect_min_size.y = 52.0
	node.connect("pressed", owner, callback, binds)
	parent.add_child(node)
	return node


func card(parent: Control) -> VBoxContainer:
	var box: VBoxContainer = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_constant_override("separation", 6)
	parent.add_child(box)
	return box


func picker(parent: Control) -> OptionButton:
	var node: OptionButton = OptionButton.new()
	apply_theme(node)
	node.get_popup().theme = native_theme
	node.get_popup().add_font_override("font", body_font)
	node.clip_text = true
	node.rect_min_size.y = 42.0
	parent.add_child(node)
	return node


# ------------------------------------------------------------------------------
# Menu Layout Builder
# ------------------------------------------------------------------------------

func build(bot: Node, canvas: CanvasLayer) -> void:
	# Modal backdrop
	bot.backdrop = ColorRect.new()
	bot.backdrop.color = Color(0.0, 0.0, 0.0, 0.72)
	bot.backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas.add_child(bot.backdrop)

	# Main menu panel (compact 740px modal dialog)
	bot.menu = PanelContainer.new()
	bot.menu.rect_min_size = Vector2(740.0, 0.0)
	bot.menu.add_stylebox_override("panel", style())
	apply_theme(bot.menu)
	canvas.add_child(bot.menu)

	var root: VBoxContainer = VBoxContainer.new()
	root.add_constant_override("separation", 10)
	bot.menu.add_child(root)

	# --------------------------------------------------------------------------
	# Header bar
	# --------------------------------------------------------------------------
	var header: HBoxContainer = HBoxContainer.new()
	header.alignment = BoxContainer.ALIGN_CENTER
	root.add_child(header)

	var title_box: VBoxContainer = VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_constant_override("separation", 2)
	header.add_child(title_box)

	title_label = text(title_box, tr("BOT_MENU_TITLE"), COLOR_ACCENT, title_font)
	subtitle_label = text(title_box, tr("BOT_SUBTITLE"), COLOR_DIM, small_font)

	close_btn = button(header, tr("BOT_CLOSE"), bot, "hide_menu")

	# Scrollable content area
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.rect_min_size.y = 440.0
	scroll.scroll_horizontal_enabled = false
	bot.menu_scroll = scroll
	root.add_child(scroll)

	var content: VBoxContainer = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_constant_override("separation", 12)
	scroll.add_child(content)

	# --------------------------------------------------------------------------
	# 1. Campaign Mode (Auto-Pursue Achievements)
	# --------------------------------------------------------------------------
	var campaign_card: VBoxContainer = card(content)

	bot.campaign_box = CheckBox.new()
	apply_theme(bot.campaign_box)
	bot.campaign_box.text = tr("BOT_CAMPAIGN")
	bot.campaign_box.pressed = (OS.get_environment("BROTATO_CAMPAIGN") == "1")
	campaign_card.add_child(bot.campaign_box)
	campaign_box_ref = bot.campaign_box

	# --------------------------------------------------------------------------
	# 2. Run Settings (Character, Difficulty, Objective)
	# --------------------------------------------------------------------------
	var settings_card: VBoxContainer = card(content)
	run_settings_header = text(settings_card, tr("BOT_RUN_SETTINGS"), COLOR_ACCENT)

	# Character selection row
	var char_header_row: HBoxContainer = HBoxContainer.new()
	settings_card.add_child(char_header_row)

	character_label = text(char_header_row, tr("BOT_CHARACTER"), COLOR_DIM)
	character_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	bot.auto_character = CheckBox.new()
	apply_theme(bot.auto_character)
	bot.auto_character.text = tr("BOT_AUTO_CHARACTER")
	bot.auto_character.pressed = true
	char_header_row.add_child(bot.auto_character)
	auto_character_ref = bot.auto_character

	bot.character_picker = picker(settings_card)
	for character in ItemService.characters:
		if character.unlocked_by_default or ProgressData.characters_unlocked.has(character.my_id_hash):
			bot.available_characters.append(character)
			bot.character_picker.add_item(tr(character.name))
			if character.my_id == bot.character_id:
				bot.character_picker.selected = bot.available_characters.size() - 1

	bot.character_picker.connect("item_selected", bot, "show_character_profile")

	bot.profile_label = text(settings_card, "", COLOR_MUTED, small_font)
	bot.profile_label.autowrap = true
	bot.show_character_profile(bot.character_picker.selected)

	# Difficulty & Objective 2-column grid
	var grid_row: HBoxContainer = HBoxContainer.new()
	grid_row.add_constant_override("separation", 14)
	settings_card.add_child(grid_row)

	# Difficulty (Left)
	var diff_col: VBoxContainer = VBoxContainer.new()
	diff_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_row.add_child(diff_col)

	difficulty_label = text(diff_col, tr("BOT_DIFFICULTY"), COLOR_DIM)
	bot.danger_picker = picker(diff_col)
	for d in range(7):
		var d_name: String = tr("BOT_NIGHTMARE") if d == 6 else tr("BOT_DANGER") % d
		bot.danger_picker.add_item(d_name, d)
	bot.danger_picker.selected = clamp(bot.difficulty, 0, 6)

	# Objective (Right)
	var obj_col: VBoxContainer = VBoxContainer.new()
	obj_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_row.add_child(obj_col)

	objective_title_label = text(obj_col, tr("BOT_OBJECTIVE"), COLOR_DIM)
	bot.objective_picker = picker(obj_col)
	bot.objective_picker.add_item(tr("BOT_WIN_RUN"))
	bot.objective_picker.set_item_metadata(0, null)

	for challenge in ChallengeService.challenges:
		if challenge.my_id.begins_with("chal_") and (not bot.goals.completed(challenge) or challenge.my_id == OS.get_environment("BROTATO_OBJECTIVE_ID")):
			bot.objective_picker.add_item(challenge.get_name_text())
			bot.objective_picker.set_item_metadata(bot.objective_picker.get_item_count() - 1, challenge)
			if challenge.my_id == OS.get_environment("BROTATO_OBJECTIVE_ID"):
				bot.objective_picker.selected = bot.objective_picker.get_item_count() - 1

	bot.objective_picker.connect("item_selected", bot, "objective_selected")

	bot.objective_label = text(settings_card, "", COLOR_MUTED, small_font)
	bot.objective_label.autowrap = true
	bot.objective_selected(bot.objective_picker.selected)

	# --------------------------------------------------------------------------
	# 3. Simulation Speed Card
	# --------------------------------------------------------------------------
	var speed_card: VBoxContainer = card(content)

	var speed_header_row: HBoxContainer = HBoxContainer.new()
	speed_card.add_child(speed_header_row)

	speed_header = text(speed_header_row, tr("BOT_SPEED"), COLOR_ACCENT)
	speed_header.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var initial_speed: float = 1.0
	var env_speed: String = OS.get_environment("BROTATO_SPEED")
	if env_speed != "":
		initial_speed = float(env_speed)

	bot.speed_readout = text(speed_header_row, tr("BOT_SPEED_REQ") % initial_speed, COLOR_TEXT)

	bot.speed_slider = HSlider.new()
	apply_theme(bot.speed_slider)
	bot.speed_slider.min_value = 0.5
	bot.speed_slider.max_value = 30.0
	bot.speed_slider.step = 0.5
	bot.speed_slider.rect_min_size.y = 26.0
	bot.speed_slider.value = initial_speed
	bot.speed_slider.connect("value_changed", bot, "set_speed")
	speed_card.add_child(bot.speed_slider)

	var presets: HBoxContainer = HBoxContainer.new()
	presets.add_constant_override("separation", 8)
	speed_card.add_child(presets)
	for spd in [1, 2, 5, 10, 20]:
		var preset: Button = button(presets, "%d×" % spd, bot, "speed_preset", [spd])
		preset.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	bot.performance_label = text(speed_card, "", COLOR_MUTED, small_font)
	bot.performance_label.autowrap = true

	# --------------------------------------------------------------------------
	# 4. Live Telemetry
	# --------------------------------------------------------------------------
	bot.live_stats = text(content, tr("BOT_WAITING_RUN"), COLOR_DIM)
	bot.live_stats.autowrap = true

	# Hidden compatibility worker spinbox
	bot.instances_box = SpinBox.new()
	bot.instances_box.min_value = 1
	bot.instances_box.max_value = 4
	bot.instances_box.value = 1

	# --------------------------------------------------------------------------
	# Footer Action Buttons
	# --------------------------------------------------------------------------
	start_btn = button(root, tr("BOT_START_RUN"), bot, "start_run", [], true)

	var actions: HBoxContainer = HBoxContainer.new()
	actions.add_constant_override("separation", 8)
	root.add_child(actions)

	pause_btn = button(actions, tr("BOT_PAUSE_RESUME"), bot, "toggle_pause")
	pause_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	stop_btn = button(actions, tr("BOT_STOP"), bot, "stop_bot")
	stop_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	dev_btn = button(actions, tr("BOT_DEV_VIEW"), bot, "toggle_developer")
	dev_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	bot.status = text(root, tr("BOT_SHORTCUT_HINT"), COLOR_MUTED, small_font)
	bot.status.align = Label.ALIGN_CENTER

	bot.set_speed(bot.speed_slider.value)


# ------------------------------------------------------------------------------
# Dynamic Retranslation on Language Change
# ------------------------------------------------------------------------------

func retranslate(bot: Node) -> void:
	if title_label: title_label.text = tr("BOT_MENU_TITLE")
	if subtitle_label: subtitle_label.text = tr("BOT_SUBTITLE")
	if close_btn: close_btn.text = tr("BOT_CLOSE")
	if campaign_box_ref: campaign_box_ref.text = tr("BOT_CAMPAIGN")
	if run_settings_header: run_settings_header.text = tr("BOT_RUN_SETTINGS")
	if character_label: character_label.text = tr("BOT_CHARACTER")
	if auto_character_ref: auto_character_ref.text = tr("BOT_AUTO_CHARACTER")
	if difficulty_label: difficulty_label.text = tr("BOT_DIFFICULTY")
	if objective_title_label: objective_title_label.text = tr("BOT_OBJECTIVE")
	if speed_header: speed_header.text = tr("BOT_SPEED")
	if start_btn: start_btn.text = tr("BOT_START_RUN")
	if pause_btn: pause_btn.text = tr("BOT_PAUSE_RESUME")
	if stop_btn: stop_btn.text = tr("BOT_STOP")
	if dev_btn: dev_btn.text = tr("BOT_DEV_VIEW")
	if bot.status: bot.status.text = tr("BOT_SHORTCUT_HINT")

	if bot.danger_picker:
		var cur_danger: int = bot.danger_picker.selected
		bot.danger_picker.clear()
		for d in range(7):
			var d_name: String = tr("BOT_NIGHTMARE") if d == 6 else tr("BOT_DANGER") % d
			bot.danger_picker.add_item(d_name, d)
		bot.danger_picker.selected = clamp(cur_danger, 0, 6)

	if bot.objective_picker and bot.objective_picker.get_item_count() > 0:
		bot.objective_picker.set_item_text(0, tr("BOT_WIN_RUN"))

	if bot.character_picker and bot.available_characters.size() > 0:
		var cur_char: int = bot.character_picker.selected
		bot.character_picker.clear()
		for ch in bot.available_characters:
			bot.character_picker.add_item(tr(ch.name))
		if cur_char >= 0 and cur_char < bot.available_characters.size():
			bot.character_picker.selected = cur_char

	if bot.speed_readout and bot.speed_slider:
		bot.speed_readout.text = tr("BOT_SPEED_REQ") % bot.speed_slider.value
