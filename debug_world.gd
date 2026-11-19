extends Node2D
var snapshot = {}
func _draw():
 if snapshot.empty(): return
 var origin = snapshot.origin
 draw_rect(Rect2(snapshot.bounds_min, snapshot.bounds_max - snapshot.bounds_min), Color(0.6,0.7,1,0.7), false, 2.0)
 draw_circle(origin, 14, Color(0.2,1,0.9,0.25))
 draw_line(origin, snapshot.goal, Color(0.2,0.7,1,0.8), 2.0)
 draw_circle(snapshot.goal, 8, Color(0.2,0.7,1,0.8))
 for i in range(min(160,snapshot.threats.size())):
  var threat=snapshot.threats[i]
  var color = Color(1,0.65,0.2,0.7) if threat.projectile else Color(1,0.3,0.35,0.7)
  var radius = threat.get("collision_radius", max(1.0,threat.radius-14.0))
  var collision=threat.get("collision",{})
  if collision.get("kind", "")=="rectangle": draw_polyline(collision.points,color,1.5)
  elif collision.get("kind", "")=="circle": draw_arc(collision.position,collision.radius,0,TAU,24,color,1.5)
  else: draw_arc(threat.position, radius, 0, TAU, 24, color, 1.5)
  draw_arc(threat.position, threat.radius+34.0, 0, TAU, 24, Color(color.r,color.g,color.b,0.16), 1.0)
  draw_line(threat.position, threat.position+threat.velocity*0.32, color, 1.0)
 for candidate in snapshot.candidates:
  draw_line(origin,candidate.future,Color(0.7,0.8,1,0.2),1.0)
 draw_line(origin,snapshot.future,Color(0.2,1,0.65,1),4.0)
 draw_circle(snapshot.future,6,Color(0.2,1,0.65,1))
 for threat in snapshot.threats:
  var relative = threat.position-origin
  var velocity = threat.velocity-snapshot.direction*snapshot.speed
  var t = clamp(-relative.dot(velocity)/max(1.0,velocity.length_squared()),0.0,0.32)
  if (relative+velocity*t).length()-threat.radius < 80:
   draw_line(origin+snapshot.direction*snapshot.speed*t,threat.position+threat.velocity*t,Color(1,0.2,0.4,0.75),2.0)
