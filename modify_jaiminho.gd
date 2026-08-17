extends SceneTree

func _init():
	print("Loading Jaiminho...")
	var scene = load("res://entities/player/model/Jaiminho.tscn")
	var instance = scene.instantiate()
	
	var anim_tree = instance.get_node("AnimationTree")
	var tree_root = anim_tree.tree_root
	
	# 1. Add Shoot_L and Shoot_R to the FreeAnimationPlayer
	var player = instance.get_node("FreeAnimationPlayer")
	var lib = player.get_animation_library("")
	if not lib.has_animation("Shoot_L"):
		lib.add_animation("Shoot_L", load("res://entities/player/model/model/animations/Shoot_L.res"))
	if not lib.has_animation("Shoot_R"):
		lib.add_animation("Shoot_R", load("res://entities/player/model/model/animations/Shoot_R.res"))
	
	print("Added animations to library.")
	
	# 2. Add Hurt State to StateMachine
	var state_machine = tree_root.get_node("StateMachine")
	var hurt_anim_node = AnimationNodeAnimation.new()
	hurt_anim_node.animation = "EdgeGrab"
	state_machine.add_node("Hurt", hurt_anim_node)
	
	# Add transitions
	var trans_to_hurt = AnimationNodeStateMachineTransition.new()
	trans_to_hurt.xfade_time = 0.1
	var trans_from_hurt = AnimationNodeStateMachineTransition.new()
	trans_from_hurt.xfade_time = 0.1
	trans_from_hurt.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END
	trans_from_hurt.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
	
	# we want "Any" -> "Hurt" but Godot 4 SM doesn't have "Any" state easily accessible without explicitly iterating,
	# so we will just add transitions from common states
	state_machine.add_transition("Idle", "Hurt", trans_to_hurt)
	state_machine.add_transition("Move", "Hurt", trans_to_hurt)
	state_machine.add_transition("Fall", "Hurt", trans_to_hurt)
	state_machine.add_transition("Jump", "Hurt", trans_to_hurt)
	
	state_machine.add_transition("Hurt", "Idle", trans_from_hurt)

	print("Added Hurt state.")
	
	# 3. Add Shoot Blends to main BlendTree
	# Currently tree_root has "StateMachine" -> "output"
	tree_root.disconnect_node("output", 0)
	
	var shoot_r_anim = AnimationNodeAnimation.new()
	shoot_r_anim.animation = "Shoot_R"
	tree_root.add_node("Anim_Shoot_R", shoot_r_anim)
	
	var shoot_l_anim = AnimationNodeAnimation.new()
	shoot_l_anim.animation = "Shoot_L"
	tree_root.add_node("Anim_Shoot_L", shoot_l_anim)
	
	var blend_r = AnimationNodeBlend2.new()
	blend_r.filter_enabled = true
	# We need the correct bone paths. Let's check skeleton if we can
	var skeleton = instance.get_node("jaiminho/rig/Skeleton3D")
	if skeleton:
		print("Found skeleton, adding filters...")
		var right_bones = ["Shoulder_R", "Arm_R", "ForeArm_R", "Hand_R", "Hand_R_end", "thumb_01_r", "thumb_02_r", "index_01_r", "index_02_r"]
		var left_bones = ["Shoulder_L", "Arm_L", "ForeArm_L", "Hand_L", "Hand_L_end", "thumb_01_l", "thumb_02_l", "index_01_l", "index_02_l"]
		var torso_bones = ["Spine", "Chest"]
		
		# to be safe, filter every bone in that hierarchy
		for i in range(skeleton.get_bone_count()):
			var b_name = skeleton.get_bone_name(i)
			if "R" in b_name or "_r" in b_name or b_name.to_lower().ends_with("_r"):
				blend_r.set_filter_path("jaiminho/rig/Skeleton3D:" + b_name, true)
			if "L" in b_name or "_l" in b_name or b_name.to_lower().ends_with("_l"):
				blend_l.set_filter_path("jaiminho/rig/Skeleton3D:" + b_name, true)
		
		# Torso
		for b in torso_bones:
			blend_r.set_filter_path("jaiminho/rig/Skeleton3D:" + b, true)
			blend_l.set_filter_path("jaiminho/rig/Skeleton3D:" + b, true)
			
		tree_root.add_node("Blend_Shoot_R", blend_r)
		tree_root.add_node("Blend_Shoot_L", blend_l)
		
		# Connect: StateMachine -> Blend_L (in 0) -> Blend_R (in 0) -> output
		tree_root.connect_node("Blend_Shoot_L", 0, "StateMachine")
		tree_root.connect_node("Blend_Shoot_L", 1, "Anim_Shoot_L")
		
		tree_root.connect_node("Blend_Shoot_R", 0, "Blend_Shoot_L")
		tree_root.connect_node("Blend_Shoot_R", 1, "Anim_Shoot_R")
		
		tree_root.connect_node("output", 0, "Blend_Shoot_R")
		
		# Also set default parameters
		anim_tree.set("parameters/Blend_Shoot_R/blend_amount", 0.0)
		anim_tree.set("parameters/Blend_Shoot_L/blend_amount", 0.0)
		
		print("Connected blends.")
	else:
		print("Skeleton not found, skipping bone filters.")
		
	var packed = PackedScene.new()
	packed.pack(instance)
	ResourceSaver.save(packed, "res://entities/player/model/Jaiminho.tscn")
	print("Saved Jaiminho.tscn")
	
	quit()
