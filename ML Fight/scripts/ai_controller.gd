extends Node

@export var target: Node2D
@export var attack_range: float = 36.0

var weights: Array = []
var biases: Array = []
var is_model_loaded: bool = false

var direction: float = 0.0
var facing_direction: float = -1.0
var jump_pressed: bool = false
var run_pressed: bool = false
var light_pressed: bool = false
var heavy_pressed: bool = false
var defend_pressed: bool = false

var attack_cooldown: float = 0.0
var react_timer: float = 0.0
var predicted_action: int = 0
var pending_jump_attack: bool = false
var was_attacking: bool = false
var attack_dir: float = 0.0
var attack_run: bool = false

const ATK_BUFFER: int = 10
const REACT_INTERVAL: float = 0.05

func _ready() -> void:
	# Wait for safety
	await get_tree().process_frame
	load_model_weights()

func load_model_weights() -> void:
	ModelLoader.reload_weights()
	var data = ModelLoader.weights_data
	
	if data and data.has("weights") and data.has("biases"):
		weights = data["weights"]
		biases = data["biases"]
		is_model_loaded = true

func _physics_process(delta: float) -> void:
	jump_pressed = false
	light_pressed = false
	heavy_pressed = false
	defend_pressed = false
	run_pressed = false
	direction = 0.0
	
	if not is_model_loaded or not target or not is_instance_valid(target):
		return
	if owner.is_dead or target.is_dead:
		pending_jump_attack = false
		was_attacking = false
		return

	var x_difference: float = target.global_position.x - owner.global_position.x
	var horizontal_distance: float = abs(x_difference)
	var raw_dir: float = sign(x_difference) if horizontal_distance > 1.0 else facing_direction
	if raw_dir != 0.0:
		facing_direction = raw_dir

	if owner.stun_timer > 0.0:
		pending_jump_attack = false
		was_attacking = false
		attack_dir = 0.0
		attack_run = false
		return

	# Commit to active swings; keep steering while target is ahead
	if owner.is_attacking:
		was_attacking = true
		if attack_dir != 0.0 and (x_difference * attack_dir) > 8.0:
			direction = attack_dir
			run_pressed = attack_run
		return
	elif was_attacking:
		was_attacking = false
		attack_dir = 0.0
		attack_run = false
		attack_cooldown = randf_range(0.15, 0.35)

	if attack_cooldown > 0.0:
		attack_cooldown -= delta

	var vertical_in_reach: bool = abs(target.global_position.y - owner.global_position.y) < 35.0

	# Complete queued anti-block jump attack while airborne
	if pending_jump_attack:
		if not owner.is_on_floor():
			direction = raw_dir if horizontal_distance > 12.0 else 0.0
			if owner.velocity.y >= -40.0 and horizontal_distance <= attack_range + 4.0:
				try_attack(true, false, true, raw_dir, false)
				pending_jump_attack = false
			return
		pending_jump_attack = false

	# Guaranteed riposte while target is stunned
	if target.stun_timer >= 0.26:
		if horizontal_distance > attack_range:
			direction = raw_dir
			run_pressed = true
		elif vertical_in_reach:
			direction = 0.0
			var riposte_dir: float = raw_dir if horizontal_distance > 18.0 else 0.0
			if target.stun_timer >= 0.45:
				try_attack(false, true, true, riposte_dir, false)
			else:
				try_attack(true, false, true, riposte_dir, false)
		return

	react_timer -= delta
	if react_timer <= 0:
		react_timer = REACT_INTERVAL
		predicted_action = predict_player_action(raw_dir)

	execute_counter_strategy(predicted_action, raw_dir, horizontal_distance, vertical_in_reach)

func predict_player_action(dir_to_target: float) -> int:
	var dist_x: float = abs(x_difference_calc())
	var dist_y: float = target.global_position.y - owner.global_position.y
	var p_vel_y: float = target.velocity.y
	
	var p_input_dir: float = target.controller.get_movement_direction() if target.get("controller") else 0.0
	var p_moving_toward: float = p_input_dir * -dir_to_target 
	
	var p_combo: float = float(target.combo_step) if target.get("combo_step") != null else 0.0
	var p_hp: float = target.health
	var e_hp: float = owner.health
	var e_state: float = float(owner.current_state)
	var e_atk: float = float(int(owner.is_attacking))
	var e_def: float = float(int(owner.is_defending))

	var input_vector = [
		dist_x / 100.0, dist_y / 100.0, p_vel_y / 100.0, p_moving_toward / 100.0, 
		p_combo / 100.0, p_hp / 100.0, e_hp / 100.0, e_state / 100.0, e_atk / 100.0, e_def / 100.0
	]

	var A0 = input_vector
	var A1 = relu_layer(mat_mul_add(weights[1], A0, biases[1]))
	var A2 = relu_layer(mat_mul_add(weights[2], A1, biases[2]))
	var Z3 = mat_mul_add(weights[3], A2, biases[3])
	
	var highest_val = Z3[0]
	var best_index = 0
	for i in range(1, Z3.size()):
		if Z3[i] > highest_val:
			highest_val = Z3[i]
			best_index = i
			
	return best_index

func execute_counter_strategy(prediction: int, dir_to_target: float, distance: float, vertical_in_reach: bool) -> void:
	if owner.is_on_wall() and owner.is_on_floor():
		jump_pressed = true

	var target_airborne: bool = target.has_method("is_state_jump") and target.is_state_jump()
	var p_input_dir: float = target.controller.get_movement_direction() if target.get("controller") else 0.0
	var p_moving_toward: float = p_input_dir * -dir_to_target

	# Lead target position for 0.24s attack startup against running players
	var vel_toward: float = target.velocity.x * -dir_to_target
	var lead_offset: float = (target.global_position.x + target.velocity.x * 0.24) - owner.global_position.x
	var lead_distance: float = abs(lead_offset)

	match prediction:
		1, 2: # incoming light or heavy attack
			if target_airborne:
				# Never ground-block a jump attack
				direction = -dir_to_target
				run_pressed = (distance < attack_range + 24.0)
			elif distance < attack_range + 20.0 or (vel_toward > 150.0 and lead_distance < attack_range + 16.0):
				defend_pressed = true
				direction = 0.0
			else:
				direction = -dir_to_target

		3: # player will block
			if owner.is_on_floor() and distance < 95.0:
				direction = dir_to_target
				jump_pressed = true
				pending_jump_attack = true
			elif not owner.is_on_floor():
				direction = dir_to_target if distance > 12.0 else 0.0
				if owner.velocity.y >= -40.0 and distance <= attack_range + 4.0:
					try_attack(true, false, false, dir_to_target, false)
			else:
				direction = dir_to_target
				run_pressed = true

		4: # player will jump
			if distance < 75.0:
				direction = -dir_to_target
				run_pressed = true
			else:
				direction = dir_to_target

		5, 7: # player running toward or walking
			if vel_toward > 150.0:
				if distance <= 92.0 and lead_distance <= attack_range and (lead_offset * dir_to_target) >= -10.0 and vertical_in_reach:
					direction = 0.0
					try_attack(false, true)
				elif distance < 40.0:
					# Too close for startup before runner crosses behind; reset spacing
					direction = -dir_to_target
					run_pressed = true
				else:
					direction = dir_to_target
					run_pressed = (distance > 80.0)
			elif p_moving_toward > 0.0:
				direction = dir_to_target
				if distance <= attack_range + 12.0 and vertical_in_reach:
					direction = 0.0
					try_attack(false, true)
			else:
				direction = dir_to_target
				run_pressed = (p_moving_toward < 0.0 or distance > attack_range)
				if distance <= attack_range and vertical_in_reach:
					try_attack(true, false, false, dir_to_target, run_pressed)

		6: # player running away
			direction = dir_to_target
			run_pressed = true
			if distance <= attack_range and vertical_in_reach:
				try_attack(true, false, false, dir_to_target, true)

		0: # player passive
			direction = dir_to_target
			run_pressed = (distance > 85.0)
			if distance <= attack_range and vertical_in_reach:
				direction = 0.0
				try_attack()

func try_attack(force_light: bool = false, force_heavy: bool = false, bypass_cooldown: bool = false, move_dir: float = 0.0, keep_running: bool = false) -> void:
	if jump_pressed:
		return
		
	if owner.has_method("is_state_jump") and owner.is_state_jump():
		if owner.velocity.y < -40.0:
			return
		
	if bypass_cooldown or attack_cooldown <= 0.0:
		attack_dir = move_dir
		attack_run = keep_running
		if force_light:
			light_pressed = true
		elif force_heavy:
			heavy_pressed = true
		else:
			if randf() > 0.6:
				heavy_pressed = true
			else:
				light_pressed = true

func x_difference_calc() -> float:
	return target.global_position.x - owner.global_position.x

func mat_mul_add(W: Array, X: Array, B: Array) -> Array:
	var output = []
	for i in range(W.size()):
		var sum = 0.0
		for j in range(X.size()):
			sum += float(W[i][j]) * float(X[j])
		sum += float(B[i][0])
		output.append(sum)
	return output

func relu_layer(arr: Array) -> Array:
	var output = []
	for val in arr:
		output.append(max(0.0, val))
	return output

func get_movement_direction() -> float:
	return direction

func get_facing_direction() -> float:
	return facing_direction

func wants_jump() -> bool:
	return jump_pressed

func wants_run() -> bool:
	return run_pressed

func wants_light_attack() -> bool:
	return light_pressed

func wants_heavy_attack() -> bool:
	return heavy_pressed

func wants_defend() -> bool:
	return defend_pressed
