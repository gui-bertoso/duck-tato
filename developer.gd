extends Reference

# ==============================================================================
# BrotatoBot - Developer View & Diagnostics HUD
# ==============================================================================
# Provides in-game real-time diagnostics (F7):
# 1. Prediction Overlay: collision outlines, clearance margins, projectile threats,
#    candidate movement vectors, and chosen paths.
# 2. Diagnostics Panel: current objective progress, performance metrics,
#    and scrollable run history bar chart.

var bot = null
var panel: PanelContainer = null
var title: Label = null
var progress_label: Label = null
var decision_label: Label = null
var chart: Control = null
var world: Node2D = null
var last_refresh: float = -10.0


# ------------------------------------------------------------------------------
# Initialization & UI Layout
# ------------------------------------------------------------------------------

func build(owner, canvas) -> void:
    bot = owner
    var ui = load(bot.bot_root().plus_file("ui.gd")).new()

    world = DebugWorldOverlay.new()
    world.z_index = 1000
    bot.add_child(world)
    world.hide()

    panel = PanelContainer.new()
    panel.rect_min_size.x = 800
    panel.add_stylebox_override("panel", ui.style())
    ui.apply_theme(panel)
    canvas.add_child(panel)

    var box = VBoxContainer.new()
    box.add_constant_override("separation", 8)
    panel.add_child(box)

    ui.text(box, "Developer View (F7)", Color.white)

    title = ui.text(box, "Current objective: waiting", Color("f0ede5"))
    title.autowrap = true
    title.rect_min_size = Vector2(730, 40)

    progress_label = ui.text(box, "", Color("b8b5ad"))
    progress_label.autowrap = true
    progress_label.rect_min_size = Vector2(730, 35)

    decision_label = ui.text(box, "", Color("b8b5ad"))
    decision_label.autowrap = true
    decision_label.rect_min_size = Vector2(730, 32)

    ui.text(box, "Pink: enemy · Orange: projectile")
    ui.text(box, "Halo: clearance · Blue: target · Green: choice")
    ui.text(box, "Runs per achievement (scroll for more)", Color("ffff00"))

    chart = DebugChartControl.new()
    chart.rect_min_size = Vector2(730, 420)
    ui.apply_theme(chart)
    box.add_child(chart)

    ui.text(box, "Bars: runs · Orange: deaths", Color("cccccc"))
    ui.text(box, "Recorded attempts; scroll to see more.", Color("b8b5ad"))

    panel.hide()


# ------------------------------------------------------------------------------
# Visibility & Updates
# ------------------------------------------------------------------------------

func toggle() -> void:
    panel.visible = not panel.visible
    world.visible = panel.visible

    if panel.visible:
        bot.menu.hide()
        last_refresh = -10.0


func tick() -> void:
    if not panel.visible:
        return

    var size = bot.get_viewport().get_texture().get_size() / bot.get_viewport().get_final_transform().get_scale()
    panel.rect_position = Vector2(
        max(16.0, size.x - panel.rect_size.x - 16.0),
        max(40.0, (size.y - panel.rect_size.y) * 0.5)
    )

    var scene = bot.get_tree().current_scene
    world.visible = (
        bot.enabled
        and is_instance_valid(scene)
        and scene.has_method("_get_live_players")
        and not scene._cleaning_up
    )

    var character_name = "character"
    if not bot.available_characters.empty():
        character_name = tr(bot.available_characters[bot.character_picker.selected].name)

    var name_str = ("Win with " + character_name) if bot.objective == null else bot.objective.get_name_text()
    title.text = ("Pursuing: " if bot.enabled else "Objective: ") + name_str

    if RunData.get_player_count() > 0:
        progress_label.text = bot.goals.progress(0, scene)
    else:
        progress_label.text = "Waiting for a run"

    if bot.prerequisite_run:
        progress_label.text += " · prerequisite / Danger %d" % bot.difficulty

    if not world.snapshot.empty():
        decision_label.text = (
            "%d candidates · %s · %d threats\n"
            + "0.32s prediction · %.1f× measured · %.0f FPS"
        ) % [
            world.snapshot.candidates.size(),
            world.snapshot.get("policy", "avoidance"),
            world.snapshot.threats.size(),
            bot.realised_speed,
            Engine.get_frames_per_second()
        ]

    # Refresh telemetry chart every 5 seconds
    if bot.age - last_refresh < 5.0:
        return

    last_refresh = bot.age
    var output = []

    if not bot.workshop:
        OS.execute("python3", [bot.bot_root().plus_file("telemetry.py")], false, output, false)

    if bot.workshop:
        chart.rows = bot.metrics.rows()
    else:
        var file = File.new()
        if file.open(bot.bot_root().plus_file("telemetry.json"), File.READ) != OK:
            return
        var parsed = JSON.parse(file.get_as_text())
        file.close()

        if parsed.error != OK or not (parsed.result is Dictionary) or not parsed.result.has("goals"):
            return
        chart.rows = parsed.result.goals.values()

    chart.rows.sort_custom(self, "sort_rows")

    for c in ChallengeService.challenges:
        chart.names[c.my_id] = c.get_name_text()

    for c in ItemService.characters:
        chart.names["win_" + c.my_id] = "Win with " + tr(c.name)

    chart.offset = min(chart.offset, max(0, chart.rows.size() - 6))
    chart.update()


func sort_rows(a, b) -> bool:
    if a.id == b.id:
        return false
    if a.id == bot.goals.id:
        return true
    if b.id == bot.goals.id:
        return false
    return a.attempts > b.attempts if a.attempts != b.attempts else a.id < b.id


# ==============================================================================
# Inner Class: DebugWorldOverlay (Visual trajectory & collision drawing)
# ==============================================================================

class DebugWorldOverlay:
    extends Node2D

    var snapshot: Dictionary = {}

    func _draw() -> void:
        if snapshot.empty():
            return

        var origin: Vector2 = snapshot.origin
        var bounds_rect: Rect2 = Rect2(snapshot.bounds_min, snapshot.bounds_max - snapshot.bounds_min)

        # Arena bounds & player position
        draw_rect(bounds_rect, Color(0.6, 0.7, 1.0, 0.7), false, 2.0)
        draw_circle(origin, 14.0, Color(0.2, 1.0, 0.9, 0.25))

        # Objective / pickup target
        draw_line(origin, snapshot.goal, Color(0.2, 0.7, 1.0, 0.8), 2.0)
        draw_circle(snapshot.goal, 8.0, Color(0.2, 0.7, 1.0, 0.8))

        # Nearby threats (enemies & projectiles)
        var threat_count: int = min(160, snapshot.threats.size())
        for i in range(threat_count):
            var threat = snapshot.threats[i]
            var color: Color = Color(1.0, 0.65, 0.2, 0.7) if threat.projectile else Color(1.0, 0.3, 0.35, 0.7)
            var radius: float = threat.get("collision_radius", max(1.0, threat.radius - 14.0))
            var collision = threat.get("collision", {})

            if collision.get("kind", "") == "rectangle":
                draw_polyline(collision.points, color, 1.5)
            elif collision.get("kind", "") == "circle":
                draw_arc(collision.position, collision.radius, 0.0, TAU, 24, color, 1.5)
            else:
                draw_arc(threat.position, radius, 0.0, TAU, 24, color, 1.5)

            # Safety clearance halo
            draw_arc(threat.position, threat.radius + 34.0, 0.0, TAU, 24, Color(color.r, color.g, color.b, 0.16), 1.0)
            # Velocity vector
            draw_line(threat.position, threat.position + threat.velocity * 0.32, color, 1.0)

        # Candidate trajectories
        for candidate in snapshot.candidates:
            draw_line(origin, candidate.future, Color(0.7, 0.8, 1.0, 0.2), 1.0)

        # Chosen future path
        draw_line(origin, snapshot.future, Color(0.2, 1.0, 0.65, 1.0), 4.0)
        draw_circle(snapshot.future, 6.0, Color(0.2, 1.0, 0.65, 1.0))

        # Nearest threat collision raycast
        for threat in snapshot.threats:
            var relative: Vector2 = threat.position - origin
            var velocity: Vector2 = threat.velocity - snapshot.direction * snapshot.speed
            var t: float = clamp(-relative.dot(velocity) / max(1.0, velocity.length_squared()), 0.0, 0.32)

            if (relative + velocity * t).length() - threat.radius < 80.0:
                var player_future: Vector2 = origin + snapshot.direction * snapshot.speed * t
                var threat_future: Vector2 = threat.position + threat.velocity * t
                draw_line(player_future, threat_future, Color(1.0, 0.2, 0.4, 0.75), 2.0)


# ==============================================================================
# Inner Class: DebugChartControl (Telemetry history bar chart)
# ==============================================================================

class DebugChartControl:
    extends Control

    var rows: Array = []
    var offset: int = 0
    var names: Dictionary = {}

    func _gui_input(event: InputEvent) -> void:
        if event is InputEventMouseButton and event.pressed:
            if event.button_index == BUTTON_WHEEL_DOWN:
                offset = min(max(0, rows.size() - 6), offset + 1)
            elif event.button_index == BUTTON_WHEEL_UP:
                offset = max(0, offset - 1)
            update()

    func _draw() -> void:
        var font = load("res://resources/fonts/actual/base/font_22.tres")
        var maximum: float = 1.0

        for row in rows:
            maximum = max(maximum, float(row.attempts))

        var end_idx: int = min(rows.size(), offset + 6)
        for i in range(offset, end_idx):
            var row = rows[i]
            var y: float = 32.0 + float(i - offset) * 70.0
            var title_text: String = names.get(row.id, row.id.replace("chal_", ""))

            if title_text.length() > 36:
                title_text = title_text.substr(0, 33) + "…"

            draw_string(font, Vector2(0.0, y), title_text, Color("f0ede5"))

            var width: float = 650.0 * float(row.attempts) / maximum
            var failed_width: float = width * float(row.failed) / max(1.0, float(row.attempts))

            # Total attempts bar (blue)
            draw_rect(Rect2(0.0, y + 8.0, width, 10.0), Color("456f9a"))
            # Failed attempts bar (orange)
            draw_rect(Rect2(0.0, y + 8.0, failed_width, 10.0), Color("e7a563"))

            var result: String = "%d runs" % row.attempts
            if not row.completion_attempts.empty():
                result += " · completed on run %d" % row.completion_attempts[0]
            else:
                result += " · no completion"

            draw_string(font, Vector2(0.0, y + 55.0), result, Color("b8b5ad"))

        if rows.empty():
            draw_string(font, Vector2(0.0, 25.0), "No recorded runs yet.", Color("b8b5ad"))
