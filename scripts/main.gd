extends Control
## Entry scene. For now it only proves the project boots.


func _ready() -> void:
	print("Exile Idle booted (Godot %s)" % Engine.get_version_info().string)
