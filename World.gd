extends Node2D

export var segment_width := 64
export var ground_y := 420
export var ground_thickness := 80

export var segments_ahead := 60          # how many segments to keep generated in front
export var segments_behind := 30         # how many segments to keep behind
export var hole_chance := 0.12           # probability to start a hole
export var hole_min := 2
export var hole_max := 6

export var death_y := 900                # if player falls below this, respawn

# Speed progression
export var base_speed := 240.0           # initial speed
export var speed_increase_rate := 2.0    # speed increase per second
export var max_speed := 800.0            # cap the speed

# Respawn settings
export var respawn_countdown := 3.0      # countdown duration in seconds

onready var player := $Player
onready var camera := $Camera2D
onready var countdown_label := $CanvasLayer/CountdownLabel
onready var speed_label := $CanvasLayer/SpeedLabel
onready var score_label := $CanvasLayer/ScoreLabel

var next_segment_index := 0
var hole_remaining := 0

# Keep ground pieces so we can delete old ones
var pieces := {}  # index -> Node

# Speed & game state
var current_speed := 240.0
var game_time := 0.0
var is_dead := false
var countdown_remaining := 0.0

# Score tracking
var current_score := 0
var best_score := 0
var last_score_x := 0.0

# Store spawn position for respawn
var spawn_x := 0.0
var spawn_y := 300.0

func _ready():
	randomize()
	# Store initial spawn position
	spawn_x = player.position.x
	spawn_y = player.position.y
	current_speed = base_speed
	
	# Start with some ground under player
	var start_index = int(floor(player.position.x / segment_width)) - 5
	next_segment_index = max(0, start_index)
	_ensure_generated()
	
	# Initialize countdown label
	if countdown_label:
		countdown_label.visible = false

func _process(delta):
	if is_dead:
		_handle_death_countdown(delta)
		return
	
	# Increase speed over time
	game_time += delta
	current_speed = min(base_speed + (game_time * speed_increase_rate), max_speed)
	player.run_speed = current_speed
	
	# Update speed display
	if speed_label:
		speed_label.text = "Speed: %d" % int(current_speed)
	
	# Update score based on distance
	current_score = int(player.position.x / 10)
	if score_label:
		score_label.text = "Score: %d\nBest: %d" % [current_score, best_score]
	
	_ensure_generated()
	_cleanup_old()
	_check_death()
	
	# Update camera to follow player
	if camera:
		camera.position.x = player.position.x

func _handle_death_countdown(delta):
	# Check for skip (jump pressed)
	if Input.is_action_just_pressed("jump"):
		_respawn()
		return
	
	countdown_remaining -= delta
	
	# Update countdown display
	if countdown_label:
		var display_num = int(ceil(countdown_remaining))
		if display_num <= 0:
			countdown_label.text = "GO!"
		else:
			countdown_label.text = str(display_num)
	
	if countdown_remaining <= -0.5:  # Show "GO!" briefly before respawn
		_respawn()

func _trigger_death():
	is_dead = true
	countdown_remaining = respawn_countdown
	
	# Update best score
	if current_score > best_score:
		best_score = current_score
	
	# Freeze the player
	player.set_physics_process(false)
	
	# Show countdown label
	if countdown_label:
		countdown_label.visible = true
		countdown_label.text = str(int(ceil(countdown_remaining)))

func _respawn():
	is_dead = false
	
	# Hide countdown
	if countdown_label:
		countdown_label.visible = false
	
	# Reset player position - place at current camera view offset
	player.position.x = camera.position.x
	player.position.y = spawn_y
	player.velocity = Vector2.ZERO
	
	# Re-enable player physics
	player.set_physics_process(true)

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
	shape.position = Vector2(segment_width * 0.5, ground_thickness * 0.5)

	body.add_child(shape)

	# Add visible ground tile
	var visual = ColorRect.new()
	visual.rect_size = Vector2(segment_width, ground_thickness)
	# Alternate colors for visual variety
	if i % 2 == 0:
		visual.color = Color(0.2, 0.5, 0.2)  # Dark green
	else:
		visual.color = Color(0.25, 0.55, 0.25)  # Slightly lighter green

	body.add_child(visual)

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
		_trigger_death()
