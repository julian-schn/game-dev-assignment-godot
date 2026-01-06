extends Node2D

export var segment_width := 64
export var ground_y := 420
export var ground_thickness := 80

export var segments_ahead := 60          # how many segments to keep generated in front
export var segments_behind := 30         # how many segments to keep behind
export var hole_chance := 0.12           # probability to start a hole
export var hole_min := 2                 # minimum hole size in segments

export var death_y := 900                # if player falls below this, respawn

# Speed progression
export var base_speed := 240.0           # initial speed
export var speed_increase_rate := 8.0    # speed increase per second (faster ramp!)
export var max_speed := 800.0            # cap the speed

# Respawn settings
export var respawn_countdown := 3.0      # countdown duration in seconds

# Floating platforms
export var platform_chance := 0.04       # chance to spawn a floating platform
export var platform_min_height := 100    # minimum height above ground
export var platform_max_height := 200    # maximum height above ground
export var platform_width := 3           # platform width in segments

onready var player := $Player
onready var camera := $Camera2D
onready var countdown_label := $CanvasLayer/CountdownLabel
onready var speed_label := $CanvasLayer/SpeedLabel
onready var score_label := $CanvasLayer/ScoreLabel

var next_segment_index := 0
var hole_remaining := 0
var platform_remaining := 0  # track platform generation

# Keep ground pieces so we can delete old ones
var pieces := {}  # index -> Node
var platforms := {}  # index -> Node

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

# Physics constants (must match Player.gd)
const JUMP_SPEED := 520.0
const GRAVITY := 1400.0
const FALL_GRAVITY_MULT := 1.5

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

func _calculate_max_hole_size() -> int:
	# Calculate max jumpable distance based on current speed
	# Jump arc: time_up = jump_speed / gravity
	# During ascent, gravity is normal; during descent, it's multiplied
	# Simplified calculation: total air time with some safety margin
	var time_up = JUMP_SPEED / GRAVITY
	var time_down = JUMP_SPEED / (GRAVITY * FALL_GRAVITY_MULT)
	var total_air_time = time_up + time_down
	
	# Distance = speed * time, with 80% safety margin so player can clear it
	var max_jump_distance = current_speed * total_air_time * 0.8
	var max_segments = int(max_jump_distance / segment_width)
	
	# Ensure at least 2 segments minimum
	return int(max(hole_min, max_segments))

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
		# Calculate max hole size based on current speed
		var max_hole = _calculate_max_hole_size()
		hole_remaining = randi() % (max_hole - hole_min + 1) + hole_min
		return

	# Create ground piece
	_create_ground_piece(i)
	
	# Maybe spawn a floating platform
	if i > 15 and platform_remaining <= 0 and randf() < platform_chance:
		_create_floating_platform(i)
		platform_remaining = platform_width + 5  # Space before next platform
	elif platform_remaining > 0:
		platform_remaining -= 1

func _create_ground_piece(i):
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

func _create_floating_platform(start_i):
	# Random height above ground
	var height_offset = rand_range(platform_min_height, platform_max_height)
	var platform_y = ground_y - height_offset
	
	# Create a multi-segment platform
	for j in range(platform_width):
		var idx = start_i + j
		var body = StaticBody2D.new()
		body.name = "Platform_%d" % idx
		body.position = Vector2(idx * segment_width, platform_y)
		
		var shape = CollisionShape2D.new()
		var rect = RectangleShape2D.new()
		rect.extents = Vector2(segment_width * 0.5, 8)  # Thinner collision
		shape.shape = rect
		shape.position = Vector2(segment_width * 0.5, 8)
		shape.one_way_collision = true  # One-way platform!
		
		body.add_child(shape)
		
		# Visible platform (brown/wooden color)
		var visual = ColorRect.new()
		visual.rect_size = Vector2(segment_width, 24)
		if j == 0:
			visual.color = Color(0.45, 0.3, 0.15)  # Left edge darker
		elif j == platform_width - 1:
			visual.color = Color(0.45, 0.3, 0.15)  # Right edge darker
		else:
			visual.color = Color(0.55, 0.35, 0.2)  # Middle lighter
		
		body.add_child(visual)
		
		add_child(body)
		platforms[idx] = body

func _cleanup_old():
	var player_index = int(floor(player.position.x / segment_width))
	var min_keep = player_index - segments_behind

	# Cleanup ground pieces
	var to_remove := []
	for i in pieces.keys():
		if i < min_keep:
			to_remove.append(i)

	for i in to_remove:
		if is_instance_valid(pieces[i]):
			pieces[i].queue_free()
		pieces.erase(i)
	
	# Cleanup platforms
	to_remove.clear()
	for i in platforms.keys():
		if i < min_keep:
			to_remove.append(i)
	
	for i in to_remove:
		if is_instance_valid(platforms[i]):
			platforms[i].queue_free()
		platforms.erase(i)

func _check_death():
	if player.position.y > death_y:
		_trigger_death()
