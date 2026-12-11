extends Node

const DEFAULT_FILE_NAME = "default_model_weights.json"
const CUSTOM_FILE_NAME = "model_weights.json"

var default_internal_path = "res://" + DEFAULT_FILE_NAME
var default_external_path = ""
var custom_path = ""

var weights_data = null

func _ready():
	var exe_dir = OS.get_executable_path().get_base_dir()
	
	if OS.has_feature("editor"):
		default_external_path = default_internal_path
		custom_path = "res://" + CUSTOM_FILE_NAME
	else:
		default_external_path = exe_dir.path_join(DEFAULT_FILE_NAME)
		custom_path = exe_dir.path_join(CUSTOM_FILE_NAME)
		
	reload_weights()

func reload_weights() -> bool:
	weights_data = load_model_weights()
	return weights_data != null

func has_valid_custom_weights() -> bool:
	return FileAccess.file_exists(custom_path) and _read_json_file(custom_path) != null

func load_model_weights():
	if GameState.use_custom_weights:
		if FileAccess.file_exists(custom_path):
			var custom_data = _read_json_file(custom_path)
			if custom_data != null:
				return custom_data
		# Fall back to built-in default weights if custom file is missing or invalid
		GameState.use_custom_weights = false
		GameState.save_settings()

	var default_data = _read_json_file(default_internal_path)
	if default_data == null and default_external_path != default_internal_path:
		default_data = _read_json_file(default_external_path)
	return default_data

func _read_json_file(path: String):
	var file = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var content = file.get_as_text()
	var json = JSON.new()
	if json.parse(content) == OK and _is_valid_model_data(json.data):
		return json.data
	return null

func _is_valid_model_data(data) -> bool:
	if not (data is Dictionary) or not data.has("weights") or not data.has("biases"):
		return false
	var w = data["weights"]
	var b = data["biases"]
	if not (w is Array) or not (b is Array) or w.size() != 4 or b.size() != 4:
		return false

	# Expected MLP layer dimensions matching train.py: [10, 32, 32, 8]
	var expected_shapes = [[32, 10], [32, 32], [8, 32]]
	for idx in range(3):
		var layer_idx = idx + 1
		var out_dim = expected_shapes[idx][0]
		var in_dim = expected_shapes[idx][1]
		if not (w[layer_idx] is Array) or w[layer_idx].size() != out_dim:
			return false
		if not (b[layer_idx] is Array) or b[layer_idx].size() != out_dim:
			return false
		for r in range(out_dim):
			if not (w[layer_idx][r] is Array) or w[layer_idx][r].size() != in_dim:
				return false
			if not (b[layer_idx][r] is Array) or b[layer_idx][r].size() != 1:
				return false
	return true
