extends CharacterBody2D

@export var speed: float = 240.0

@onready var anim: AnimatedSprite2D = $AnimatedSprite2D


func _physics_process(_delta: float) -> void:
	var direction := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	velocity = direction * speed
	move_and_slide()
	_update_animation(direction)


func _update_animation(direction: Vector2) -> void:
	if direction == Vector2.ZERO:
		if anim.animation != &"idle":
			anim.play(&"idle")
		return

	if absf(direction.x) >= absf(direction.y):
		var target := &"walk_right" if direction.x > 0.0 else &"walk_left"
		if anim.animation != target:
			anim.play(target)
	else:
		var target := &"walk_down" if direction.y > 0.0 else &"walk_up"
		if anim.animation != target:
			anim.play(target)
