class_name VoxelScriptRunner
extends Node
## Generic data-only script/sequence runner: timelines of timed actions executed on the
## authoritative server process, with game-registered action handlers. The framework owns no
## concrete action: games register what "force_move", "camera", "spawn", ... mean. When bound
## to a `VoxelServer`, lifecycle/step payloads are replicated to all clients as custom
## `voxel_script` messages so every player can render/apply the sequence locally.
##
## Script definition (JSON data, format 1):
##   {
##     "format": 1, "id": "spawn_cutscene", "name": "...",
##     "duration": 6.0,                         # optional, defaults to last step `at`
##     "context": {"lock_controls": true},      # optional defaults merged into run context
##     "steps": [
##       {"at": 0.0, "action": "camera", "params": {...}},
##       {"at": 1.0, "action": "force_move", "params": {...}, "duration": 2.5}
##     ]
##   }
## Steps fire once when run time reaches `at` (ordered by `at`, ties keep list order).
## Handlers have signature `func(step: Dictionary, context: Dictionary)`. Context contains
## the merged script+invocation context plus `runner`, `run_id`, `script_id`, `elapsed`,
## `script`. Run context from `run_script(script_id, context)` overrides the script defaults.

signal script_started(run_id: int, script_id: String, context: Dictionary)
signal script_step(run_id: int, script_id: String, step_index: int, step: Dictionary, context: Dictionary)
signal script_finished(run_id: int, script_id: String)
signal script_error(run_id: int, script_id: String, message: String)
## Same payloads that are broadcast to clients (useful for the local player in a host process).
signal script_message(payload: Dictionary)

const FORMAT := 1
const MESSAGE_KIND := "voxel_script"

## Optional authoritative server used to broadcast `voxel_script` payloads to all clients.
var server: VoxelServer
var auto_replicate: bool = true

var _scripts: Dictionary = {}
var _actions: Dictionary = {}
var _runs: Dictionary = {}
var _next_run_id: int = 1


# ---------------------------------------------------------------------------
# Registration / loading
# ---------------------------------------------------------------------------

## Validates and normalizes a raw script dictionary. Returns
## `{ok, error, script}`; `script` is the normalized definition (sorted steps, float times).
static func normalize_script(data: Dictionary) -> Dictionary:
	if data.is_empty():
		return {"ok": false, "error": "empty script", "script": {}}
	if int(data.get("format", FORMAT)) != FORMAT:
		return {"ok": false, "error": "unsupported format", "script": {}}
	var script_id := str(data.get("id", "")).strip_edges()
	if script_id == "":
		return {"ok": false, "error": "missing id", "script": {}}
	var steps_value = data.get("steps", null)
	if not (steps_value is Array) or (steps_value as Array).is_empty():
		return {"ok": false, "error": "steps must be a non-empty array", "script": {}}
	var errors: Array = []
	var normalized_steps: Array = []
	var max_at := 0.0
	var raw_steps: Array = steps_value
	for i in raw_steps.size():
		var raw = raw_steps[i]
		if not (raw is Dictionary):
			errors.append("step %d: must be an object" % i)
			continue
		var step: Dictionary = raw
		var at_value = step.get("at", 0.0)
		if not (at_value is float or at_value is int) or not is_finite(float(at_value)) or float(at_value) < 0.0:
			errors.append("step %d: invalid at" % i)
			continue
		var at := float(at_value)
		var action := str(step.get("action", "")).strip_edges()
		if action == "":
			errors.append("step %d: missing action" % i)
			continue
		var params_value = step.get("params", {})
		if not (params_value is Dictionary):
			errors.append("step %d (%s): params must be an object" % [i, action])
			continue
		var clean := {
			"at": at,
			"action": action,
			"params": (params_value as Dictionary).duplicate(true),
			"_order": i,
		}
		if step.has("duration"):
			var duration_value = step["duration"]
			if not (duration_value is float or duration_value is int) or not is_finite(float(duration_value)) or float(duration_value) < 0.0:
				errors.append("step %d (%s): invalid duration" % [i, action])
				continue
			clean["duration"] = float(duration_value)
		normalized_steps.append(clean)
		max_at = maxf(max_at, at)
	if not errors.is_empty():
		return {"ok": false, "error": "; ".join(errors), "script": {}}
	normalized_steps.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a["at"]), float(b["at"])):
			return float(a["at"]) < float(b["at"])
		return int(a["_order"]) < int(b["_order"])
	)
	for step_variant in normalized_steps:
		(step_variant as Dictionary).erase("_order")
	var duration := max_at
	if data.has("duration"):
		var duration_value = data["duration"]
		if not (duration_value is float or duration_value is int) or not is_finite(float(duration_value)) or float(duration_value) < 0.0:
			return {"ok": false, "error": "invalid duration", "script": {}}
		duration = float(duration_value)
	if duration + 0.000001 < max_at:
		return {"ok": false, "error": "duration is smaller than last step at", "script": {}}
	var context_value = data.get("context", {})
	if not (context_value is Dictionary):
		return {"ok": false, "error": "context must be an object", "script": {}}
	var script := {
		"format": FORMAT,
		"id": script_id,
		"name": str(data.get("name", script_id)),
		"duration": duration,
		"context": (context_value as Dictionary).duplicate(true),
		"steps": normalized_steps,
	}
	return {"ok": true, "error": "", "script": script}


## Registers (or replaces, when `replace = true`) a script definition. Returns
## `{ok, error, id, script}`.
func register_script(data: Dictionary, replace: bool = true) -> Dictionary:
	var normalized := normalize_script(data)
	if not bool(normalized.get("ok", false)):
		return {"ok": false, "error": str(normalized.get("error", "invalid")), "id": "", "script": {}}
	var script: Dictionary = normalized["script"]
	var script_id := str(script["id"])
	if _scripts.has(script_id) and not replace:
		return {"ok": false, "error": "duplicate script id", "id": script_id, "script": {}}
	_scripts[script_id] = script
	return {"ok": true, "error": "", "id": script_id, "script": script.duplicate(true)}


## Loads one JSON script file. Returns `{ok, error, id, script}`.
func load_script_file(path: String, replace: bool = true) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "error": "missing file", "id": "", "script": {}}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		return {"ok": false, "error": "invalid JSON object", "id": "", "script": {}}
	return register_script(parsed, replace)


## Loads every `*.json` script in `dir_path` (sorted filenames). Returns
## `{ok, loaded, errors, scripts}`.
func load_script_dir(dir_path: String, replace: bool = true) -> Dictionary:
	var loaded: Array = []
	var errors: Array = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return {"ok": false, "loaded": loaded, "errors": ["cannot open %s" % dir_path], "scripts": []}
	var names: Array = []
	for file_name in dir.get_files():
		if file_name.to_lower().ends_with(".json"):
			names.append(file_name)
	names.sort()
	for file_name in names:
		var result := load_script_file(dir_path.path_join(str(file_name)), replace)
		if bool(result.get("ok", false)):
			loaded.append(str(result.get("id", "")))
		else:
			errors.append("%s: %s" % [file_name, str(result.get("error", "invalid"))])
	return {"ok": errors.is_empty(), "loaded": loaded, "errors": errors, "scripts": loaded.duplicate()}


func unregister_script(script_id: String) -> bool:
	return _scripts.erase(script_id)


func has_script(script_id: String) -> bool:
	return _scripts.has(script_id)


func get_script_ids() -> Array:
	var ids: Array = _scripts.keys()
	ids.sort()
	return ids


func get_script_definition(script_id: String) -> Dictionary:
	if not _scripts.has(script_id):
		return {}
	return (_scripts[script_id] as Dictionary).duplicate(true)


func clear_scripts() -> void:
	_scripts.clear()


# ---------------------------------------------------------------------------
# Actions
# ---------------------------------------------------------------------------

## Registers the handler called for steps with `action == action_name`. Handler signature:
## `func(step: Dictionary, context: Dictionary)`. Returns false for invalid names/callables.
func register_action(action_name: String, handler: Callable) -> bool:
	var clean := action_name.strip_edges()
	if clean == "" or not handler.is_valid():
		return false
	_actions[clean] = handler
	return true


func unregister_action(action_name: String) -> bool:
	return _actions.erase(action_name)


func has_action(action_name: String) -> bool:
	return _actions.has(action_name)


func get_action_ids() -> Array:
	var ids: Array = _actions.keys()
	ids.sort()
	return ids


# ---------------------------------------------------------------------------
# Execution
# ---------------------------------------------------------------------------

func _payload_started(run: Dictionary) -> Dictionary:
	return {
		"phase": "started",
		"run_id": int(run.run_id),
		"script_id": str(run.script_id),
		"duration": float(run.duration),
		"context": (run.context as Dictionary).duplicate(true),
	}


func _payload_finished(run: Dictionary, stopped: bool = false) -> Dictionary:
	var payload := {
		"phase": "finished",
		"run_id": int(run.run_id),
		"script_id": str(run.script_id),
	}
	if stopped:
		payload["stopped"] = true
	return payload


func _emit_payload(payload: Dictionary) -> void:
	script_message.emit(payload.duplicate(true))
	if auto_replicate and server != null and server.is_running():
		server.broadcast_message(MESSAGE_KIND, payload)


## Starts a registered script with optional invocation context (merged over the script's
## default context). Steps at `at = 0` fire immediately. Returns the run id (> 0), or 0 when
## the script is unknown/invalid.
func run_script(script_id: String, context: Dictionary = {}) -> int:
	if not _scripts.has(script_id):
		script_error.emit(0, script_id, "unknown_script")
		return 0
	var script: Dictionary = _scripts[script_id]
	var run_context: Dictionary = (script.get("context", {}) as Dictionary).duplicate(true)
	if context != null:
		for key in context:
			run_context[key] = context[key]
	var run_id := _next_run_id
	_next_run_id += 1
	var run := {
		"run_id": run_id,
		"script_id": script_id,
		"script": script,
		"duration": float(script.get("duration", 0.0)),
		"time": 0.0,
		"next_step": 0,
		"context": run_context,
		"done": false,
	}
	_runs[run_id] = run
	_emit_payload(_payload_started(run))
	script_started.emit(run_id, script_id, run_context.duplicate(true))
	_trigger_due_steps(run)
	_check_finished(run)
	return run_id


func _handler_context(run: Dictionary) -> Dictionary:
	var context: Dictionary = (run.context as Dictionary).duplicate(true)
	context["runner"] = self
	context["run_id"] = int(run.run_id)
	context["script_id"] = str(run.script_id)
	context["elapsed"] = float(run.time)
	context["script"] = run.script
	return context


func _trigger_due_steps(run: Dictionary) -> void:
	if bool(run.done):
		return
	var steps: Array = run.script.get("steps", [])
	while int(run.next_step) < steps.size():
		var step: Dictionary = steps[int(run.next_step)]
		if float(step.get("at", 0.0)) > float(run.time) + 0.000001:
			break
		var step_index := int(run.next_step)
		run.next_step = step_index + 1
		var step_copy: Dictionary = step.duplicate(true)
		var payload := {
			"phase": "step",
			"run_id": int(run.run_id),
			"script_id": str(run.script_id),
			"step_index": step_index,
			"at": float(step.get("at", 0.0)),
			"action": str(step.get("action", "")),
			"params": (step.get("params", {}) as Dictionary).duplicate(true),
			"context": (run.context as Dictionary).duplicate(true),
		}
		if step.has("duration"):
			payload["duration"] = float(step["duration"])
		_emit_payload(payload)
		var handler_context := _handler_context(run)
		script_step.emit(int(run.run_id), str(run.script_id), step_index, step_copy.duplicate(true), handler_context.duplicate(true))
		var action_name := str(step.get("action", ""))
		var handler: Callable = _actions.get(action_name, Callable())
		if not handler.is_valid():
			script_error.emit(int(run.run_id), str(run.script_id), "unknown_action:%s" % action_name)
		else:
			handler.call(step_copy, handler_context)


func _check_finished(run: Dictionary) -> void:
	if bool(run.done):
		return
	var steps: Array = run.script.get("steps", [])
	if int(run.next_step) >= steps.size() and float(run.time) + 0.000001 >= float(run.duration):
		run.done = true
		_runs.erase(int(run.run_id))
		_emit_payload(_payload_finished(run))
		script_finished.emit(int(run.run_id), str(run.script_id))


func _process(delta: float) -> void:
	if _runs.is_empty():
		return
	for run_key in _runs.keys():
		var run = _runs.get(int(run_key))
		if run == null:
			continue
		run.time = float(run.time) + delta
		_trigger_due_steps(run)
		_check_finished(run)


## Stops one active run, broadcasting a `finished` payload with `stopped = true`.
func stop_script(run_id: int) -> bool:
	if not _runs.has(run_id):
		return false
	var run: Dictionary = _runs[run_id]
	run.done = true
	_runs.erase(run_id)
	_emit_payload(_payload_finished(run, true))
	script_finished.emit(run_id, str(run.script_id))
	return true


func stop_all() -> void:
	for run_key in _runs.keys():
		stop_script(int(run_key))


func has_active_runs() -> bool:
	return not _runs.is_empty()


func is_running(run_id: int) -> bool:
	return _runs.has(run_id)


func get_active_runs() -> Array:
	var result: Array = []
	for run_key in _runs.keys():
		var run: Dictionary = _runs[run_key]
		result.append({
			"run_id": int(run.run_id),
			"script_id": str(run.script_id),
			"time": float(run.time),
			"duration": float(run.duration),
			"next_step": int(run.next_step),
		})
	return result
