class_name Player extends CharacterBody2D

@export_category("Required Child Nodes:")
@export var sprite: AnimatedSprite2D

@export_category("Player Movement Variables")
@export var move_speed: float = 200
@export var gravity: float = 9.8
## The factor by which gravity is multiplied when falling. Higher number means fall faster, 1 for no change.
@export var descending_gravity_factor: float = 1.3
## The fastest your character will fall.
@export var terminal_velocity: float = 400

@export_category("Jump Settings")
@export var max_jumps: int = 1
## The power added for each jump.
@export var jump_force: float = 350
## When jump is released, divide velocity by this number. Begger number = smaller short hop.
@export var short_hop_divisor: float = 3.0
## The time a jump input will be recognized before landing.
@export var jump_buffer_time: float = 0.2
## The time a jump input will be recognized after walking off a ledge.
@export var coyote_time: float = 0.2
## Maximum number of dashes in the air (dashes are reset on the ground).
@export_category("Dash Settings")
@export var max_dashes: int = 1
## Length (seconds) of the dash.
@export var dash_duration: float = 0.2
## Speed character will move while dashing.
@export var dash_speed: float = 600

#INFO Important: Godot's built-in is_on_wall() is buggy and does not detect walls correctly.
#INFO Instead, I prefer to manually detect walls using raycasts. It is more accurate and allows for
#INFO better state handling. If you're going to use walljumps, I recommend this approach.
@export_category("Wall Jump Settings")
## Use a raycast in each direction that extends 1 pixel to the left of player's hitbox and only masks walls.
@export var left_ray_cast: RayCast2D
## Use a raycast in each direction that extends 1 pixel to the right of player's hitbox and only masks walls.
@export var right_ray_cast: RayCast2D
## If true, character can jump off of walls.
@export var wall_jump_enabled: bool = false
## The angle character will jump away from the wall. 0.0 is orthogonally away, 90.0 is directly up.
@export_range(0.0, 90) var wall_kick_angle: float = 60.0
## If true, character will 'stick' to the walls and not slide down at all
@export var wall_cling_enabled: bool = false
## If true, character will ONLY stick to walls while holding the direction key toward the wall.
@export var hold_direction_to_cling: bool = false
## The speed at which character will slide when on the wall. 1.0 is regular gravity, smaller number is slower sliding.
@export_range(0.0, 1.0) var wall_slide_gravity_factor: float = 1.0

enum PlayerState {IDLE, RUN, JUMP, COYOTETIME, FALL, DASH}

const NO_STATE := -1
var state: PlayerState
var previous_state: PlayerState
var next_state: int = NO_STATE

var jump_count: int = 0
var dash_count: int = 0
var applied_gravity: float
var jump_was_pressed := false
var is_left_hold := false
var is_right_hold := false
var facing_direction: int

#INFO Animation checks:
# Safe to remove this if you are sure your animations exist.
var animation_names: PackedStringArray

#INFO Various Timers:
var coyote_timer: Timer
var dash_timer: Timer

# Debug: Add a RichTextLabel object to your Player scene and assign it here:
# @onready var state_text := $RichTextLabel
# Then also un-comment line 137 to updated its text when the state changes.

func _ready() -> void:
	if (wall_jump_enabled or wall_cling_enabled) and not(left_ray_cast or right_ray_cast):
		push_error("You do not have any RayCast2D objects selected, wall detection may be impacted.")

	state = PlayerState.IDLE
	previous_state = PlayerState.IDLE
	next_state = NO_STATE

	facing_direction = 1

	coyote_timer = Timer.new()
	coyote_timer.wait_time = coyote_time
	coyote_timer.one_shot = true
	add_child(coyote_timer)

	dash_timer = Timer.new()
	dash_timer.wait_time = dash_duration
	dash_timer.one_shot = true
	add_child(dash_timer)

	# If you do not have the specified animations, they just won't play.
	# It is safe to remove this line if you are sure your animations exist.
	animation_names = sprite.sprite_frames.get_animation_names()

func _physics_process(_delta: float) -> void:
	next_state = NO_STATE
	handle_state()
	move_and_slide()

	if next_state != NO_STATE:
		set_state(next_state)

#region State Machine
func handle_state() -> void:
	match state:
		PlayerState.IDLE:
			handle_idle()
		PlayerState.RUN:
			handle_run()
		PlayerState.JUMP:
			handle_jump()
		PlayerState.COYOTETIME:
			handle_coyote_time()
		PlayerState.FALL:
			handle_fall()
		PlayerState.DASH:
			handle_dash()
		_:
			handle_idle()

func request_state(newState: PlayerState):
	if next_state != NO_STATE:
		return
	next_state = newState

func set_state(newState: PlayerState):
	if newState != state:
		previous_state = state
		state = newState

		# Debug: display the text when the state changes.
		# state_text.text = PlayerState.keys()[state]
		# can use print_debug instead if you prefer:
		# print_debug(PlayerState.keys()[state])

		#Exit state functions
		match previous_state:
			PlayerState.COYOTETIME:
				if !coyote_timer.is_stopped():
					coyote_timer.stop()
			PlayerState.DASH:
				if !dash_timer.is_stopped():
					dash_timer.stop()

		#Enter state functions
		match state:
			PlayerState.IDLE:
				set_anim("Idle")
			PlayerState.RUN:
				set_anim("Run")
			PlayerState.FALL:
				set_anim("Fall")
			PlayerState.COYOTETIME:
				if coyote_timer.is_stopped():
					coyote_timer.start()
				set_anim("Fall")
			PlayerState.DASH:
				if dash_timer.is_stopped():
					dash_timer.start()
				set_anim("Dash")
			PlayerState.JUMP:
				set_anim("Jump")
#endregion

#region State Handlers
func handle_idle():
	reset_jumps()
	reset_dashes()
	if !is_on_floor():
		request_state(PlayerState.FALL)
		return
	handle_left_right_input()
	handle_jump_input()
	handle_dash_input()
	handle_up_and_down_input()
	handle_gravity()
	if state == PlayerState.IDLE and velocity.x != 0:
		request_state(PlayerState.RUN)

func handle_run():
	reset_jumps()
	reset_dashes()
	handle_left_right_input()
	handle_up_and_down_input()
	handle_jump_input()
	handle_dash_input()
	handle_gravity()
	if !is_on_floor():
		request_state(PlayerState.COYOTETIME)
		return
	if velocity.x == 0:
		request_state(PlayerState.IDLE)

func handle_jump():
	handle_left_right_input()
	handle_dash_input()
	handle_gravity()
	if state != PlayerState.JUMP:
		return
	if velocity.y >= 0:
		request_state(PlayerState.FALL)

func handle_coyote_time():
	if coyote_timer.is_stopped():
		if jump_count == max_jumps:
			jump_count += -1
		request_state(PlayerState.FALL)
		return
	if is_on_floor():
		request_state(PlayerState.IDLE)
		return
	handle_left_right_input()
	handle_jump_input()
	handle_dash_input()
	handle_gravity()

func handle_fall():
	if is_on_floor():
		request_state(PlayerState.IDLE)
		return
	handle_left_right_input()
	handle_jump_input()
	handle_dash_input()
	handle_gravity()

func handle_dash():
	if !dash_timer.is_stopped():
		velocity.x = dash_speed * facing_direction
		velocity.y = 0
	else:
		if !is_on_floor():
			request_state(PlayerState.FALL)
		else:
			request_state(PlayerState.IDLE)
#endregion

#region Inputs
func handle_left_right_input():
	is_left_hold = Input.is_action_pressed("Left")
	is_right_hold = Input.is_action_pressed("Right")

	if (is_right_hold and is_left_hold) or (!is_right_hold && !is_left_hold):
		velocity.x = 0
		return
	elif is_left_hold:
		facing_direction = -1
	elif is_right_hold:
		facing_direction = 1

	velocity.x = move_speed * facing_direction

	sprite.scale.x = facing_direction

	is_left_hold = false
	is_right_hold = false

func handle_up_and_down_input():
	pass

func handle_jump_input():
	if Input.is_action_just_pressed("Jump"):
		if jump_count <= 0:
			jump_was_pressed = true
			bufferJump()
		else:
			jump()

func handle_dash_input():
	if Input.is_action_just_pressed("Dash") and dash_count > 0:
		request_state(PlayerState.DASH)
		dash_count += -1
#endregion

#region Jump Methods
func bufferJump():
	await get_tree().create_timer(jump_buffer_time).timeout
	jump_was_pressed = false

func jump():
	if jump_count > 0:
		velocity.y = -jump_force
		jump_count += -1
		jump_was_pressed = false
		request_state(PlayerState.JUMP)

func reset_jumps():
	jump_count = max_jumps
	if jump_was_pressed:
		jump()
#endregion

#region Dash Methods
func reset_dashes():
	dash_count = max_dashes
#endregion

#region Gravity
func handle_gravity() -> void:
	if state != PlayerState.DASH:
		if velocity.y > 0:
			applied_gravity = gravity * descending_gravity_factor
		else:
			applied_gravity = gravity

		if velocity.y < terminal_velocity:
			velocity.y += applied_gravity
		elif velocity.y > terminal_velocity:
			velocity.y = terminal_velocity

		if (Input.is_action_just_released("Jump") or !Input.is_action_pressed("Jump")) and velocity.y < 0:
			velocity.y = velocity.y / short_hop_divisor
#endregion

#region Animation
func set_anim(animation: String):
	# If the animation does not exist, it just won't play.
	if not animation_names.has(animation):
		return
	sprite.play(animation)
#endregion
