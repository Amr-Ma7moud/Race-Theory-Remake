extends Control

@onready var logo: Logo = $MarginContainer/Logo


func _ready() -> void:
	await logo.intro_finished
	LoadingScreen.load_main_menu()
