class_name Retarget
extends RefCounted
# Builds an AnimationLibrary for the Nagi skeleton from Mixamo FBX clips.
const CLIPS := {
	"idle": ["res://anim/Idle.fbx", true],
	"run": ["res://anim/Running.fbx", true],
	"jump": ["res://anim/Jumping.fbx", false],
	"kick": ["res://anim/football_kick.fbx", false],
	"special": ["res://anim/Scissor Kick.fbx", false],
	"win": ["res://anim/Victory.fbx", true],
	"hurt": ["res://anim/hit_reaction.fbx", false],
}
static func _base(n: String) -> String:
	var r := RegEx.new()
	r.compile("_\\d+$")
	return r.sub(n, "")
static func build(skel: Skeleton3D, player: AnimationPlayer, skel_path_from_root: String) -> void:
	var pos_scale := 1.0
	var map := {}
	for i in skel.get_bone_count():
		map[_base(skel.get_bone_name(i))] = skel.get_bone_name(i)
	var lib := AnimationLibrary.new()
	for key in CLIPS:
		var src: Node = (load(CLIPS[key][0]) as PackedScene).instantiate()
		var ap: AnimationPlayer = src.find_children("*", "AnimationPlayer", true, false)[0]
		var a: Animation = ap.get_animation(ap.get_animation_list()[0]).duplicate()
		var kill := []
		if key == "idle":
			for t in a.get_track_count():
				if String(a.track_get_path(t)).ends_with("mixamorig_Hips") and a.track_get_type(t) == Animation.TYPE_POSITION_3D:
					var hy: float = (a.track_get_key_value(t, 0) as Vector3).y
					pos_scale = skel.get_bone_rest(skel.find_bone(map["mixamorig_Hips"])).origin.y / hy
					print("pos_scale ", pos_scale, " anim hips y ", hy)
		for t in a.get_track_count():
			var p := String(a.track_get_path(t))
			var bone := p.get_slice(":", 1)
			if map.has(bone):
				a.track_set_path(t, NodePath(skel_path_from_root + ":" + map[bone]))
				if a.track_get_type(t) == Animation.TYPE_POSITION_3D:
					# keep only hips position, scaled to the model's units; drop forward drift
					if bone == "mixamorig_Hips":
						for k in a.track_get_key_count(t):
							var v: Vector3 = a.track_get_key_value(t, k)
							a.track_set_key_value(t, k, Vector3(0, v.y * pos_scale, 0))
					else:
						kill.append(t)
			else:
				kill.append(t)
		kill.reverse()
		for t in kill: a.remove_track(t)
		a.loop_mode = Animation.LOOP_LINEAR if CLIPS[key][1] else Animation.LOOP_NONE
		lib.add_animation(key, a)
		src.free()
	player.add_animation_library("", lib)
