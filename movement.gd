extends MovementBehavior

# ==============================================================================
# BrotatoBot - Movement Actuator & Vector Motion Planner
# ==============================================================================
# Injects directional movement into the player character while calculating
# 360-degree predictive trajectory candidates to avoid enemies, projectiles,
# and arena boundaries while seeking materials and consumables.

var direction: Vector2 = Vector2.ZERO
var capture_candidates: bool = false
var candidates: Array = []
var chosen_score: float = 0.0


# ------------------------------------------------------------------------------
# MovementBehavior Overrides
# ------------------------------------------------------------------------------

func get_movement() -> Vector2:
    return direction


func get_target_position():
    return null


# ------------------------------------------------------------------------------
# Trajectory Planning & Threat Evaluation
# ------------------------------------------------------------------------------

# Evaluates 24 radial movement directions plus stationary position over a
# simulated future horizon (0.32s) to find the safest and most efficient path.
func choose(
    origin: Vector2,
    speed: float,
    goal: Vector2,
    bounds_min: Vector2,
    bounds_max: Vector2,
    threats: Array,
    previous: Vector2,
    hp_ratio: float,
    attacks_while_moving: bool,
    weapon_range: float,
    melee: bool
) -> Vector2:
    candidates.clear()

    var best: Vector2 = Vector2.ZERO
    var best_score: float = -INF
    var horizon: float = 0.32

    for i in range(25):
        var dir: Vector2 = Vector2.ZERO if i == 24 else Vector2.RIGHT.rotated(float(i) * TAU / 24.0)
        var movement: Vector2 = dir * speed
        var future: Vector2 = origin + movement * horizon

        # Primary incentive: move closer to the designated target/pickup
        var goal_weight: float = 0.20 if hp_ratio < 0.35 else 0.35
        var score: float = (origin.distance_to(goal) - future.distance_to(goal)) * goal_weight
        var nearest: float = INF

        # Evaluate collision clearances against all nearby threats
        for threat in threats:
            var relative: Vector2 = threat.position - origin
            var relative_velocity: Vector2 = threat.velocity - movement
            var nearest_time: float = clamp(
                -relative.dot(relative_velocity) / max(1.0, relative_velocity.length_squared()),
                0.0,
                horizon
            )
            var clearance: float = (relative + relative_velocity * nearest_time).length() - threat.radius
            var terminal: float = (relative + relative_velocity * horizon).length() - threat.radius
            var severity: float = threat.severity * (1.6 if hp_ratio < 0.4 else 1.0)

            # Heavy penalty for entering threat hitboxes
            score -= pow(max(0.0, 34.0 - clearance), 2.0) * severity * 1.2
            score -= pow(max(0.0, 80.0 - terminal), 2.0) * severity * 0.035
            score += clamp(terminal - relative.length(), -60.0, 60.0) * severity * 0.05

            if not threat.projectile:
                nearest = min(nearest, terminal + threat.radius)

        # Arena boundary avoidance
        var margin: float = min(
            min(future.x - bounds_min.x, bounds_max.x - future.x),
            min(future.y - bounds_min.y, bounds_max.y - future.y)
        )
        if margin < 90.0:
            score -= pow(max(0.0, 90.0 - margin), 2.0) * 0.10

        # Inertia bonus to avoid jittery direction changes
        score += dir.dot(previous) * 4.0

        # Character attack behavior adjustments (e.g. Soldier standing still to fire)
        if not attacks_while_moving and dir == Vector2.ZERO and nearest < weapon_range:
            score += 90.0
        elif melee and nearest < weapon_range and nearest > 50.0:
            score += 15.0

        # Optional candidate logging for developer visualization overlay
        if capture_candidates:
            candidates.append({
                "future": future,
                "score": score,
                "direction": dir
            })

        if score > best_score:
            best_score = score
            best = dir

    chosen_score = best_score
    return best
