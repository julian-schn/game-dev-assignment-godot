extends Node2D

export var segment_width := 64
export var ground_y := 420
export var ground_thickness := 80

export var segments_ahead := 60          # how many segments to keep generated in front
export var segments_behind := 30         # how many segments to keep behind
export var hole_chance := 0.12           # probability to start a hole
export var hole_min := 2
export var hole_max := 6

export var death_y := 900                # if player falls below this, reset

onready var player := get_node("../Player")

var next_segment_index := 0
var hole_remaining := 0

# Keep ground pieces so we can delete old ones
var pieces := {}  # index -> Node

func _ready():
	randomize()
	# Start with some ground under player
	var start_index = int(floor(player.position.x / segment_width)) - 5
	next_segment_index = max(0, start_index)
	_ensure_generated()

func _process(_delta):
	_ensure_generated()
	_cleanup_old()
	_check_death()

func _ensure_generated():
	var player_index = int(floor(player.position.x / segment_width))
	var target_index = player_index + segments_ahead

	while next_segment_index <= target_index:
		_generate_segment(next_segment_index)
		next_segment_index += 1

func _generate_segment(i):
	# Are we currently in a hole?
	if hole_remaining > 0:
		hole_remaining -= 1
		return

	# Randomly start a hole sometimes (but not too early)
	if i > 10 and randf() < hole_chance:
		hole_remaining = randi() % (hole_max - hole_min + 1) + hole_min
		return

	# Create one ground piece (StaticBody2D with rectangle collision)
	var body = StaticBody2D.new()
	body.name = "Ground_%d" % i
	body.position = Vector2(i * segment_width, ground_y)

	var shape = CollisionShape2D.new()
	var rect = RectangleShape2D.new()
	rect.extents = Vector2(segment_width * 0.5, ground_thickness * 0.5)
	shape.shape = rect
	shape.position = Vector2(segment_width * 0.5, ground_thickness * 0.5)  # align top-left nicely

	body.add_child(shape)

	# Optional: visible block using ColorRect-ish approach (cheap debug)
	# For Node2D, easiest is a Sprite with a 1x1 texture… but we’ll skip visuals for now.
	# You can still SEE collisions in Debug → Visible Collision Shapes.

	add_child(body)
	pieces[i] = body

func _cleanup_old():
	var player_index = int(floor(player.position.x / segment_width))
	var min_keep = player_index - segments_behind

	var to_remove := []
	for i in pieces.keys():
		if i < min_keep:
			to_remove.append(i)

	for i in to_remove:
		if is_instance_valid(pieces[i]):
			pieces[i].queue_free()
		pieces.erase(i)

func _check_death():
	if player.position.y > death_y:
		get_tree().reload_current_scene()
