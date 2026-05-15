extends CharacterBody3D

# Sensitivity slider
@export_group("Camera")
@export_range(0.0, 1.0) var mouse_sensitivity := 0.25;

@export_group("Ground Movement")
@export var ground_speed := 8.0
@export var ground_acceleration := 20.0
@export var rotation_speed := 12.0
@export var jump_impulse := 12.0

@export_group("Flight Movement")
@export var flight_burst_force := 20.0
@export var fly_friction := 0.99
@export var fly_burst_interval := 1.2
@export var flight_turn_speed := 2.0

# var to store mouse motion (default empty)
var _camera_input_direction := Vector2.ZERO
# var to store last movement direction for model rotation
# bug: this assumes the orientation we are placing the player in to be 0 degrees
var _last_movement_direction := Vector3.BACK 
#gravity
var _gravity := -30.0
# flying boolean
var is_flying = false
# flight cooldown timer
var _fly_burst_timer := 0.0
# store flight angle
var _flight_theta := 0.0

# unique node variables
@onready var _camera_pivot: Node3D = %CameraPivot
@onready var _camera: Camera3D = %Camera3D
@onready var _skin: SophiaSkin = %SophiaSkin
@onready var _debug_label: Label = %DebugLabel

# code to define whether the mouse is captured in-game or free
func _input(event: InputEvent) -> void:
	if event.is_action_pressed("left_click"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event.is_action_pressed("ui_cancel"): #ui_cancel = ESCAPE (by default)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

# "unhandled input" captures the mouse motion here
func _unhandled_input(event: InputEvent) -> void:
	# Make sure that the player mouse is actively in the game
	# mouse will dissappear and bind to the window
	var is_camera_motion := (
		event is InputEventMouseMotion and 
		Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED
	)
	if is_camera_motion: 
		_camera_input_direction = event.screen_relative * mouse_sensitivity
		
var max_velocity := 0 # debug
func _physics_process(delta: float) -> void: 
	_debug_label.text = "velocity: %s\nmax: %s" % [snappedf(velocity.length(), 0.1), snappedf(max_velocity, 0.1)] # debug
	if velocity.length() > max_velocity: # debug
		@warning_ignore("narrowing_conversion")
		max_velocity = velocity.length() # debug
	
	# toggle flight in air, and lay on belly while flying (temp animation thingy)
	# order important here
	if is_flying and Input.is_action_just_pressed("fly"):
		# turn flying off
		is_flying = false
		
		# pure AI block -- just works this time. i can sorta vet it, its good enough.
		var cam_fwd := -_camera.global_basis.z
		cam_fwd.y = 0.0
		cam_fwd = cam_fwd.normalized()
		_camera_pivot.rotation.y += rotation.y
		rotation.y = 0.0 # stop camera from fucking shit up
		var target_angle := Vector3.BACK.signed_angle_to(cam_fwd, Vector3.UP)
		_skin.rotation = Vector3(0.0, target_angle, 0.0)
		# over
		
	elif not is_on_floor() and Input.is_action_just_pressed("fly"):
		# turn flying on
		is_flying = true
		# clear turning angle
		_flight_theta = 0
		# set camera stuff
		rotation.y = _skin.rotation.y
		#_skin.rotation.y = 0  # do i need this line? unsure.
	
	###
	### CAMERA
	###
	if is_flying:
		# Lock camera pivot Y behind the player
		_camera_pivot.rotation.y = 0
		_camera_pivot.rotation.x = PI/6
		# clear camera rotate so that input direction is not stored between fraemse
		_camera_input_direction = Vector2.ZERO
	elif not is_flying:
		# camera movement pivot around the x axis
		_camera_pivot.rotation.x += _camera_input_direction.y * delta
		_camera_pivot.rotation.x = clamp(_camera_pivot.rotation.x, -PI / 6.0, PI / 3.0) # bonus clamp step
		# camera movement pivot around the y axis
		_camera_pivot.rotation.y -= _camera_input_direction.x * delta
		# now reset the camera input direction so that it isnt stored between frames
		_camera_input_direction = Vector2.ZERO
	
	# get player raw movement input
	var raw_input := Input.get_vector(
		"move_left", "move_right", "move_up", "move_down",
	)
	
	# grab y velocity in order to apply gravity seperate
	# this also fixes bugs related to strange vertical movement
	var y_velocity = velocity.y
	velocity.y = 0.0
	
	###
	### FLYING 
	###
	if is_flying:
		# tick the burst timer down
		_fly_burst_timer -= delta
		
		# get the player input x (A,D) and multiply into 
		_flight_theta -= -raw_input.x * flight_turn_speed * delta
		# clamp the angle between -90 and 90 degrees
		_flight_theta = clamp(_flight_theta, -PI / 2.0, PI / 2.0)
		# slowly turn the angle back to 0 (at a very slow rate)
		if raw_input.x == 0.0:
			_flight_theta = move_toward(_flight_theta, 0.0, flight_turn_speed * delta * 1/30)

		# use quaternions to handle player rotation NIGHTMARE NIGHTMARE NIGHTMARE
		# i want to understand this more, for now this is LLM code.
		_skin.quaternion = Quaternion(Vector3.FORWARD, -_flight_theta) * \
							Quaternion(Vector3.RIGHT, PI / 2.0) 

		# turn (velocity) based on flight theta
		rotation.y += -_flight_theta * delta
		
		# get the forward camera angle, less the pitch rotation i think
		var cam_forward := -_camera.global_basis.z
		cam_forward.y = 0.0
		cam_forward = cam_forward.normalized()

		if Input.is_action_pressed("jump") and _fly_burst_timer <= 0.0:
			# add a pulse along the current movement direction
			velocity += cam_forward * flight_burst_force
			# reset the burst timer
			_fly_burst_timer = fly_burst_interval

		# apply friction each frame to bleed off speed gradually
		velocity.x *= fly_friction
		velocity.z *= fly_friction
		
		# temp
		#velocity.y += _camera.global_basis.z * raw_input.y
		#velocity.y *= fly_friction
		
		

		# project horizontal velocity onto effective_forward to steer existing momentum
		var h_speed := Vector3(velocity.x, 0.0, velocity.z).length()
		velocity.x = cam_forward.x * h_speed
		velocity.z = cam_forward.z * h_speed

		# apply net rotation
			#_skin.rotate_x(pitch)
			#_skin.rotate_y(yaw)
			#_skin.rotate_z(roll)

		# apply the moving
		move_and_slide()

		# Animation state logic
		if velocity.length() > 2:
			_skin.move() # replace with: flying forwards
		else:
			_skin.idle() # replace with: flying idle
	
	###
	### GROUNDED
	###
	if not is_flying:
		
		# calculate a movement vector based on the relative camera
		var z_axis := _camera.global_basis.z # camera forwards
		var x_axis := _camera.global_basis.x # camera right
		var move_direction := (z_axis*raw_input.y) + (x_axis*raw_input.x)
			# raw_input.y = W and S keys on [-1, 1]
			# raw_input.x = A and D keys on [-1, 1]
		# reset the vertical y-vector to straight up to adjust for camera angle
		move_direction.y = 0.0
		# normalise movement
		move_direction = move_direction.normalized()
		
		# grounded skin rotation (standing)
		_skin.rotation.x = 0
		
		# move in the direction*speed at an acceleration*delta rate
		velocity = velocity.move_toward(
			(move_direction * ground_speed), (ground_acceleration * delta)
		)
		
		var is_starting_jump := Input.is_action_just_pressed("jump") and is_on_floor()
		# apply gravity
		velocity.y = y_velocity + (_gravity * delta)
		# check for jump
		if is_starting_jump:
			velocity.y += jump_impulse
		# call move function
		move_and_slide()
		
		# if the moving direction is non-zero (small value) then store it
		#   for player model rotation
		if move_direction.length() > 0.2:
			_last_movement_direction = move_direction
		var target_angle := Vector3.BACK.signed_angle_to(_last_movement_direction, Vector3.UP)
		_skin.rotation.y = lerp_angle(_skin.rotation.y, target_angle, rotation_speed*delta)
		
		if is_starting_jump:
			_skin.jump()
		elif not is_on_floor() and velocity.y < 0:
			_skin.fall()
		elif is_on_floor(): # ground checks
			if velocity.length() > 0.2:
				_skin.move()
			else:
				_skin.idle()
