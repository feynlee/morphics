class_name PresetEditor
extends CanvasLayer
## The preset builder (opens from "Modify" in the pre-battle window).
## It is built from the data files, so a new option, target or condition in
## data/battle_options.json or data/battle_targets.json shows up here without code changes:
##   options and their targets  <- Data.options (allowed_targets, takes_target, param)
##   targets                    <- Data.targets
##   conditions                 <- Data.conditions (needs_value)
##   loop length and wait cap   <- Data.rules["player_presets"]
## A preset can also hold target priorities and a retreat setting (data/prototype/m1_battle.json,
## preset_extras). Done saves the preset for the form. The next battle uses it.

signal applied(preset: Dictionary)
signal cancelled

const PRIORITY_TOKEN: String = "@priority"

var rules: Array = []
var range_value: String = "close"
var base_id: String = ""
var priorities: Array = []          # up to preset_extras.target_priorities.max target ids
var retreat_enabled: bool = false
var retreat_pct: int = 30
var form_id: String = ""

var rows_box: VBoxContainer
var count_label: Label
var error_label: Label
var add_button: Button
var done_button: Button
var cancel_button: Button
var load_picker: OptionButton
var range_picker: OptionButton
var title_label: Label
var retreat_check: CheckBox
var retreat_spin: SpinBox
var priority_pickers: Array = []


func _init() -> void:
	layer = 21
	visible = false
	_build()


# ------------------------------------------------------------------ public

func open(preset: Dictionary, p_form_id: String) -> void:
	form_id = p_form_id
	title_label.text = "Preset builder: %s" % str(Data.form(form_id).get("name", form_id))
	_load_preset(preset)
	error_label.text = ""
	_fill_load_picker()
	_rebuild()
	visible = true


func close() -> void:
	visible = false


func row_count() -> int:
	return rules.size()


## The preset dictionary as it will be saved.
func to_preset() -> Dictionary:
	var out_rules: Array = []
	for r in rules:
		out_rules.append((r as Dictionary).duplicate(true))
	var prio: Array = []
	for t in priorities:
		if str(t) != "":
			prio.append(str(t))
	return {
		"id": "preset.player.custom",
		"name": "Custom",
		"description": "Made in the preset builder.",
		"source": "player",
		"base_template": base_id,
		"range": range_value,
		"rules": out_rules,
		"target_priorities": prio,
		"retreat": {"enabled": retreat_enabled, "hp_below_pct": retreat_pct},
	}


## Returns "" when the preset is valid, else a short message.
func validate() -> String:
	var max_actions: int = int(Data.rules["player_presets"]["max_actions_per_loop"])
	if rules.is_empty():
		return "Add at least one action."
	if rules.size() > max_actions:
		return "A loop holds at most %d actions." % max_actions
	var owned: Array = Data.proto["player"]["owned_forms"]
	for i in range(rules.size()):
		var r: Dictionary = rules[i]
		var odef: Dictionary = Data.options.get(str(r.get("option", "")), {})
		if odef.is_empty():
			return "Action %d: unknown option." % (i + 1)
		if bool(odef.get("takes_target", false)):
			var tid: String = str(r.get("target", ""))
			if tid != PRIORITY_TOKEN and not (odef.get("allowed_targets", []) as Array).has(tid):
				return "Action %d: pick a target." % (i + 1)
			if tid == PRIORITY_TOKEN and priorities.is_empty():
				return "Action %d uses the priority list, but the list is empty." % (i + 1)
		var cdef: Dictionary = Data.conditions.get(str(r.get("when", "")), {})
		if cdef.is_empty():
			return "Action %d: pick a condition." % (i + 1)
		if bool(cdef.get("needs_value", false)):
			var v: int = int(r.get("value", 0))
			if v < 1 or v > 99:
				return "Action %d: the value must be 1 to 99." % (i + 1)
		var param: String = str(odef.get("param", ""))
		if param == "form" and not owned.has(str(r.get("form", ""))):
			return "Action %d: pick a form." % (i + 1)
		if param == "preset" and str(r.get("preset", "")) == "":
			return "Action %d: pick a preset." % (i + 1)
	if retreat_enabled and (retreat_pct < 1 or retreat_pct > 99):
		return "Retreat health must be 1 to 99 percent."
	return ""


## Add an action (the first option, a valid target, always). Returns false at the limit.
func add_action() -> bool:
	if rules.size() >= int(Data.rules["player_presets"]["max_actions_per_loop"]):
		return false
	var first_option: String = str(Data.options.keys()[0])
	var r: Dictionary = {"option": first_option, "when": "always"}
	_fix_option_fields(r)
	rules.append(r)
	_refresh()
	return true


func remove_action(i: int) -> void:
	if i >= 0 and i < rules.size():
		rules.remove_at(i)
		_refresh()


func move_action(i: int, delta: int) -> void:
	var j: int = i + delta
	if i < 0 or j < 0 or i >= rules.size() or j >= rules.size():
		return
	var tmp: Variant = rules[i]
	rules[i] = rules[j]
	rules[j] = tmp
	_refresh()


func set_option(i: int, option_id: String) -> void:
	if i < 0 or i >= rules.size() or not Data.options.has(option_id):
		return
	var r: Dictionary = rules[i]
	r["option"] = option_id
	_fix_option_fields(r)
	_refresh()


func set_condition(i: int, cond_id: String) -> void:
	if i < 0 or i >= rules.size() or not Data.conditions.has(cond_id):
		return
	var r: Dictionary = rules[i]
	r["when"] = cond_id
	if bool(Data.conditions[cond_id].get("needs_value", false)):
		r["value"] = int(r.get("value", 50))
	else:
		r.erase("value")
	_refresh()


func set_wait(i: int, wait: bool) -> void:
	if i < 0 or i >= rules.size():
		return
	var r: Dictionary = rules[i]
	if wait:
		r["on_blocked"] = "wait"
	else:
		r.erase("on_blocked")
	_refresh()


# ------------------------------------------------------------------ model helpers

func _load_preset(preset: Dictionary) -> void:
	rules = []
	for r in preset.get("rules", []):
		rules.append((r as Dictionary).duplicate(true))
	range_value = str(preset.get("range", "close"))
	base_id = str(preset.get("base_template", preset.get("id", "")))
	priorities = (preset.get("target_priorities", []) as Array).duplicate()
	var rt: Dictionary = preset.get("retreat", {})
	retreat_enabled = bool(rt.get("enabled", false))
	retreat_pct = int(rt.get("hp_below_pct", Data.proto["preset_extras"]["retreat"]["default_hp_below_pct"]))


## Make the target, value, form and preset fields of a rule fit its option.
func _fix_option_fields(r: Dictionary) -> void:
	var odef: Dictionary = Data.options[str(r["option"])]
	if bool(odef.get("takes_target", false)):
		var allowed: Array = odef.get("allowed_targets", [])
		var cur: String = str(r.get("target", ""))
		if cur != PRIORITY_TOKEN and not allowed.has(cur):
			r["target"] = str(allowed[0]) if not allowed.is_empty() else ""
	else:
		r.erase("target")
	var param: String = str(odef.get("param", ""))
	if param == "form":
		var owned: Array = Data.proto["player"]["owned_forms"]
		if not owned.has(str(r.get("form", ""))):
			r["form"] = str(owned[0])
	else:
		r.erase("form")
	if param == "preset":
		var presets: Array = Data.proto["player"]["presets"]
		if str(r.get("preset", "")) == "":
			r["preset"] = str(presets[0])
	else:
		r.erase("preset")
	var cdef: Dictionary = Data.conditions.get(str(r.get("when", "always")), {})
	if bool(cdef.get("needs_value", false)) and not r.has("value"):
		r["value"] = 50


func _refresh() -> void:
	call_deferred("_rebuild")


# ------------------------------------------------------------------ UI

func _text(id: String) -> String:
	return id.replace("_", " ").capitalize()


## An OptionButton from entries [{id, text}]. The id of an item is in its metadata.
func _opt(entries: Array, selected_id: String, min_w: float) -> OptionButton:
	var ob: OptionButton = OptionButton.new()
	ob.custom_minimum_size = Vector2(min_w, 0)
	ob.clip_text = true
	var sel: int = 0
	for i in range(entries.size()):
		ob.add_item(str(entries[i]["text"]), i)
		ob.set_item_metadata(i, entries[i]["id"])
		if str(entries[i]["id"]) == selected_id:
			sel = i
	if entries.size() > 0:
		ob.select(sel)
	return ob


func _opt_id(ob: OptionButton) -> String:
	return str(ob.get_item_metadata(ob.selected))


func _build() -> void:
	var root: Control = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	var th: Theme = Theme.new()
	th.default_font_size = 10
	root.theme = th
	add_child(root)

	var bg: ColorRect = ColorRect.new()
	bg.color = Color(0.05, 0.06, 0.09, 0.97)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)

	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	root.add_child(margin)
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	margin.add_child(col)

	# Header: title, load, range
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	col.add_child(head)
	title_label = Label.new()
	title_label.add_theme_font_size_override("font_size", 14)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title_label)
	head.add_child(_label("Load"))
	load_picker = OptionButton.new()
	load_picker.custom_minimum_size = Vector2(120, 0)
	load_picker.item_selected.connect(_on_load_selected)
	head.add_child(load_picker)
	head.add_child(_label("Range"))
	range_picker = _opt([{"id": "close", "text": "Close"}, {"id": "mid", "text": "Mid"}, {"id": "far", "text": "Far"}], "close", 60)
	range_picker.item_selected.connect(func(_i: int) -> void: range_value = _opt_id(range_picker))
	head.add_child(range_picker)

	# Target priorities
	var prio_row: HBoxContainer = HBoxContainer.new()
	prio_row.add_theme_constant_override("separation", 6)
	col.add_child(prio_row)
	var extras: Dictionary = Data.proto["preset_extras"]
	var pmax: int = int(extras["target_priorities"]["max"])
	prio_row.add_child(_label("Target priorities (up to %d):" % pmax))
	var prio_entries: Array = [{"id": "", "text": "(none)"}]
	for tid in Data.targets.keys():
		if str(Data.targets[tid].get("side", "")) == str(extras["target_priorities"]["target_side"]):
			prio_entries.append({"id": tid, "text": _text(tid)})
	priority_pickers = []
	for k in range(pmax):
		var ob: OptionButton = _opt(prio_entries, "", 150)
		ob.item_selected.connect(_on_priority_changed)
		prio_row.add_child(ob)
		priority_pickers.append(ob)

	# Retreat
	var ret_row: HBoxContainer = HBoxContainer.new()
	ret_row.add_theme_constant_override("separation", 6)
	col.add_child(ret_row)
	retreat_check = CheckBox.new()
	retreat_check.text = "Retreat to the start zone when Health is below"
	retreat_check.toggled.connect(func(on: bool) -> void: retreat_enabled = on)
	ret_row.add_child(retreat_check)
	retreat_spin = SpinBox.new()
	retreat_spin.min_value = 1
	retreat_spin.max_value = 99
	retreat_spin.step = 1
	retreat_spin.suffix = "%"
	retreat_spin.value_changed.connect(func(v: float) -> void: retreat_pct = int(v))
	ret_row.add_child(retreat_spin)

	# Column headers
	var hdr: HBoxContainer = _row_box()
	for h in [["#", 18], ["Option", 112], ["Target", 150], ["Condition", 118], ["Value", 62], ["Form / preset", 84], ["Blocked", 56]]:
		var l: Label = _label(str(h[0]))
		l.custom_minimum_size = Vector2(float(h[1]), 0)
		l.modulate = Color(1, 1, 1, 0.6)
		hdr.add_child(l)
	col.add_child(hdr)

	# Rows
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	rows_box = VBoxContainer.new()
	rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows_box.add_theme_constant_override("separation", 2)
	scroll.add_child(rows_box)

	# Footer
	error_label = Label.new()
	error_label.add_theme_color_override("font_color", Color(1, 0.5, 0.5))
	col.add_child(error_label)
	var foot: HBoxContainer = HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	col.add_child(foot)
	add_button = Button.new()
	add_button.text = "Add action"
	add_button.pressed.connect(func() -> void: add_action())
	foot.add_child(add_button)
	count_label = Label.new()
	count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(count_label)
	cancel_button = Button.new()
	cancel_button.text = "Cancel"
	cancel_button.pressed.connect(_on_cancel)
	foot.add_child(cancel_button)
	done_button = Button.new()
	done_button.text = "Save and use"
	done_button.pressed.connect(_on_done)
	foot.add_child(done_button)


func _label(text: String) -> Label:
	var l: Label = Label.new()
	l.text = text
	return l


func _row_box() -> HBoxContainer:
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", 3)
	return h


func _fill_load_picker() -> void:
	load_picker.clear()
	var n: int = 0
	var saved: Dictionary = PlayerPresets.load_for(form_id)
	if not saved.is_empty():
		load_picker.add_item("Saved preset", n)
		load_picker.set_item_metadata(n, "@saved")
		n += 1
	for pid in Data.proto["player"]["presets"]:
		load_picker.add_item(str(Data.preset(pid).get("name", pid)), n)
		load_picker.set_item_metadata(n, pid)
		n += 1
	load_picker.add_item("Load...", n)
	load_picker.set_item_metadata(n, "")
	load_picker.select(n)


func _on_load_selected(_idx: int) -> void:
	var id: String = _opt_id(load_picker)
	if id == "":
		return
	var src: Dictionary = PlayerPresets.load_for(form_id) if id == "@saved" else Data.preset(id)
	if src.is_empty():
		return
	_load_preset(src)
	if id != "@saved":
		base_id = id
	error_label.text = ""
	_rebuild()


func _on_priority_changed(_idx: int) -> void:
	priorities = []
	for ob in priority_pickers:
		var id: String = _opt_id(ob)
		if id != "" and not priorities.has(id):
			priorities.append(id)


func _on_cancel() -> void:
	close()
	cancelled.emit()


func _on_done() -> void:
	var err: String = validate()
	error_label.text = err
	if err != "":
		return
	var preset: Dictionary = to_preset()
	PlayerPresets.save_for(form_id, preset)
	close()
	applied.emit(preset)


func _rebuild() -> void:
	for child in rows_box.get_children():
		rows_box.remove_child(child)
		child.queue_free()
	range_picker.select(["close", "mid", "far"].find(range_value))
	for k in range(priority_pickers.size()):
		var ob: OptionButton = priority_pickers[k]
		var want: String = str(priorities[k]) if k < priorities.size() else ""
		for i in range(ob.item_count):
			if str(ob.get_item_metadata(i)) == want:
				ob.select(i)
	retreat_check.set_pressed_no_signal(retreat_enabled)
	retreat_spin.set_value_no_signal(retreat_pct)

	var option_entries: Array = []
	for oid in Data.options.keys():
		option_entries.append({"id": oid, "text": str(Data.options[oid].get("name", _text(oid)))})
	var cond_entries: Array = []
	for cid in Data.conditions.keys():
		cond_entries.append({"id": cid, "text": _text(cid)})
	var default_block: String = str(Data.rules["player_presets"]["default_on_blocked"])

	for i in range(rules.size()):
		var r: Dictionary = rules[i]
		var odef: Dictionary = Data.options.get(str(r.get("option", "")), {})
		var row: HBoxContainer = _row_box()
		var num: Label = _label(str(i + 1))
		num.custom_minimum_size = Vector2(18, 0)
		row.add_child(num)

		var opt_pick: OptionButton = _opt(option_entries, str(r.get("option", "")), 112)
		opt_pick.item_selected.connect(func(_x: int) -> void: set_option(i, _opt_id(opt_pick)))
		row.add_child(opt_pick)

		if bool(odef.get("takes_target", false)):
			var t_entries: Array = []
			var has_enemy: bool = false
			for tid in odef.get("allowed_targets", []):
				t_entries.append({"id": tid, "text": _text(tid)})
				if str(Data.targets.get(tid, {}).get("side", "")) == "enemy":
					has_enemy = true
			if has_enemy:
				t_entries.insert(0, {"id": PRIORITY_TOKEN, "text": "By priority list"})
			var t_pick: OptionButton = _opt(t_entries, str(r.get("target", "")), 150)
			t_pick.item_selected.connect(func(_x: int) -> void: rules[i]["target"] = _opt_id(t_pick))
			row.add_child(t_pick)
		else:
			var none: Label = _label("-")
			none.custom_minimum_size = Vector2(150, 0)
			row.add_child(none)

		var c_pick: OptionButton = _opt(cond_entries, str(r.get("when", "always")), 118)
		c_pick.item_selected.connect(func(_x: int) -> void: set_condition(i, _opt_id(c_pick)))
		row.add_child(c_pick)

		var needs_value: bool = bool(Data.conditions.get(str(r.get("when", "")), {}).get("needs_value", false))
		if needs_value:
			var sb: SpinBox = SpinBox.new()
			sb.min_value = 1
			sb.max_value = 99
			sb.step = 1
			sb.value = int(r.get("value", 50))
			sb.custom_minimum_size = Vector2(62, 0)
			sb.value_changed.connect(func(v: float) -> void: rules[i]["value"] = int(v))
			row.add_child(sb)
		else:
			var blank: Control = Control.new()
			blank.custom_minimum_size = Vector2(62, 0)
			row.add_child(blank)

		var param: String = str(odef.get("param", ""))
		if param == "form":
			var f_entries: Array = []
			for fid in Data.proto["player"]["owned_forms"]:
				f_entries.append({"id": fid, "text": str(Data.form(fid).get("name", fid))})
			var f_pick: OptionButton = _opt(f_entries, str(r.get("form", "")), 84)
			f_pick.item_selected.connect(func(_x: int) -> void: rules[i]["form"] = _opt_id(f_pick))
			row.add_child(f_pick)
		elif param == "preset":
			var p_entries: Array = []
			for pid in Data.proto["player"]["presets"]:
				p_entries.append({"id": pid, "text": str(Data.preset(pid).get("name", pid))})
			var p_pick: OptionButton = _opt(p_entries, str(r.get("preset", "")), 84)
			p_pick.item_selected.connect(func(_x: int) -> void: rules[i]["preset"] = _opt_id(p_pick))
			row.add_child(p_pick)
		else:
			var blank2: Control = Control.new()
			blank2.custom_minimum_size = Vector2(84, 0)
			row.add_child(blank2)

		var b_pick: OptionButton = _opt([{"id": "skip", "text": "Skip"}, {"id": "wait", "text": "Wait"}], str(r.get("on_blocked", default_block)), 56)
		b_pick.item_selected.connect(func(_x: int) -> void: set_wait(i, _opt_id(b_pick) == "wait"))
		row.add_child(b_pick)

		var up: Button = Button.new()
		up.text = "^"
		up.pressed.connect(func() -> void: move_action(i, -1))
		row.add_child(up)
		var down: Button = Button.new()
		down.text = "v"
		down.pressed.connect(func() -> void: move_action(i, 1))
		row.add_child(down)
		var del: Button = Button.new()
		del.text = "x"
		del.pressed.connect(func() -> void: remove_action(i))
		row.add_child(del)
		rows_box.add_child(row)

	var max_actions: int = int(Data.rules["player_presets"]["max_actions_per_loop"])
	count_label.text = "Actions: %d of %d   (the loop runs in order, then starts again; wait holds up to %d turns)" % [rules.size(), max_actions, int(Data.rules["player_presets"]["max_wait_turns"])]
	add_button.disabled = rules.size() >= max_actions
