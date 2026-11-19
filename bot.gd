extends Node

# ==============================================================================
# BrotatoBot - Autonomous Agent Core Controller
# ==============================================================================
# Orchestrates game loop hooks, navigation steering, build purchases, level-up
# upgrades, menu navigation, achievement progression, and multi-instance sync.

# ------------------------------------------------------------------------------
# Core State & Configuration
# ------------------------------------------------------------------------------

var workshop: bool = false
var resource_root: String = ""
var metrics = null
var goals = null
var planner = null
var developer = null

var saved_runtime: Dictionary = {}
var enabled: bool = false
var paused_by_bot: bool = false

var worker: int = int(OS.get_environment("BROTATO_WORKER"))
var character_index: int = int(OS.get_environment("BROTATO_CHARACTER"))
var character_id: String = OS.get_environment("BROTATO_CHARACTER_ID")
var difficulty: int = int(OS.get_environment("BROTATO_DIFFICULTY"))
var test_seconds: float = float(OS.get_environment("BROTATO_TEST_SECONDS"))

var available_characters: Array = []
var objective = null
var chain_target = null
var prerequisite_run: bool = false
var claimed_id: String = ""
var blocked_objectives: Array = []
var busy_objectives: Array = []
var attempts: int = 0

# ------------------------------------------------------------------------------
# UI & HUD References
# ------------------------------------------------------------------------------

var ui: Reference = null
var menu: PanelContainer = null
var menu_scroll: ScrollContainer = null
var backdrop: ColorRect = null
var character_picker: OptionButton = null
var objective_picker: OptionButton = null
var danger_picker: OptionButton = null
var speed_slider: HSlider = null
var instances_box: SpinBox = null

var profile_label: Label = null
var objective_label: Label = null
var speed_readout: Label = null
var performance_label: Label = null
var live_stats: Label = null
var status: Label = null
var auto_character: CheckBox = null
var campaign_box: CheckBox = null

var overlay: CanvasLayer = null
var label: Label = null
var objective_hud: Label = null

# ------------------------------------------------------------------------------
# Runtime Tracking & Actuators
# ------------------------------------------------------------------------------

var actuators: Dictionary = {}
var original: Dictionary = {}
var last_health: Dictionary = {}

var clock: float = 0.0
var age: float = 0.0
var telemetry_time: float = 0.0
var screenshot_done: bool = false
var last_scene: int = 0
var scene_age: float = 0.0
var selected: bool = false
var shop_rerolls: int = 0

var decision_elapsed: float = 0.0
var simulation_elapsed: float = 0.0
var realised_speed: float = 0.0
var real_start_ms: int = 0
var sample_start_ms: int = 0
var highest_wave: int = 0

var build_weights: Dictionary = {
    "stat_max_hp": 1.8,
    "stat_armor": 4.0,
    "stat_speed": 1.4,
    "stat_dodge": 1.7,
    "stat_hp_regeneration": 2.5,
    "stat_lifesteal": 2.5,
    "stat_percent_damage": 1.4,
    "stat_crit_chance": 1.0,
    "stat_range": 0.2,
    "stat_attack_speed": 1.7,
    "stat_melee_damage": 0.0,
    "stat_ranged_damage": 0.0,
    "stat_elemental_damage": 0.0,
    "stat_engineering": 0.0,
    "stat_harvesting": 2.0,
    "stat_luck": 0.5
}


# ==============================================================================
# Initialization & Lifecycle
# ==============================================================================

func bot_root() -> String:
    if resource_root != "":
        return resource_root
    return OS.get_environment("BROTATO_BOT_ROOT")


func _ready() -> void:
    saved_runtime = {
        "locale": TranslationServer.get_locale(),
        "mute": AudioServer.is_bus_mute(0),
        "iterations": Engine.iterations_per_second,
        "vsync": OS.vsync_enabled,
        "fps": Engine.target_fps,
        "focus": ProgressData.settings.pause_on_focus_lost,
        "limit": ProgressData.settings.limit_fps
    }

    # Initialize internationalization matching game language
    var i18n_path: String = bot_root().plus_file("i18n.gd")
    var i18n_script = load(i18n_path)
    if i18n_script:
        i18n_script.register()

    pause_mode = Node.PAUSE_MODE_PROCESS

    if not workshop:
        ProgressData.settings.pause_on_focus_lost = false
        ProgressData.settings.limit_fps = false

    real_start_ms = OS.get_ticks_msec()
    sample_start_ms = real_start_ms

    goals = load(bot_root().plus_file("objectives.gd")).new()
    planner = load(bot_root().plus_file("movement.gd")).new()

    if not workshop and (OS.get_environment("BROTATO_WORKER") != "" or OS.get_environment("BROTATO_VALIDATE") == "1"):
        AudioServer.set_bus_mute(0, true)
    print("BOT_AUDIO_MUTED master=", AudioServer.is_bus_mute(0))

    var canvas: CanvasLayer = CanvasLayer.new()
    overlay = canvas
    canvas.layer = 100
    add_child(canvas)

    label = Label.new()
    label.add_font_override("font", load("res://resources/fonts/actual/base/font_22.tres"))
    label.rect_position = Vector2(12, 12)
    label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    canvas.add_child(label)

    metrics = load(bot_root().plus_file("history.gd")).new()
    metrics.initialize(
        workshop,
        test_seconds > 0.0 or OS.get_environment("BROTATO_REPLAY_OBJECTIVE") == "1"
    )

    sync_steam_unlocks()
    create_menu(canvas)

    objective_hud = Label.new()
    objective_hud.add_font_override("font", load("res://resources/fonts/actual/base/font_22.tres"))
    objective_hud.rect_position = Vector2(12, 32)
    objective_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
    canvas.add_child(objective_hud)

    developer = load(bot_root().plus_file("developer.gd")).new()
    developer.build(self, canvas)

    if OS.get_environment("BROTATO_DEVELOPER") == "1":
        developer.toggle()

    if not workshop:
        export_challenges()

    print("BOT_READY worker=", worker)

    if OS.get_environment("BROTATO_EXPORT_CHARACTERS") != "":
        export_characters()

    if OS.get_environment("BROTATO_VALIDATE") == "1":
        call_deferred("validate_profiles")


func _exit_tree() -> void:
    release_goal()

    if not saved_runtime.empty():
        TranslationServer.set_locale(saved_runtime.locale)
        AudioServer.set_bus_mute(0, saved_runtime.mute)
        Engine.time_scale = 1.0
        Engine.iterations_per_second = saved_runtime.iterations
        Engine.target_fps = saved_runtime.fps
        OS.vsync_enabled = saved_runtime.vsync
        ProgressData.settings.pause_on_focus_lost = saved_runtime.focus
        ProgressData.settings.limit_fps = saved_runtime.limit


func _notification(what: int) -> void:
    if what == MainLoop.NOTIFICATION_TRANSLATION_CHANGED:
        if ui != null and ui.has_method("retranslate"):
            ui.retranslate(self)


# ==============================================================================
# Keyboard Shortcuts & Runtime Speed Control
# ==============================================================================

func _input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        if event.scancode == KEY_F7:
            developer.toggle()
            get_tree().set_input_as_handled()

        elif event.scancode == KEY_F6:
            menu.visible = not menu.visible
            if menu.visible:
                developer.panel.hide()
                developer.world.hide()
            get_tree().set_input_as_handled()

        elif event.scancode == KEY_F8:
            toggle_pause()
            get_tree().set_input_as_handled()


func toggle_pause() -> void:
    enabled = not enabled

    if enabled:
        if paused_by_bot:
            get_tree().paused = false
            paused_by_bot = false
        set_speed(speed_slider.value)
    else:
        if not get_tree().paused:
            get_tree().paused = true
            paused_by_bot = true

        Engine.time_scale = 1.0
        for id in actuators:
            var player = instance_from_id(id)
            if is_instance_valid(player):
                player._current_movement_behavior = original[id]

    print("BOT_ENABLED ", enabled)


func hide_menu() -> void:
    menu.hide()


func speed_preset(value: float) -> void:
    speed_slider.value = value


func set_speed(value: float) -> void:
    value = clamp(value, 0.5, 30.0)

    Engine.time_scale = value if enabled and not paused_by_bot else 1.0
    Engine.iterations_per_second = int(60.0 * max(1.0, value)) if enabled and not paused_by_bot else 60
    OS.vsync_enabled = (value <= 1.0)
    Engine.target_fps = int(max(60.0, ceil(value * 10.0))) if enabled and not paused_by_bot else 60

    speed_readout.text = tr("BOT_SPEED_REQ") % value
    print("BOT_SPEED requested=", value, " physics_hz=", Engine.iterations_per_second)


# ==============================================================================
# Physics Process & Steering Execution
# ==============================================================================

func _physics_process(delta: float) -> void:
    if not enabled or get_tree().paused:
        return

    var scene = get_tree().current_scene
    if not is_instance_valid(scene) or not scene.has_method("_get_live_players"):
        return

    simulation_elapsed += delta
    decision_elapsed += delta

    if decision_elapsed < 0.05:
        return

    decision_elapsed = fmod(decision_elapsed, 0.05)

    for player in scene._get_live_players():
        if actuators.has(player.get_instance_id()):
            steer(player, scene)


func steer(player: Node2D, main: Node) -> void:
    if not is_instance_valid(player) or player.dead or main._cleaning_up:
        return

    var id: int = player.get_instance_id()

    # Install the movement actuator on the player node
    if not actuators.has(id):
        var actuator = load(bot_root().plus_file("movement.gd")).new()
        add_child(actuator)
        actuator.init(player)
        actuators[id] = actuator
        original[id] = player._current_movement_behavior

    player._current_movement_behavior = actuators[id]

    var origin: Vector2 = player.global_position
    var index: int = player.player_index
    var hp_ratio: float = float(player.current_stats.health) / max(1.0, float(player.max_stats.health))

    if last_health.has(id) and player.current_stats.health < last_health[id]:
        print("BOT_HIT wave=", RunData.current_wave, " lost=", last_health[id] - player.current_stats.health, " hp=", player.current_stats.health)
    last_health[id] = player.current_stats.health

    # Collect enemy threat vectors
    var threats: Array = []
    for enemy in main._entity_spawner.get_all_enemies():
        if not is_instance_valid(enemy) or enemy.dead:
            continue
        if enemy.global_position.distance_squared_to(origin) > 640000.0:
            continue

        var radius: float = 20.0
        if is_instance_valid(enemy._collision) and enemy._collision.shape is CircleShape2D:
            radius = enemy._collision.shape.radius * abs(enemy._collision.global_scale.x)
        elif is_instance_valid(enemy._collision) and enemy._collision.shape is RectangleShape2D:
            radius = enemy._collision.shape.extents.length() * abs(enemy._collision.global_scale.x)

        threats.append({
            "position": enemy.global_position,
            "velocity": enemy.linear_velocity,
            "radius": radius + 14.0,
            "collision_radius": radius,
            "collision": collision_outline(enemy._collision) if developer.panel.visible else {},
            "severity": clamp(float(enemy.current_stats.damage) / 8.0, 1.0, 3.0),
            "projectile": false
        })

    # Collect projectile threat vectors
    if is_instance_valid(main._enemy_projectiles):
        for projectile in main._enemy_projectiles.get_children():
            if not (projectile is Projectile) or projectile._enable_stop_delay:
                continue
            if projectile.global_position.distance_squared_to(origin) > 810000.0:
                continue

            threats.append({
                "position": projectile.global_position,
                "velocity": projectile.velocity,
                "radius": 24.0,
                "collision_radius": 24.0,
                "collision": projectile_outline(projectile) if developer.panel.visible else {},
                "severity": 2.0,
                "projectile": true
            })

    # Determine optimal pickup / target position
    var goal: Vector2 = (player._min_pos + player._max_pos) * 0.5
    var goal_score: float = -INF
    var pickups: Array = main._materials_container.get_children()

    if is_instance_valid(main._consumables_container):
        pickups += main._consumables_container.get_children()

    var mode: String = goals.pickup_mode()
    var healing_allowed: bool = (mode != "no_healing") and not RunData.get_player_effect_bool(Keys.no_heal_hash, index)

    for pickup in pickups:
        if not (pickup is Node2D) or not pickup.visible:
            continue
        if mode == "leave_gold" and not (pickup is Consumable):
            continue

        var benefit: float = 100.0
        if pickup is Consumable:
            if pickup.has_damage_effect():
                continue
            if pickup.has_healing_effect():
                if not healing_allowed or (hp_ratio > 0.95 and mode != "all_fruit"):
                    continue
                benefit = 280.0 + (1.0 - hp_ratio) * 700.0
            else:
                benefit = 170.0

        var possible: float = benefit - origin.distance_to(pickup.global_position) * 0.35
        if possible <= goal_score:
            continue

        var risk: float = 0.0
        for threat in threats:
            var distance: float = pickup.global_position.distance_to(threat.position) - threat.radius
            if distance < 100.0:
                risk += max(0.0, 100.0 - distance) * threat.severity * 2.5

        var value: float = possible - risk
        if value > goal_score:
            goal_score = value
            goal = pickup.global_position

    # Specific challenge target modifications
    if goals.id == "chal_forest":
        for tree in main._entity_spawner.neutrals:
            if is_instance_valid(tree):
                threats.append({
                    "position": tree.global_position,
                    "velocity": Vector2.ZERO,
                    "radius": 230.0,
                    "severity": 3.0,
                    "projectile": false
                })

    if goals.id == "chal_lootworm":
        goal = (player._min_pos + player._max_pos) * 0.5

    if goals.id == "chal_rookie":
        var enemies = main._entity_spawner.get_all_enemies()
        if not enemies.empty():
            actuators[id].direction = origin.direction_to(enemies[0].global_position)
            publish_decision(origin, enemies[0].global_position, threats, player, [], "take damage")
            return

    if goals.id == "chal_jellyshield" and hp_ratio > 0.65 and is_instance_valid(main._enemy_projectiles):
        for projectile in main._enemy_projectiles.get_children():
            if (projectile is Projectile) and not projectile._enable_stop_delay:
                actuators[id].direction = origin.direction_to(projectile.global_position + projectile.velocity * 0.15)
                publish_decision(origin, projectile.global_position, threats, player, [], "take projectile hits")
                return

    if goals.id == "chal_reckless" and player.current_stats.health > 1:
        for enemy in main._entity_spawner.get_all_enemies():
            if not is_instance_valid(enemy) or enemy.dead:
                continue
            var damage: int = max(1, round(enemy.current_stats.damage * RunData.get_armor_coef(player.current_stats.armor)))
            if player.current_stats.health - damage >= 1:
                actuators[id].direction = origin.direction_to(enemy.global_position)
                publish_decision(origin, enemy.global_position, threats, player, [], "finish with 1 HP")
                return

    var weapon_range: float = 200.0
    var melee: bool = false
    var weapons: Array = RunData.get_player_weapons(index)

    if not weapons.empty():
        weapon_range = max(80.0, weapons[0].stats.max_range + Utils.get_stat(Keys.stat_range_hash, index))
        melee = (weapons[0].type == WeaponType.MELEE)

    if goals.id == "chal_lumberjack":
        var closest_tree: float = INF
        for tree in main._entity_spawner.neutrals:
            if not is_instance_valid(tree):
                continue
            var distance: float = origin.distance_squared_to(tree.global_position)
            if distance < closest_tree:
                closest_tree = distance
                goal = tree.global_position

    if goals.id == "chal_giant_slayer":
        for enemy in main._entity_spawner.get_all_enemies():
            if is_instance_valid(enemy) and (enemy is Boss) and not enemy.dead:
                goal = enemy.global_position + enemy.global_position.direction_to(origin) * max(90.0, weapon_range * 0.55)
                break

    if goals.id == "chal_cautious":
        var closest_enemy: float = INF
        for enemy in main._entity_spawner.get_all_enemies():
            if not is_instance_valid(enemy) or enemy.dead:
                continue
            var distance: float = origin.distance_squared_to(enemy.global_position)
            if distance < closest_enemy:
                closest_enemy = distance
                goal = enemy.global_position + enemy.global_position.direction_to(origin) * max(300.0, weapon_range * 0.85)

    # Compute optimal vector trajectory
    planner.capture_candidates = developer.panel.visible
    actuators[id].direction = planner.choose(
        origin,
        player.get_move_speed(),
        goal,
        player._min_pos,
        player._max_pos,
        threats,
        actuators[id].direction,
        hp_ratio,
        RunData.get_player_effect_bool(Keys.can_attack_while_moving_hash, index),
        weapon_range,
        melee
    )

    publish_decision(origin, goal, threats, player, planner.candidates, "avoidance")


func publish_decision(
    origin: Vector2,
    goal: Vector2,
    threats: Array,
    player: Node2D,
    candidates: Array,
    policy: String
) -> void:
    if not developer.panel.visible:
        return

    var dir: Vector2 = actuators[player.get_instance_id()].direction
    var spd: float = player.get_move_speed()

    developer.world.snapshot = {
        "origin": origin,
        "goal": goal,
        "threats": threats,
        "candidates": candidates.duplicate(),
        "direction": dir,
        "speed": spd,
        "future": origin + dir * spd * 0.32,
        "bounds_min": player._min_pos,
        "bounds_max": player._max_pos,
        "policy": policy
    }
    developer.world.update()


# ==============================================================================
# Frame Processing & Game State Machine
# ==============================================================================

func _process(delta: float) -> void:
    overlay.transform = Transform2D.IDENTITY
    age = float(OS.get_ticks_msec() - real_start_ms) / 1000.0

    if not workshop and OS.get_environment("BROTATO_WORKER") != "":
        if not AudioServer.is_bus_mute(0):
            AudioServer.set_bus_mute(0, true)

    var visible_size: Vector2 = get_viewport().get_texture().get_size() / get_viewport().get_final_transform().get_scale()
    menu_scroll.rect_min_size.y = clamp(visible_size.y - 280.0, 200.0, 520.0)
    backdrop.rect_size = visible_size
    backdrop.visible = menu.visible
    menu.rect_size.y = 0.0
    menu.rect_position = Vector2(
        max(16.0, (visible_size.x - menu.rect_size.x) * 0.5),
        max(16.0, (visible_size.y - menu.rect_size.y) * 0.5)
    )

    # Measured simulation speed sampling
    if OS.get_ticks_msec() - sample_start_ms >= 2000:
        var wall: float = float(OS.get_ticks_msec() - sample_start_ms) / 1000.0
        realised_speed = simulation_elapsed / wall
        simulation_elapsed = 0.0
        sample_start_ms = OS.get_ticks_msec()
        performance_label.text = tr("BOT_SPEED_MEASURED") % realised_speed

        if enabled:
            print("BOT_PERF requested=", speed_slider.value, " actual=", realised_speed, " fps=", Engine.get_frames_per_second())

    if test_seconds > 0.0 and age >= test_seconds:
        get_tree().quit()
        return

    clock += delta

    label.text = "Bot %02d  ·  %s  ·  %.1f× / measured %.1f×  ·  F6 menu  ·  F7 developer  ·  F8 pause" % [
        worker,
        "Playing" if enabled else ("Paused" if paused_by_bot else "Ready"),
        speed_slider.value,
        realised_speed
    ]

    if not screenshot_done and age > (10.0 if OS.get_environment("BROTATO_DEVELOPER") == "1" else 2.0) and OS.get_environment("BROTATO_SCREENSHOT") != "":
        screenshot_done = true
        call_deferred("capture_menu")

    var character_name: String = "character"
    if not available_characters.empty():
        character_name = tr(available_characters[character_picker.selected].name)

    objective_hud.text = "Pursuing: " + (objective.get_name_text() if objective != null else "win with " + character_name)
    label.rect_position = Vector2(12.0, visible_size.y - 68.0)
    objective_hud.rect_position = Vector2(12.0, visible_size.y - 32.0)
    label.visible = not menu.visible
    objective_hud.visible = not menu.visible

    if prerequisite_run:
        objective_hud.text += " · prerequisite / Danger %d" % difficulty

    developer.tick()

    if not enabled:
        return

    var scene: Node = get_tree().current_scene
    if not is_instance_valid(scene):
        return

    # Scene transition detection
    if last_scene != scene.get_instance_id():
        last_scene = scene.get_instance_id()
        scene_age = 0.0
        selected = false
        shop_rerolls = 0

        for actuator in actuators.values():
            if is_instance_valid(actuator):
                actuator.queue_free()

        developer.world.snapshot.clear()
        developer.world.update()
        actuators.clear()
        original.clear()
        last_health.clear()
        decision_elapsed = 0.0

        print("BOT_SCENE ", scene.filename)
        if scene.filename == "res://main.tscn":
            metrics.enter_wave()

    scene_age += delta

    # Steer players if not yet registered
    if scene.has_method("_get_live_players"):
        for player in scene._get_live_players():
            if not actuators.has(player.get_instance_id()):
                steer(player, scene)

    # Periodic telemetry logging
    if age - telemetry_time >= 5.0 and scene.has_method("_get_live_players"):
        telemetry_time = age
        highest_wave = max(highest_wave, RunData.current_wave)

        for p in scene._get_live_players():
            print(
                "BOT_TICK wave=", RunData.current_wave,
                " hp=", p.current_stats.health, "/", p.max_stats.health,
                " armor=", Utils.get_stat(Keys.stat_armor_hash, p.player_index),
                " position=", p.global_position,
                " paused=", get_tree().paused
            )
            live_stats.text = tr("BOT_STATUS_RUNNING") % [
                RunData.current_wave,
                p.current_stats.health,
                p.max_stats.health,
                Utils.get_stat(Keys.stat_armor_hash, p.player_index)
            ]
            objective_label.text = goals.progress(0, scene)
            if objective != null:
                print("BOT_OBJECTIVE_PROGRESS ", objective.my_id, " ", objective_label.text)

    if clock < 0.35 or scene_age < 1.5:
        return

    clock = 0.0

    # Custom scripted objective actions
    if goals.actions(self, scene):
        return

    # Level-up choices
    if scene.has_method("_get_live_players"):
        if choices(scene):
            return

    # Objective completion check
    if objective != null and goals.completed(objective) and OS.get_environment("BROTATO_REPLAY_OBJECTIVE") != "1":
        print("BOT_OBJECTIVE_COMPLETED ", objective.my_id)
        metrics.complete()

        if chain_target != null and not goals.completed(chain_target):
            objective_picker.selected = find_objective(chain_target.my_id)
            start_run()
            return

        chain_target = null

        if campaign_box.pressed and next_objective():
            return

        stop_bot()
        menu.show()
        status.text = "Achievement completed: " + objective.get_name_text()
        return

    if get_tree().paused:
        return

    # Retry wave / death handling
    if scene.has_method("_get_live_players") and scene._retry_wave.is_visible_in_tree():
        print("BOT_RESTART failed wave=", RunData.current_wave, " character=", character_id, " highest=", highest_wave)
        metrics.fail()
        start_run()
        return

    # Shop handling
    if scene.has_method("_get_shop_items_container"):
        shop(scene)

    # End of run (victory or defeat)
    elif scene.has_method("_on_RestartButton_pressed") and scene.filename.find("end_run") >= 0:
        if RunData.run_won:
            print("BOT_RUN_WIN objective=", goals.id, " character=", character_id)
            metrics.win()

            if prerequisite_run:
                start_run()
                return

            if campaign_box.pressed and next_objective():
                return

            stop_bot()
            menu.show()
            status.text = "Run won! Choose the next character."
        else:
            metrics.fail()
            print("BOT_RESTART failed wave=", RunData.current_wave)
            start_run()

    # Pre-run selection menus
    elif scene.has_method("_get_unlocked_elements") and not selected:
        select_menu(scene)

    elif scene.filename.ends_with("title_screen.tscn") and scene_age > 3.0:
        get_tree().change_scene(MenuData.character_selection_scene)


# ==============================================================================
# Build AI, Stat Scoring & Shop Optimization
# ==============================================================================

func stat_weight(key: String, index: int) -> float:
    var character = RunData.get_player_character(index)
    var weight: float = float(build_weights.get(key, 0.0))

    if key in ["stat_melee_damage", "stat_ranged_damage", "stat_elemental_damage"]:
        var scaling: float = 0.0
        for weapon in RunData.get_player_weapons(index):
            for entry in weapon.stats.scaling_stats:
                var entry_key: String = Keys.hash_to_string.get(entry[0], "") if entry[0] is int else str(entry[0])
                if entry_key == key:
                    scaling += float(entry[1])
        weight = min(6.0, scaling * 2.0)

    if character.wanted_tags.has(key):
        weight = max(weight, 4.0) * 1.5

    if key == "stat_engineering" and character.wanted_tags.has("structure"):
        weight = 6.0

    var wave: int = RunData.current_wave

    if key == "stat_harvesting":
        if wave >= 12:
            weight *= 0.08
        elif wave >= 8:
            weight *= 0.3

    if key == "stat_max_hp" and RunData.get_player_max_health(index) < 30 + wave * 3:
        weight *= 1.8

    if key == "stat_armor":
        var armor: float = Utils.get_stat(Keys.stat_armor_hash, index)
        if armor < -30.0:
            weight *= 0.05
        elif armor < 3.0 + wave * 0.5:
            weight *= 1.7

    if key == "stat_speed" and Utils.get_stat(Keys.stat_speed_hash, index) < 8.0:
        weight *= 2.0

    if key in ["stat_hp_regeneration", "stat_lifesteal"]:
        var total_healing: float = (
            Utils.get_stat(Keys.stat_hp_regeneration_hash, index)
            + Utils.get_stat(Keys.stat_lifesteal_hash, index)
        )
        if total_healing < 4.0:
            weight *= 1.8

    if key in ["stat_hp_regeneration", "stat_lifesteal"] and RunData.get_player_effect_bool(Keys.no_heal_hash, index):
        weight = 0.0

    if RunData.get_player_effect_bool(Keys.pacifist_hash, index) and key in [
        "stat_percent_damage", "stat_attack_speed", "stat_melee_damage",
        "stat_ranged_damage", "stat_elemental_damage", "stat_engineering",
        "stat_crit_chance"
    ]:
        weight = 0.0

    var hash_id = Keys.generate_hash(key)
    if key.begins_with("stat_"):
        weight *= max(0.0, RunData.get_stat_gain(hash_id, index))

    weight += goals.stat_bonus(key)
    return weight


func weapon_affinity(weapon, character) -> float:
    var rating: float = 0.0

    for effect in character.effects:
        if effect.custom_key == "starting_weapon" and str(effect.key).begins_with(weapon.weapon_id + "_"):
            rating += 20.0
        if effect is ClassBonusEffect:
            for family in weapon.sets:
                if family.my_id == effect.set_id:
                    rating += effect.value * 0.4

    for scaling in weapon.stats.scaling_stats:
        var key: String = Keys.hash_to_string.get(scaling[0], "") if scaling[0] is int else str(scaling[0])
        if character.wanted_tags.has(key):
            rating += 20.0 * float(scaling[1])
        for effect in character.effects:
            if (effect is StatGainsModificationEffect) and effect.stats_modified.has(key):
                rating += effect.value * 0.15 * float(scaling[1])

    if character.wanted_tags.has("structure") and weapon.weapon_id in ["weapon_wrench", "weapon_screwdriver"]:
        rating += 55.0

    if character.my_id == "character_pacifist":
        rating += max(0, weapon.stats.knockback) * 1.5

    return rating


func score_item(item, index: int) -> float:
    if item == null:
        return -INF

    var character = RunData.get_player_character(index)
    if character.banned_items.has(item.my_id) or character.banned_upgrades.has(item.my_id):
        return -INF

    var score: float = 0.0
    var weapons: Array = RunData.get_player_weapons(index)

    if item is WeaponData:
        if not RunData.player_has_weapon_slots(index):
            return -INF
        if character.my_id == "character_engineer" and not (item.weapon_id in ["weapon_wrench", "weapon_screwdriver"]):
            return -INF

        var useful_scaling: bool = false
        for scaling in item.stats.scaling_stats:
            var key: String = Keys.hash_to_string.get(scaling[0], "") if scaling[0] is int else str(scaling[0])
            if RunData.get_stat_gain(Keys.generate_hash(key), index) > 0:
                useful_scaling = true

        if not useful_scaling and not character.wanted_tags.has("structure"):
            return -INF

        var predicted_damage: float = float(item.stats.damage)
        for scaling in item.stats.scaling_stats:
            var stat_id = scaling[0] if scaling[0] is int else Keys.generate_hash(str(scaling[0]))
            predicted_damage += Utils.get_stat(stat_id, index) * float(scaling[1])

        if predicted_damage <= 1.0 and item.stats.damage > 3 and not character.wanted_tags.has("structure"):
            return -INF

        score += 35.0 + float(item.tier) * 12.0 + weapon_affinity(item, character)

        if not weapons.empty() and item.type != weapons[0].type and weapon_affinity(item, character) < 50.0:
            score -= 100.0

        var matching_family: bool = false
        for weapon in weapons:
            if weapon.weapon_id == item.weapon_id:
                matching_family = true
                score += 45.0

        if weapons.size() >= 3 and not matching_family and weapon_affinity(item, character) < 40.0:
            score -= 65.0

        if RunData.get_player_effect_bool(Keys.pacifist_hash, index):
            score -= 35.0

    if item is ItemData:
        for tag in item.tags:
            if character.wanted_tags.has(tag):
                score += 10.0

    for effect in item.effects:
        score += effect_value(effect, index)
        if effect is StatGainsModificationEffect:
            for key in effect.stats_modified:
                score += effect.value * stat_weight(key, index) * 0.2

    return score + goals.item_bonus(item, index)


func effect_value(effect, index: int) -> float:
    var key: String = effect.key
    var contribution: float = effect.value * stat_weight(key, index)

    if key.begins_with("stat_"):
        var caps: Dictionary = {
            "stat_max_hp": "hp_cap",
            "stat_speed": "speed_cap",
            "stat_dodge": "dodge_cap",
            "stat_crit_chance": "crit_chance_cap"
        }
        if caps.has(key) and effect.value != 0:
            var hash_id = Keys.generate_hash(key)
            var before: float = Utils.get_stat(hash_id, index)
            var delta: float = float(effect.value) * RunData.get_stat_gain(hash_id, index)
            var cap: float = RunData.get_player_effect(Keys.generate_hash(caps[key]), index)
            if delta != 0.0:
                contribution *= (min(before + delta, cap) - min(before, cap)) / delta
        return contribution

    if key in [
        "no_heal", "lose_hp_per_second", "lose_hp_per_wave",
        "extra_enemies_next_wave", "extra_enemies_at_wave"
    ] or effect.custom_key in ["extra_enemies_next_wave", "extra_enemies_at_wave"]:
        if effect.value >= 0:
            return -100.0

    if key in ["number_of_enemies", "enemy_health", "enemy_damage", "enemy_speed"] and effect.value > 0:
        return -max(20.0, abs(effect.value) * 3.0)

    if key == "pickup_range":
        return effect.value * 0.12

    if key in ["consumable_heal", "consumables_heal_more"] and not RunData.get_player_effect_bool(Keys.no_heal_hash, index):
        return effect.value * 2.0

    if contribution == 0.0 and not (effect is StatGainsModificationEffect) and effect.get_sign(effect.effect_sign, effect.value) == Effect.Sign.NEGATIVE:
        return -max(8.0, min(60.0, abs(effect.value) * 1.5))

    return contribution


func shop(scene: Node) -> void:
    for index in range(RunData.get_player_count()):
        var container = scene._get_shop_items_container(index)
        var best = null
        var value: float = 0.0

        for offer in container._shop_items:
            if not offer.active or offer.item_data == null:
                continue

            var currency: int = RunData.get_player_currency(index)
            if goals.keep_gold(index):
                continue
            if offer.value > currency:
                continue

            var character = RunData.get_player_character(index)
            if RunData.get_player_effect_bool(Keys.hp_shop_hash, index) and currency - offer.value < max(5.0, currency * 0.55):
                continue
            if character.my_id == "character_saver" and RunData.current_wave > 2 and offer.value > currency * 0.4:
                continue
            if (offer.item_data is WeaponData) and not container._can_weapon_be_bought(offer):
                continue

            var s: float = score_item(offer.item_data, index) / max(1.0, float(offer.value))
            if s > value:
                value = s
                best = offer

        if best != null:
            print("BOT_BUY ", best.item_data.my_id, " price=", best.value)
            container.on_shop_item_buy_button_pressed(best)
            return

    if shop_rerolls < 2 and not goals.keep_gold(0):
        var currency: int = RunData.get_player_currency(0)
        var reroll_price: int = scene._reroll_price[0]
        if not RunData.get_player_effect_bool(Keys.hp_shop_hash, 0) and currency >= max(12, reroll_price * 4):
            shop_rerolls += 1
            print("BOT_REROLL ", shop_rerolls)
            scene._on_RerollButton_pressed(0)
            return

    for index in range(RunData.get_player_count()):
        if not scene._player_pressed_go_button[index]:
            scene._on_GoButton_pressed(index)


func choices(node: Node) -> bool:
    if node.has_method("_get_upgrade_uis") and node.is_visible_in_tree() and not node._button_pressed:
        if node._upgrades_container.is_visible_in_tree():
            var best = null
            var value: float = -INF

            for option in node._get_upgrade_uis():
                if not option.is_visible_in_tree():
                    continue
                var s: float = score_item(option.upgrade_data, node.player_index)
                if s > value:
                    best = option
                    value = s

            if best != null:
                print("BOT_UPGRADE ", best.upgrade_data.my_id)
                node._on_choose_button_pressed(best.upgrade_data)
                return true

        elif node._items_container.is_visible_in_tree():
            if score_item(node._item_data, node.player_index) >= 0.0:
                node._on_TakeButton_pressed()
            else:
                node._on_DiscardButton_pressed()
            return true

    for child in node.get_children():
        if choices(child):
            return true

    return false


# ==============================================================================
# Menu Automation & Run Setup
# ==============================================================================

func select_menu(scene: Node) -> void:
    var eligible: Array = []
    for element in scene._get_inventories()[0].get_children():
        if (element is InventoryElement) and not element.is_special and element.item != null and not element.item.is_locked:
            eligible.append(element)

    if eligible.empty():
        return

    var chosen = eligible[0]

    if scene.filename.find("character_selection") >= 0:
        chosen = eligible[posmod(character_index, eligible.size())]
        for element in eligible:
            if element.item.my_id == character_id:
                chosen = element

    elif scene.filename.find("weapon_selection") >= 0:
        var best_score: float = -INF
        for element in eligible:
            var rating: float = (
                weapon_affinity(element.item, RunData.get_player_character(0))
                + goals.item_bonus(element.item, 0)
            )
            rating += 10.0 if element.item.type == 1 else 0.0
            if element.item.weapon_id in ["weapon_smg", "weapon_slingshot", "weapon_shotgun"]:
                rating += 10.0
            if rating > best_score:
                best_score = rating
                chosen = element

    elif scene.filename.find("difficulty_selection") >= 0:
        var found: bool = false
        for element in eligible:
            if element.item.value == difficulty:
                chosen = element
                found = true
        if not found:
            if objective != null:
                blocked_objectives.append(objective.my_id)
            if campaign_box.pressed and next_objective():
                return
            stop_bot()
            menu.show()
            status.text = "Difficulty is locked for this character; complete its unlock requirements."
            return

    selected = true
    print("BOT_SELECT ", chosen.item.my_id)

    if scene.filename.find("character_selection") >= 0:
        scene._player_characters[0] = chosen.item
        scene._set_selected_element(0)
    else:
        scene._on_element_pressed(chosen, 0)


func create_menu(canvas: CanvasLayer) -> void:
    ui = load(bot_root().plus_file("ui.gd")).new()
    ui.build(self, canvas)
    if OS.get_environment("BROTATO_AUTOSTART") == "1":
        call_deferred("start_run")


func start_run() -> void:
    if campaign_box.pressed and objective_picker.selected == 0:
        next_objective()
        return

    if available_characters.empty():
        status.text = "No characters available; check Steam and your save."
        return

    character_id = available_characters[character_picker.selected].my_id
    paused_by_bot = false
    enabled = true
    ProgressData.settings.pause_on_focus_lost = false
    ProgressData.settings.limit_fps = false
    set_speed(speed_slider.value)

    difficulty = danger_picker.get_selected_id()
    objective = objective_picker.get_item_metadata(objective_picker.selected)

    if campaign_box.pressed and objective != null and not claim_goal(objective.my_id):
        next_objective()
        return

    if objective != null and objective.my_id == "chal_paws_n_claws":
        chain_target = objective
        for dependency in ["chal_bonk_dog", "chal_catling_gun", "chal_bot_o_mine", "chal_blazemander", "chal_lootworm"]:
            var c = ChallengeService.get_chal(Keys.generate_hash(dependency))
            if c != null and not goals.completed(c):
                objective = c
                break

    goals.configure(objective)

    if auto_character.pressed and objective != null:
        recommend_objective_character()

    if objective != null and objective.description == "CHAL_CHARACTER_DESC" and character_id != objective.my_id.replace("chal_", "character_"):
        blocked_objectives.append(objective.my_id)
        if campaign_box.pressed and next_objective():
            return
        stop_bot()
        menu.show()
        status.text = "Character is locked: complete its unlock requirement first."
        return

    if objective != null and objective.my_id.begins_with("chal_difficulty_"):
        difficulty = int(objective.value)

    if objective != null and objective.my_id == "chal_banned_items":
        difficulty = int(objective.value)

    prerequisite_run = false

    if objective != null and objective.description == "CHAL_CHARACTER_DESC":
        difficulty = 0

    if objective != null and objective.my_id == "chal_difficulty_6":
        prepare_nightmare()

    var difficulty_info = ProgressData.get_character_difficulty_info(Keys.generate_hash(character_id), 0)
    if difficulty > difficulty_info.max_selectable_difficulty:
        difficulty = difficulty_info.max_selectable_difficulty
        prerequisite_run = true
        status.text = "Win Danger %d to unlock the next difficulty." % difficulty

    danger_picker.selected = difficulty
    highest_wave = 0
    attempts += 1
    metrics.prepare(goals.id if goals.id != "" else "win_" + character_id)

    print("BOT_OBJECTIVE_START ", goals.id, " character=", character_id, " difficulty=", difficulty, " attempt=", attempts)

    enabled = true
    menu.hide()
    RunData.reset()
    get_tree().paused = false
    get_tree().change_scene(MenuData.character_selection_scene)


func stop_bot() -> void:
    release_goal()
    enabled = false

    if paused_by_bot:
        get_tree().paused = false
        paused_by_bot = false

    for id in actuators:
        var player = instance_from_id(id)
        if is_instance_valid(player):
            player._current_movement_behavior = original[id]

    speed_slider.value = 1.0
    set_speed(1.0)

    if not saved_runtime.empty():
        Engine.target_fps = saved_runtime.fps
        OS.vsync_enabled = saved_runtime.vsync
        Engine.iterations_per_second = saved_runtime.iterations
        ProgressData.settings.pause_on_focus_lost = saved_runtime.focus
        ProgressData.settings.limit_fps = saved_runtime.limit
        if workshop:
            ProgressData.save_settings()


func spawn_windows() -> void:
    if workshop:
        status.text = "Additional windows require the separate Linux launcher."
        return

    if available_characters.empty():
        return

    var root: String = OS.get_environment("BROTATO_BOT_ROOT")
    var args: Array = [
        root.plus_file("launch.py"),
        "--instances", str(int(instances_box.value)),
        "--character-id", available_characters[character_picker.selected].my_id,
        "--difficulty", str(danger_picker.get_selected_id()),
        "--speed", str(speed_slider.value),
        "--objective-id", "" if objective_picker.get_item_metadata(objective_picker.selected) == null else objective_picker.get_item_metadata(objective_picker.selected).my_id,
        "--autostart"
    ]

    if campaign_box.pressed:
        args.append("--campaign")

    var output: Array = []
    var code: int = OS.execute("python3", args, true, output, true)
    status.text = "Runs opened in additional windows." if code == 0 else "Could not open runs: check the log and the 4-window limit."
    for line in output:
        print(line)


func capture_menu() -> void:
    yield(get_tree(), "idle_frame")
    var picture: Image = get_viewport().get_texture().get_data()
    picture.flip_y()
    picture.save_png(OS.get_environment("BROTATO_SCREENSHOT"))
    print("BOT_SCREENSHOT_SAVED")


# ==============================================================================
# Campaign & Objective Progression
# ==============================================================================

func show_character_profile(index: int) -> void:
    if available_characters.empty():
        return

    var character = available_characters[index]
    var priorities: Array = []

    for tag in character.wanted_tags:
        if tag.begins_with("stat_"):
            priorities.append(tr(tag.to_upper()))

    profile_label.text = tr("BOT_PROFILE_DEFAULT")
    if not priorities.empty():
        profile_label.text += " " + (tr("BOT_PROFILE_BALANCED") % PoolStringArray(priorities).join(", "))


func recommend_objective_character() -> void:
    for preferred in goals.recommended_characters():
        for i in range(available_characters.size()):
            if available_characters[i].my_id == preferred:
                character_picker.selected = i
                character_id = preferred
                show_character_profile(i)
                return


func objective_selected(index: int) -> void:
    var target = objective_picker.get_item_metadata(index)
    objective_label.text = tr("BOT_WIN_RUN") if target == null else target.get_description_text()
    objective_label.hint_tooltip = objective_label.text

    # Temporary configuration preview without altering active run goals
    var live_goals = goals
    var live_character: String = character_id

    goals = load(bot_root().plus_file("objectives.gd")).new()
    goals.configure(target)

    if auto_character.pressed and target != null:
        recommend_objective_character()

    goals = live_goals
    character_id = live_character


func next_objective() -> bool:
    release_goal()
    refresh_characters()
    refresh_busy_objectives()

    var candidates: Array = []
    for i in range(1, objective_picker.get_item_count()):
        var c = objective_picker.get_item_metadata(i)
        if not goals.completed(c) and not (c.my_id in blocked_objectives) and not goal_busy(c.my_id) and c.my_id != "chal_paws_n_claws":
            candidates.append(i)

    if candidates.empty():
        stop_bot()
        menu.show()
        var pending_elsewhere: bool = false
        for i in range(1, objective_picker.get_item_count()):
            if not goals.completed(objective_picker.get_item_metadata(i)):
                pending_elsewhere = true

        if not blocked_objectives.empty():
            status.text = "Some objectives are blocked by unlock requirements."
        elif pending_elsewhere:
            status.text = "Other windows are pursuing the pending objectives."
        else:
            status.text = "All currently available objectives are complete."
        return false

    var chosen: int = candidates[0]
    var best: float = -INF

    for idx in candidates:
        var c = objective_picker.get_item_metadata(idx)
        var rating: float = 100.0

        if c.description == "CHAL_CHARACTER_DESC":
            rating = 20.0
        if c.my_id.begins_with("chal_difficulty_"):
            rating = 10.0 - c.value
        if c.my_id in ["chal_giant_slayer", "chal_fireworks", "chal_forest", "chal_reckless", "chal_jellyshield", "chal_medicine"]:
            rating = 40.0
        if c.my_id == "chal_hoarder":
            rating = 30.0

        if rating > best:
            best = rating
            chosen = idx

    objective_picker.selected = chosen
    objective_selected(chosen)
    start_run()
    return true


func find_objective(id: String) -> int:
    for i in range(1, objective_picker.get_item_count()):
        if objective_picker.get_item_metadata(i).my_id == id:
            return i
    return 0


func prepare_nightmare() -> void:
    var count: int = 0
    for info in ProgressData.difficulties_unlocked:
        for zone in info.zones_difficulty_info:
            if zone.max_difficulty_beaten.difficulty_value >= 5:
                count += 1

    if count >= 10:
        return

    for i in range(available_characters.size()):
        var info = ProgressData.get_character_difficulty_info(available_characters[i].my_id_hash, 0)
        if info.max_difficulty_beaten.difficulty_value < 5:
            character_picker.selected = i
            character_id = available_characters[i].my_id
            difficulty = min(5, info.max_selectable_difficulty)
            prerequisite_run = true
            objective_label.text = tr("BOT_NIGHTMARE_PROGRESS") % count
            print("BOT_OBJECTIVE_PREREQUISITE nightmare ", count, "/10 character=", character_id, " difficulty=", difficulty)
            return


# ==============================================================================
# Multi-Window Coordination (coordinate.py)
# ==============================================================================

func refresh_busy_objectives() -> void:
    busy_objectives = []
    if workshop:
        return

    var output: Array = []
    var code: int = OS.execute(
        "python3",
        [bot_root().plus_file("coordinate.py"), "list", "chal_list", str(OS.get_process_id())],
        true,
        output,
        true
    )

    if code != 0 or output.empty():
        return

    var parsed = JSON.parse(output[0])
    if parsed.error == OK and (parsed.result is Array):
        busy_objectives = parsed.result


func goal_busy(id: String) -> bool:
    return busy_objectives.has(id)


func claim_goal(id: String) -> bool:
    if workshop:
        claimed_id = id
        return true

    if claimed_id == id:
        return true

    release_goal()

    var output: Array = []
    var code: int = OS.execute(
        "python3",
        [bot_root().plus_file("coordinate.py"), "claim", id, str(OS.get_process_id())],
        true,
        output,
        true
    )

    if code != 0:
        return false

    claimed_id = id
    return true


func release_goal() -> void:
    if workshop:
        claimed_id = ""
        return

    if claimed_id == "":
        return

    var output: Array = []
    OS.execute(
        "python3",
        [bot_root().plus_file("coordinate.py"), "release", claimed_id, str(OS.get_process_id())],
        true,
        output,
        true
    )
    claimed_id = ""


# ==============================================================================
# Steam Unlocks & Character Refreshing
# ==============================================================================

func sync_steam_unlocks() -> void:
    if Platform.get_type() != PlatformType.STEAM:
        return

    var changed: bool = false
    for challenge in ChallengeService.challenges:
        if Platform.is_challenge_completed(challenge.my_id):
            var chal_hash = challenge.my_id_hash if challenge.my_id_hash != 0 else Keys.generate_hash(challenge.my_id)
            if not ChallengeService.is_challenge_completed(chal_hash):
                ChallengeService.complete_challenge(chal_hash, false)
                changed = true
            elif challenge.reward != null:
                if ChallengeService.unlock_reward(challenge):
                    changed = true

    if changed:
        ProgressData.save()
        print("BOT_STEAM_SYNC synced missing rewards from Steam achievements")


func refresh_characters() -> void:
    sync_steam_unlocks()
    var previous: String = character_id
    character_picker.clear()
    available_characters.clear()

    for character in ItemService.characters:
        if character.unlocked_by_default or ProgressData.characters_unlocked.has(character.my_id_hash):
            available_characters.append(character)
            character_picker.add_item(tr(character.name))
            if character.my_id == previous:
                character_picker.selected = available_characters.size() - 1

    var still_blocked: Array = []
    for id in blocked_objectives:
        var remains: bool = false
        if id.begins_with("chal_difficulty_"):
            remains = true
        elif id.begins_with("chal_"):
            remains = true
            for character in available_characters:
                if character.my_id == id.replace("chal_", "character_"):
                    remains = false
        if remains:
            still_blocked.append(id)

    blocked_objectives = still_blocked


# ==============================================================================
# Diagnostics Outlines & Validation
# ==============================================================================

func toggle_developer() -> void:
    developer.toggle()


func collision_outline(node: Node) -> Dictionary:
    if not is_instance_valid(node) or not (node is CollisionShape2D):
        return {}

    if node.shape is CircleShape2D:
        return {
            "kind": "circle",
            "position": node.global_position,
            "radius": node.shape.radius * abs(node.global_scale.x)
        }

    if node.shape is RectangleShape2D:
        var e: Vector2 = node.shape.extents
        var t: Transform2D = node.global_transform
        return {
            "kind": "rectangle",
            "points": PoolVector2Array([
                t * Vector2(-e.x, -e.y),
                t * Vector2(e.x, -e.y),
                t * Vector2(e.x, e.y),
                t * Vector2(-e.x, e.y),
                t * Vector2(-e.x, -e.y)
            ])
        }

    return {}


func projectile_outline(projectile: Projectile) -> Dictionary:
    if not is_instance_valid(projectile._hitbox):
        return {}

    for child in projectile._hitbox.get_children():
        if child is CollisionShape2D:
            return collision_outline(child)

    return {}


func export_characters() -> void:
    var result: Array = []
    for c in ItemService.characters:
        var effects: Array = []
        for e in c.effects:
            var obj: Dictionary = {
                "key": e.key,
                "value": e.value,
                "custom_key": e.custom_key
            }
            for prop in e.get_property_list():
                if prop.name in ["stats_modified", "stat_displayed", "custom_args"]:
                    obj[prop.name] = e.get(prop.name)
            effects.append(obj)

        result.append({
            "id": c.my_id,
            "name": tr(c.name),
            "effects": effects,
            "wanted_tags": c.wanted_tags,
            "banned_upgrades": c.banned_upgrades
        })

    var f = File.new()
    f.open(OS.get_environment("BROTATO_EXPORT_CHARACTERS"), File.WRITE)
    f.store_string(JSON.print(result, "  "))
    f.close()
    print("BOT_CHARACTERS_EXPORTED")


func export_challenges() -> void:
    var entries: Array = []
    for c in ChallengeService.challenges:
        entries.append({
            "id": c.my_id,
            "name": c.get_name_text(),
            "description": c.get_description_text(),
            "description_key": c.description,
            "stat": c.stat,
            "value": c.value,
            "args": c.additional_args,
            "completed": goals.completed(c)
        })

    var file = File.new()
    if file.open(bot_root().plus_file("challenge-catalog.json"), File.WRITE) == OK:
        file.store_string(JSON.print(entries, "  "))
        file.close()


func validate_profiles() -> void:
    var tested: int = 0
    for character in ItemService.characters:
        if not (character.my_id in [
            "character_mage", "character_engineer",
            "character_soldier", "character_ranger", "character_pacifist"
        ]):
            continue

        RunData.reset()
        RunData.add_character(character, 0)

        if character.my_id == "character_mage":
            assert(stat_weight("stat_melee_damage", 0) == 0.0)
            assert(stat_weight("stat_ranged_damage", 0) == 0.0)
            assert(stat_weight("stat_elemental_damage", 0) > 0.0)

        if character.my_id == "character_engineer":
            assert(stat_weight("stat_engineering", 0) > stat_weight("stat_percent_damage", 0))

        if character.my_id == "character_soldier":
            assert(not RunData.get_player_effect_bool(Keys.can_attack_while_moving_hash, 0))

        if character.my_id == "character_ranger":
            assert(is_equal_approx(RunData.get_stat_gain(Keys.stat_ranged_damage_hash, 0), 1.5))

        if character.my_id == "character_pacifist":
            assert(stat_weight("stat_percent_damage", 0) == 0.0)

        tested += 1
        print("BOT_PROFILE_PASS ", character.my_id)

    assert(tested == 5)

    RunData.reset()
    var event = InputEventKey.new()
    event.pressed = true
    event.scancode = KEY_F6

    var was_visible: bool = menu.visible
    _input(event)
    assert(menu.visible != was_visible)
    _input(event)
    assert(menu.visible == was_visible)

    event.scancode = KEY_F8
    enabled = true
    _input(event)
    assert(not enabled and get_tree().paused)
    _input(event)
    assert(enabled and not get_tree().paused)

    stop_bot()

    event.scancode = KEY_F7
    var dev_visible: bool = developer.panel.visible
    _input(event)
    assert(developer.panel.visible != dev_visible)
    _input(event)
    assert(developer.panel.visible == dev_visible)

    print("BOT_SHORTCUT_PASS F6 F7 F8")
    assert(AudioServer.is_bus_mute(0))

    speed_preset(30)
    assert(Engine.time_scale == 1.0 and Engine.iterations_per_second == 60)
    speed_preset(1)
    print("BOT_AUDIO_SPEED_PASS muted=true maximum=30")

    validate_objectives()
    print("BOT_VALIDATION_PASS profiles=", tested)


func validate_objectives() -> void:
    var original_goal = objective

    for id in [
        "chal_advanced_technology", "chal_magic_and_machinery", "chal_doc_moth",
        "chal_baited", "chal_recycling", "chal_forest", "chal_lootworm",
        "chal_fruit_basket", "chal_reckless", "chal_hourglass",
        "chal_experimentation", "chal_bourgeoisie", "chal_bonk_dog",
        "chal_catling_gun", "chal_bot_o_mine", "chal_blazemander"
    ]:
        var c = ChallengeService.get_chal(Keys.generate_hash(id))
        assert(c != null)
        goals.configure(c)
        assert(goals.kind(c) != "")

        if id == "chal_doc_moth":
            assert(goals.stat_bonus("stat_hp_regeneration") > 0.0 and goals.stat_bonus("stat_lifesteal") > 0.0)
        if id == "chal_forest":
            assert(goals.stat_bonus("trees") > 0.0)
        if id == "chal_lootworm":
            assert(goals.pickup_mode() == "leave_gold")
        if id == "chal_fruit_basket":
            assert(goals.pickup_mode() == "all_fruit")
        if id == "chal_reckless":
            assert(goals.pickup_mode() == "no_healing")

        if goals.scaling_goal() != "":
            var found: bool = false
            for weapon in ItemService.weapons:
                for entry in weapon.stats.scaling_stats:
                    var key: String = Keys.hash_to_string.get(entry[0], "") if entry[0] is int else str(entry[0])
                    if key == goals.scaling_goal():
                        found = true
            assert(found)

        print("BOT_OBJECTIVE_STRATEGY_PASS ", id)

    goals.configure(original_goal)
    print("BOT_OBJECTIVES_VALIDATION_PASS strategies=16")
