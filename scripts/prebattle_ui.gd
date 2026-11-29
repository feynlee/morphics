class_name PreBattleUI
extends CanvasLayer
## The window before a battle: Start or Modify. Texts come from data/prototype/m1_battle.json
## (prebattle). Start begins the fight. Modify opens the preset editor.

signal start_pressed
signal modify_pressed

var start_button: Button
var modify_button: Button
var title_label: Label
var info_label: Label


func _init() -> void:
	layer = 20
	visible = false
	var texts: Dictionary = Data.proto.get("prebattle", {})

	var root: Control = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	var th: Theme = Theme.new()
	th.default_font_size = 12
	root.theme = th
	add_child(root)

	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var panel: PanelContainer = PanelContainer.new()
	center.add_child(panel)
	var margin: MarginContainer = MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	panel.add_child(margin)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)

	title_label = Label.new()
	title_label.text = str(texts.get("title", "Battle ready"))
	title_label.add_theme_font_size_override("font_size", 20)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title_label)

	info_label = Label.new()
	info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info_label.custom_minimum_size = Vector2(380, 0)
	info_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	box.add_child(info_label)

	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)

	start_button = Button.new()
	start_button.text = str(texts.get("start_label", "Start"))
	start_button.custom_minimum_size = Vector2(150, 34)
	start_button.pressed.connect(func() -> void: start_pressed.emit())
	row.add_child(start_button)

	modify_button = Button.new()
	modify_button.text = str(texts.get("modify_label", "Modify preset"))
	modify_button.custom_minimum_size = Vector2(150, 34)
	modify_button.pressed.connect(func() -> void: modify_pressed.emit())
	row.add_child(modify_button)


func show_info(text: String) -> void:
	info_label.text = text
	visible = true
