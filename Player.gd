extends KinematicBody2D

export var run_speed := 240.0

export var jump_speed := 520.0
export var gravity := 1400.0

# Extra gravity when falling (snappier jump)
export var fall_gravity_multiplier := 1.5

# Glide: when holding jump while falling, gravity is reduced and fall speed capped
export var glide_gravity_multiplier := 0.35
export var glide_max_fall_speed := 180.0

# Double jump
export var max_jumps := 2
var jumps_remaining := 2

# Optional: short "coyote time" (jump shortly after leaving ground)
export var coyote_time := 0.10
var coyote_timer := 0.0

var velocity := Vector2.ZERO

func _physics_process(delta):
	# Auto-run (speed is controlled by World.gd for progression)
	velocity.x = run_speed

	# Reset jumps when on floor
	if is_on_floor():
		jumps_remaining = max_jumps
		coyote_timer = coyote_time
	else:
		coyote_timer = max(0.0, coyote_timer - delta)

	# Jump pressed
	if Input.is_action_just_pressed("jump"):
		# First jump (from ground or coyote time)
		if is_on_floor() or coyote_timer > 0.0:
			velocity.y = -jump_speed
			coyote_timer = 0.0
			jumps_remaining = max_jumps - 1
		# Double jump (in air with jumps remaining)
		elif jumps_remaining > 0:
			velocity.y = -jump_speed
			jumps_remaining -= 1

	var is_falling := velocity.y > 0.0
	var holding_jump := Input.is_action_pressed("jump")

	# Gravity
	var g := gravity
	if is_falling:
		g *= fall_gravity_multiplier

		# Glide only when falling and holding jump
		if holding_jump:
			g = gravity * glide_gravity_multiplier
			velocity.y = min(velocity.y, glide_max_fall_speed)

	velocity.y += g * delta

	velocity = move_and_slide(velocity, Vector2.UP)
