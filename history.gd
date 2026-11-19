extends Reference

# ==============================================================================
# BrotatoBot - Run History & Metrics Persistence
# ==============================================================================
# Tracks attempt counts, completions, wins, and deaths per objective in the
# native ModLoader/Workshop version without requiring Python or external runtimes.
# Each game process writes to its own JSON file in user:// to avoid file locking.

var enabled: bool = false
var directory: String = "user://brotato_bot_history"
var file_path: String = ""
var goals: Dictionary = {}
var current_id: String = ""
var pending: bool = false
var active: bool = false
var completed: bool = false


# ------------------------------------------------------------------------------
# Lifecycle & Session Initialization
# ------------------------------------------------------------------------------

func initialize(workshop: bool, testing: bool) -> void:
    enabled = workshop and not testing
    if not enabled:
        return

    var dir = Directory.new()
    if dir.make_dir_recursive(directory) != OK:
        enabled = false
        return

    file_path = directory.plus_file("%d-%d.json" % [OS.get_unix_time(), OS.get_process_id()])


func prepare(id: String) -> void:
    current_id = id
    pending = true
    active = false
    completed = false


func enter_wave() -> void:
    if not pending:
        return

    pending = false
    active = true

    if not goals.has(current_id):
        goals[current_id] = {
            "id": current_id,
            "attempts": 0,
            "failed": 0,
            "wins": 0,
            "completion_attempts": []
        }

    goals[current_id].attempts += 1
    save()


func fail() -> void:
    if not active:
        return

    goals[current_id].failed += 1
    active = false
    save()


func win() -> void:
    if not active:
        return

    goals[current_id].wins += 1
    active = false
    save()


func complete() -> void:
    if pending or completed or not goals.has(current_id):
        return

    completed = true
    active = false
    goals[current_id].completion_attempts.append(goals[current_id].attempts)
    save()


# ------------------------------------------------------------------------------
# File I/O & Aggregation
# ------------------------------------------------------------------------------

func save() -> void:
    if not enabled or file_path == "":
        return

    var file = File.new()
    if file.open(file_path + ".tmp", File.WRITE) != OK:
        return

    file.store_string(JSON.print({
        "version": 1,
        "goals": goals
    }))
    file.close()

    var dir = Directory.new()
    dir.rename(file_path + ".tmp", file_path)


func rows() -> Array:
    var combined: Dictionary = {}
    var dir = Directory.new()

    if dir.open(directory) != OK:
        return []

    dir.list_dir_begin(true, true)
    var names: Array = []
    var file_name: String = dir.get_next()

    while file_name != "":
        if file_name.ends_with(".json") and not dir.current_is_dir():
            names.append(file_name)
        file_name = dir.get_next()

    dir.list_dir_end()
    names.sort()

    for entry in names:
        var file = File.new()
        if file.open(directory.plus_file(entry), File.READ) != OK:
            continue

        var parsed = JSON.parse(file.get_as_text())
        file.close()

        if parsed.error != OK or not (parsed.result is Dictionary) or parsed.result.get("version", 0) != 1:
            continue

        for id in parsed.result.get("goals", {}):
            var row = parsed.result.goals[id]
            if not (row is Dictionary) or not row.has("attempts") or not row.has("completion_attempts"):
                continue

            if not combined.has(id):
                combined[id] = {
                    "id": id,
                    "attempts": 0,
                    "failed": 0,
                    "wins": 0,
                    "completion_attempts": []
                }

            var total = combined[id]
            for attempt in row.completion_attempts:
                total.completion_attempts.append(total.attempts + attempt)

            total.attempts += row.attempts
            total.failed += row.get("failed", 0)
            total.wins += row.get("wins", 0)

    return combined.values()
