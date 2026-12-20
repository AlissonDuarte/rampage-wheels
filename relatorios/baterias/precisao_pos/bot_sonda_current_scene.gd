extends SceneTree
func _initialize() -> void:
    var main: Node3D = load("res://main.tscn").instantiate()
    root.add_child(main)
    var esf: Variant = main.get("esferas_poder")
    var via_bot: Variant = null
    print("PROBE current_scene=", current_scene, " | current_scene==null=", current_scene == null, " | esferas_poder direto=", esf != null, " | via current_scene.get=", via_bot)
    quit(0)
