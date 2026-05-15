extends CharacterBody3D

# Sensitivity slider
@export_group("Camera")
@export_range(0.0, 1.0) var mouse_sensitivity := 0.25;

@export_group("Movement")
@export var move_speed := 8.0
@export var acceleration := 20.0
@export var rotation_speed := 12.0
@export var jump_impulse := 12.0

# var to store mouse motion (default empty)
var _camera_input_direction := Vector2.ZERO
# var to store last movement direction for model rotation
var _last_movement_direction := Vector3.BACK
#gravity
var _gravity := -30.0

# unique variables
@onready var _camera_pivot: Node3D = %CameraPivot
@onready var _camera: Camera3D = %Camera3D
@onready var _skin: SophiaSkin = %SophiaSkin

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
		
func _physics_process(delta: float) -> void:
	# pivot around the x axis
	_camera_pivot.rotation.x += _camera_input_direction.y * delta
	_camera_pivot.rotation.x = clamp(_camera_pivot.rotation.x, -PI / 6.0, PI / 3.0)
	# pivot around the y axis
	_camera_pivot.rotation.y -= _camera_input_direction.x * delta
	
	# now reset the camera input direction so that it isnt stored between frames
	_camera_input_direction = Vector2.ZERO
	
	# get player raw movement input
	var raw_input := Input.get_vector("move_left", "move_right", 
										 "move_up", "move_down")
	# capture the relative camera directions
	var forward := _camera.global_basis.z
	var right := _camera.global_basis.x
	# calculate a vector direction based on the relative camera
	var move_direction := (forward*raw_input.y) + (right*raw_input.x)
	
	# reset the vertical y-vector to straight up to adjust for camera angle
	move_direction.y = 0.0
	move_direction = move_direction.normalized()
	
	# grab y velocity to apply gravity seperate
	var y_velocity = velocity.y
	velocity.y = 0.0
	# move in the direction*speed at an acceleration*delta rate
	velocity = velocity.move_toward(move_direction*move_speed,
									 acceleration*delta)
	# apply gravity
	velocity.y = y_velocity + _gravity * delta # note pemdas
	
	var is_starting_jump := Input.is_action_just_pressed("jump") and is_on_floor()
	if is_starting_jump:
		velocity.y += jump_impulse
	
	# call move function
	move_and_slide()
	
	# if the moving direction is non-zero (small value) then store it
	#   for player model rotation
	if move_direction.length() > 0.2:
		_last_movement_direction = move_direction
	var target_angle := Vector3.BACK.signed_angle_to(_last_movement_direction, Vector3.UP)
	_skin.global_rotation.y = lerp_angle(_skin.rotation.y, target_angle, rotation_speed*delta)
	
	if is_starting_jump:
		_skin.jump()
	elif not is_on_floor() and velocity.y < 0:
		_skin.fall()
	elif is_on_floor(): # ground checks
		var ground_speed := velocity.length()
		if ground_speed > 0.0:
			_skin.move()
		else:
			_skin.idle()
	
	
	
	
	
	
