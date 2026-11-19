extends Reference
# Work entirely in simulated seconds; render frequency does not change decisions.
var capture_candidates = false
var candidates = []
var chosen_score = 0.0
func choose(origin, speed, goal, bounds_min, bounds_max, threats, previous, hp_ratio, attacks_while_moving, weapon_range, melee):
 candidates.clear()
 var best = Vector2.ZERO
 var best_score = -INF
 var horizon = 0.32
 for i in range(25):
  var direction = Vector2.ZERO if i == 24 else Vector2.RIGHT.rotated(float(i) * TAU / 24.0)
  var movement = direction * speed
  var future = origin + movement * horizon
  var score = (origin.distance_to(goal) - future.distance_to(goal)) * (0.20 if hp_ratio < 0.35 else 0.35)
  var nearest = INF
  for threat in threats:
   var relative = threat.position - origin
   var relative_velocity = threat.velocity - movement
   var nearest_time = clamp(-relative.dot(relative_velocity) / max(1.0, relative_velocity.length_squared()), 0.0, horizon)
   var clearance = (relative + relative_velocity * nearest_time).length() - threat.radius
   var terminal = (relative + relative_velocity * horizon).length() - threat.radius
   var severity = threat.severity * (1.6 if hp_ratio < 0.4 else 1.0)
   score -= pow(max(0.0, 34.0 - clearance), 2.0) * severity * 1.2
   score -= pow(max(0.0, 80.0 - terminal), 2.0) * severity * 0.035
   score += clamp(terminal - relative.length(), -60.0, 60.0) * severity * 0.05
   if not threat.projectile: nearest = min(nearest, terminal + threat.radius)
  var margin = min(min(future.x - bounds_min.x, bounds_max.x - future.x), min(future.y - bounds_min.y, bounds_max.y - future.y))
  if margin < 90: score -= pow(max(0.0, 90.0 - margin), 2.0) * 0.10
  score += direction.dot(previous) * 4.0
  if not attacks_while_moving and direction == Vector2.ZERO and nearest < weapon_range:
   score += 90.0
  elif melee and nearest < weapon_range and nearest > 50:
   score += 15.0
  if capture_candidates: candidates.append({"future":future,"score":score,"direction":direction})
  if score > best_score:
   best_score = score
   best = direction
 chosen_score = best_score
 return best
