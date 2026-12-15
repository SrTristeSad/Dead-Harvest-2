extends PanelContainer
## Optional match guide. Observes real selection/command events, never issues
## orders, modifies resources, pauses the AI or changes the match rules.
const LESSONS := [
	{"id": &"select", "title": "Selecione um trabalhador", "hint": "Clique em um trabalhador ou no botão Ociosos junto ao minimapa."},
	{"id": &"move", "title": "Dê uma ordem de movimento", "hint": "Com uma unidade selecionada, clique com o botão direito em terreno livre."},
	{"id": &"harvest", "title": "Ordene a coleta de ouro", "hint": "Selecione um trabalhador e clique com o botão direito na mina."},
	{"id": &"build", "title": "Conclua uma construção", "hint": "Selecione um trabalhador, abra a categoria de construção desejada, escolha uma estrutura e clique no terreno. Aguarde a conclusão."},
	{"id": &"train", "title": "Recrute uma unidade", "hint": "Selecione o castelo ou um produtor, abra Recrutar e escolha uma unidade que você possa pagar. Aguarde o treinamento."},
	{"id": &"attack", "title": "Dê uma ordem ofensiva", "hint": "Selecione tropas, abra Ordens e use Ataque-mover, ou clique com o botão direito em um inimigo visível."},
]
var completed: Dictionary = {}
var active: bool = false
var _body: VBoxContainer
var _title_label: Label
var _hint_label: Label
var _progress: ProgressBar
var _toggle: Button


func _ready() -> void:
	name = "NativeTutorial"
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	offset_left = -205
	offset_right = 205
	offset_top = 58
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color("#30271f")
	frame.border_color = Color("#b69b65")
	frame.set_border_width_all(1)
	frame.content_margin_left = 12
	frame.content_margin_right = 12
	frame.content_margin_top = 6
	frame.content_margin_bottom = 6
	add_theme_stylebox_override("panel", frame)
	var column := VBoxContainer.new()
	add_child(column)
	_toggle = Button.new()
	_toggle.text = "Aprender a jogar"
	_toggle.pressed.connect(_toggle_guide)
	column.add_child(_toggle)
	_body = VBoxContainer.new()
	_body.visible = false
	column.add_child(_body)
	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 17)
	_title_label.add_theme_color_override("font_color", Color("#f1d69b"))
	_body.add_child(_title_label)
	_hint_label = Label.new()
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.custom_minimum_size.x = 375
	_hint_label.add_theme_font_size_override("font_size", 15)
	_body.add_child(_hint_label)
	_progress = ProgressBar.new()
	_progress.max_value = LESSONS.size()
	_progress.show_percentage = false
	_progress.custom_minimum_size.y = 7
	_body.add_child(_progress)
	var restart := Button.new()
	restart.text = "Reiniciar guia"
	restart.pressed.connect(start_guide)
	_body.add_child(restart)
	Selection.selection_changed.connect(_observe_selection)
	CommandBus.command_applied.connect(observe_command)
	GameState.building_completed.connect(observe_building)
	GameState.unit_trained.connect(observe_training)
	GameState.match_ended.connect(_on_match_ended)


func _toggle_guide() -> void:
	if not active:
		start_guide()
	else:
		_body.visible = not _body.visible
		_toggle.text = "Recolher guia" if _body.visible else "Mostrar guia"
		if not _body.visible:
			size.y = 0.0


func start_guide() -> void:
	if not GameState.match_active:
		return
	completed.clear()
	active = true
	_body.visible = true
	_toggle.text = "Recolher guia"
	_observe_selection()
	_refresh()


func next_lesson() -> StringName:
	for lesson in LESSONS:
		if not completed.has(lesson.id):
			return lesson.id
	return &""


func _mark(id: StringName) -> void:
	if not active or not GameState.match_active or completed.has(id):
		return
	completed[id] = true
	_refresh()


func _observe_selection() -> void:
	for unit in Selection.units:
		if is_instance_valid(unit) and not unit.dead and unit.team == GameState.human_team and unit.can_build():
			_mark(&"select")
			return


func observe_command(command: Dictionary, result: Dictionary) -> void:
	if not active or int(command.get("team", 0)) != GameState.human_team or not bool(result.get("ok", true)) or int(result.get("applied", 0)) <= 0:
		return
	match StringName(command.get("kind", "")):
		&"move": _mark(&"move")
		&"harvest": _mark(&"harvest")
		&"attack_move", &"attack_target": _mark(&"attack")


func observe_building(team: int, id: StringName) -> void:
	if team == GameState.human_team and FactionDB.building(id).get("kind", &"") != FactionDB.KIND_KEEP:
		_mark(&"build")


func observe_training(team: int, _id: StringName) -> void:
	if team == GameState.human_team:
		_mark(&"train")


func _refresh() -> void:
	if not is_instance_valid(_title_label):
		return
	_progress.value = completed.size()
	var id: StringName = next_lesson()
	if id == &"":
		_title_label.text = "Guia concluído!"
		_hint_label.text = "Você já conhece as ordens básicas. Explore o mapa, fortaleça sua base e derrote o adversário."
		return
	for i in range(LESSONS.size()):
		var lesson: Dictionary = LESSONS[i]
		if lesson.id == id:
			_title_label.text = "%d/%d · %s" % [i + 1, LESSONS.size(), lesson.title]
			_hint_label.text = lesson.hint
			return


func _on_match_ended(_winner: int) -> void:
	active = false
	_body.visible = false
	_toggle.disabled = true
	size.y = 0.0
