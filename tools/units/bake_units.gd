extends SceneTree
## Bakes the CC0 Quaternius characters into instanced, GPU-animated unit models.
##
##   godot --headless --path . -s tools/units/bake_units.gd
##
## Source FBX files live in assets/thirdparty/_src (not committed; see CREDITS.md).
## For each model it writes to assets/models/units/:
##   <key>.res      ArrayMesh in bind pose. CUSTOM0 = 4 bone indices, CUSTOM1 = 4 weights.
##   <key>_lod.res  same vertices, about a quarter of the triangles (far away / crowds).
##   <key>_anim.res Image (RGBAF): one row per frame, 3 texels per bone = a 3x4 matrix.
## and units_meta.json with each model's clips (first row, frames, fps, loop) and anchors.
## The unit shader (assets/shaders/unit_vat.gdshader) skins on the GPU from that texture,
## so hundreds of soldiers draw in one MultiMesh call per model.

const SRC := "res://assets/thirdparty/_src/"
const OUT := "res://assets/models/units/"
const FPS := 15.0
const LOOPS := ["idle", "walk", "run", "work", "build", "ride", "ride_attack", "attack", "shoot"]

## clip id -> [source animation, pose override]
const HUMAN_H := 1.75
const MODELS := {
	"monk": {"src": "rpg/Monk.fbx", "height": HUMAN_H, "clips": {
		"idle": ["Idle"], "walk": ["Walk"], "run": ["Run"], "attack": ["Attack"],
		"work": ["PickUp"], "build": ["Attack2"], "death": ["Death"]}},
	"warrior": {"src": "rpg/Warrior.fbx", "height": HUMAN_H, "clips": {
		"idle": ["Idle_Weapon"], "run": ["Run_Weapon"], "attack": ["Sword_Attack"], "death": ["Death"],
		"ride": ["Idle_Weapon", "ride"], "ride_attack": ["Sword_AttackFast", "ride"]}},
	"rogue": {"src": "rpg/Rogue.fbx", "height": HUMAN_H, "clips": {
		"idle": ["Attacking_Idle"], "run": ["Run"], "attack": ["Dagger_Attack"], "death": ["Death"],
		"ride": ["Attacking_Idle", "ride"], "ride_attack": ["Dagger_Attack2", "ride"]}},
	"ranger": {"src": "rpg/Ranger.fbx", "height": HUMAN_H, "clips": {
		"idle": ["Idle_Weapon"], "run": ["Run_Holding"], "shoot": ["Bow_Attack_Shoot"], "attack": ["Bow_Attack_Draw"],
		"death": ["Death"]}},
	"cleric": {"src": "rpg/Cleric.fbx", "height": HUMAN_H * 1.05, "clips": {
		"idle": ["Idle_Weapon"], "run": ["Run_Weapon"], "attack": ["Staff_Attack"], "death": ["Death"],
		"ride": ["Idle_Weapon", "ride"], "ride_attack": ["Staff_Attack", "ride"]}},
	"horse": {"src": "farm/Horse.fbx", "height": 2.05, "clips": {
		"idle": ["Idle"], "walk": ["Walk"], "run": ["Run"], "death": ["Death"]}},
}
const WEAPON_MATS := ["Warrior_Sword_Texture", "Bow_Texture", "Cleric_Staff_Texture", "Rogue_Dagger_Texture"]

var meta := {}


var _done := false


## Bakes on the first frame, when the scene tree is running.
func _process(_delta: float) -> bool:
	if _done:
		return true
	_done = true
	_run()
	return true


func _run() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	for key: String in MODELS:
		if only != "" and key != only:
			continue
		_bake(key, MODELS[key])
	if only == "":
		var f := FileAccess.open(OUT + "units_meta.json", FileAccess.WRITE)
		f.store_string(JSON.stringify(meta, "\t", false))


func _bake(key: String, def: Dictionary) -> void:
	var ps: PackedScene = load(SRC + def.src)
	var inst: Node3D = ps.instantiate()
	root.add_child(inst)
	var sk: Skeleton3D = inst.find_child("Skeleton3D", true, false)
	var ap: AnimationPlayer = inst.find_child("AnimationPlayer", true, false)
	var prefix: String = String(ap.get_animation_list()[0]).get_slice("|", 0) + "|"
	var skel_xf := inst.global_transform.affine_inverse() * sk.global_transform

	# --- merge meshes, one bind table ------------------------------------------
	var binds: Array = []        # [{bone, pose}]
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var bones := PackedFloat32Array()
	var weights := PackedFloat32Array()
	var idx := PackedInt32Array()
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		var skin := mi.skin
		var base_bind := binds.size()
		var rigid_bind := -1
		if skin == null:
			# Not skinned: follows the bone it is attached to (or the root).
			rigid_bind = binds.size()
			var parent_bone := 0
			binds.append({"bone": parent_bone, "pose": (skel_xf * sk.get_bone_global_rest(parent_bone)).affine_inverse() * inst.global_transform.affine_inverse() * mi.global_transform})
		else:
			for i in skin.get_bind_count():
				var b := skin.get_bind_bone(i)
				if b < 0:
					b = sk.find_bone(skin.get_bind_name(i))
				binds.append({"bone": b, "pose": skin.get_bind_pose(i)})
		var m := mi.mesh
		for s in m.get_surface_count():
			var arr := m.surface_get_arrays(s)
			var mat := mi.get_active_material(s)
			var mname := mat.resource_name if mat != null else ""
			var weapon := WEAPON_MATS.has(mname)
			var col := Color.WHITE
			if mat is BaseMaterial3D and (mat as BaseMaterial3D).albedo_color.to_html(false) != "e7e7e7":
				col = (mat as BaseMaterial3D).albedo_color.srgb_to_linear()
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var uv = arr[Mesh.ARRAY_TEX_UV]
			var bi = arr[Mesh.ARRAY_BONES]
			var bw = arr[Mesh.ARRAY_WEIGHTS]
			var per := 4
			if bi != null and v.size() > 0 and (bi as PackedInt32Array).size() == v.size() * 8:
				per = 8
			var off := verts.size()
			for i in v.size():
				verts.append(v[i])
				norms.append(nrm[i])
				var t: Vector2 = uv[i] if uv != null else Vector2.ZERO
				t.x = t.x * 0.5 + (0.5 if weapon else 0.0)
				uvs.append(t)
				cols.append(col)
				if rigid_bind >= 0 or bi == null:
					bones.append_array([float(rigid_bind if rigid_bind >= 0 else base_bind), 0, 0, 0])
					weights.append_array([1.0, 0, 0, 0])
					continue
				# Keep the 4 strongest influences.
				var pairs := []
				for k in per:
					pairs.append([float(bw[i * per + k]), int(bi[i * per + k])])
				pairs.sort_custom(func(a, b): return a[0] > b[0])
				var sum := 0.0
				for k in 4:
					sum += pairs[k][0]
				for k in 4:
					bones.append(float(base_bind + pairs[k][1]))
					weights.append(pairs[k][0] / maxf(sum, 0.0001))
			var ia = arr[Mesh.ARRAY_INDEX]
			if ia == null:
				for i in v.size():
					idx.append(off + i)
			else:
				for i in (ia as PackedInt32Array):
					idx.append(off + i)

	# --- normalisation: feet on the ground, facing +Z, wanted height -----------
	sk.reset_bone_poses()
	_pose(ap, sk, prefix + String(def.clips.idle[0]), 0.0, "")
	var fwd := Vector3.ZERO
	if key == "horse":
		fwd = _bone_pos(sk, skel_xf, "Head") - _bone_pos(sk, skel_xf, "Hips")
	else:
		fwd = _bone_pos(sk, skel_xf, "Foot.L_end") - _bone_pos(sk, skel_xf, "Foot.L")
	fwd.y = 0.0
	var yaw := atan2(fwd.x, fwd.z) if key == "horse" else 0.0
	var rot := Basis(Vector3.UP, -yaw)
	var mats := _frame_mats(sk, skel_xf, binds, Transform3D(rot, Vector3.ZERO))
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for i in verts.size():
		var p := _skin(mats, verts[i], bones, weights, i)
		lo = lo.min(p)
		hi = hi.max(p)
	var scale := float(def.height) / (hi.y - lo.y)
	var norm := Transform3D(rot.scaled(Vector3.ONE * scale), Vector3(-(lo.x + hi.x) * 0.5 * scale, -lo.y * scale, -(lo.z + hi.z) * 0.5 * scale))
	norm = Transform3D(Basis.from_scale(Vector3.ONE * scale), Vector3(0, -lo.y * scale, 0)) * Transform3D(rot, Vector3.ZERO)
	# keep the model centred on its feet / hooves
	var centre := Vector3((lo.x + hi.x) * 0.5, 0, (lo.z + hi.z) * 0.5) * scale
	norm.origin -= Vector3(centre.x, 0, centre.z)

	# --- sample clips ---------------------------------------------------------
	var rows: Array = []   # Array of Array[Transform3D]
	var clips := {}
	var anchors := {}
	for cid: String in def.clips:
		var c: Array = def.clips[cid]
		var aname := prefix + String(c[0])
		if not ap.has_animation(aname):
			push_error("%s: missing animation %s" % [key, aname])
			continue
		var length := ap.get_animation(aname).length
		var loop := LOOPS.has(cid)
		var n := maxi(2, int(round(length * FPS)))
		clips[cid] = {"start": rows.size(), "frames": n, "fps": float(n) / length if loop else float(n - 1) / length, "loop": loop}
		for f in n:
			var t := length * float(f) / float(n) if loop else length * float(f) / float(n - 1)
			sk.reset_bone_poses()
			_pose(ap, sk, aname, t, String(c[1]) if c.size() > 1 else "")
			rows.append(_frame_mats(sk, skel_xf, binds, norm))
			if f == 0 and cid == "ride":
				anchors["seat"] = _v3(norm * _bone_pos(sk, skel_xf, "Hips"))
			if f == 0 and cid == "idle" and key == "horse":
				anchors["saddle"] = _v3(norm * _bone_pos(sk, skel_xf, "Back"))
			if f == 0 and cid == "idle" and sk.find_bone("Weapon.R") >= 0:
				anchors["hand_r"] = _v3(norm * _bone_pos(sk, skel_xf, "Weapon.R"))

	# --- write the animation texture -------------------------------------------
	var img := Image.create_empty(binds.size() * 3, rows.size(), false, Image.FORMAT_RGBAF)
	for r in rows.size():
		var ms: Array = rows[r]
		for b in ms.size():
			var m: Transform3D = ms[b]
			for k in 3:
				img.set_pixel(b * 3 + k, r, Color(m.basis.x[k], m.basis.y[k], m.basis.z[k], m.origin[k]))
	ResourceSaver.save(img, OUT + key + "_anim.res", ResourceSaver.FLAG_COMPRESS)

	# --- meshes ------------------------------------------------------------------
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_CUSTOM0] = bones
	arrays[Mesh.ARRAY_CUSTOM1] = weights
	arrays[Mesh.ARRAY_INDEX] = idx
	var flags := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	# Box that holds every frame (the vertices themselves are in bind space).
	var box := AABB(Vector3(-1.2, 0, -1.2), Vector3(2.4, float(def.height) * 1.15, 2.4))
	if key == "horse":
		box = AABB(Vector3(-1.0, 0, -1.8), Vector3(2.0, 2.4, 3.6))
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
	mesh.custom_aabb = box
	ResourceSaver.save(mesh, OUT + key + ".res", ResourceSaver.FLAG_COMPRESS)
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, null, "", flags)
	im.generate_lods(25.0, 60.0, [])
	var lod_idx := idx
	for l in im.get_surface_lod_count(0):
		var li := im.get_surface_lod_indices(0, l)
		lod_idx = li
		if li.size() <= idx.size() / 4:
			break
	arrays[Mesh.ARRAY_INDEX] = lod_idx
	var lod := ArrayMesh.new()
	lod.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
	lod.custom_aabb = box
	ResourceSaver.save(lod, OUT + key + "_lod.res", ResourceSaver.FLAG_COMPRESS)

	meta[key] = {"bones": binds.size(), "rows": rows.size(), "clips": clips, "anchors": anchors, "height": def.height}
	print("%s: %d verts, %d tris (lod %d), %d bones, %d frames, scale %.3f, yaw %.0f" % [key, verts.size(), idx.size() / 3, lod_idx.size() / 3, binds.size(), rows.size(), scale, rad_to_deg(yaw)])
	inst.queue_free()


func _pose(ap: AnimationPlayer, sk: Skeleton3D, aname: String, t: float, override: String) -> void:
	ap.play(aname)
	ap.seek(t, true)
	ap.advance(0.0)
	if override == "ride":
		_ride_legs(sk)


## Sitting astride: thighs forward and apart, shins hanging down.
func _ride_legs(sk: Skeleton3D) -> void:
	for side in [["UpperLeg.L", "LowerLeg.L", 1.0], ["UpperLeg.R", "LowerLeg.R", -1.0]]:
		var th := sk.find_bone(side[0])
		var sh := sk.find_bone(side[1])
		if th < 0 or sh < 0:
			continue
		var g_th := sk.get_bone_global_pose(th)
		var g_sh := sk.get_bone_global_pose(sh)
		var fwd := _skel_dir(sk, Vector3(0, 0, 1))
		var side_ax := _skel_dir(sk, Vector3(1, 0, 0))
		var q := Basis(side_ax, deg_to_rad(-75.0)) * Basis(fwd, deg_to_rad(18.0 * float(side[2])))
		var n_th := Transform3D(q * g_th.basis, g_th.origin)
		sk.set_bone_global_pose(th, n_th)
		var shin_rot := Basis(side_ax, deg_to_rad(-5.0)) * Basis(fwd, deg_to_rad(8.0 * float(side[2])))
		var n_sh_origin := n_th * (g_th.affine_inverse() * g_sh.origin)
		sk.set_bone_global_pose(sh, Transform3D(shin_rot * g_sh.basis, n_sh_origin))


## A direction of the character (+Z forward, +X left) in skeleton space, assuming the
## model faces the foot direction.
func _skel_dir(sk: Skeleton3D, d: Vector3) -> Vector3:
	var f := sk.get_bone_global_rest(sk.find_bone("Foot.L_end")).origin - sk.get_bone_global_rest(sk.find_bone("Foot.L")).origin
	var up := (sk.get_bone_global_rest(sk.find_bone("Head")).origin - sk.get_bone_global_rest(sk.find_bone("Hips")).origin).normalized()
	f = (f - up * f.dot(up)).normalized()
	var left := up.cross(f).normalized()
	return (left * d.x + up * d.y + f * d.z).normalized()


func _bone_pos(sk: Skeleton3D, skel_xf: Transform3D, bname: String) -> Vector3:
	var b := sk.find_bone(bname)
	return skel_xf * sk.get_bone_global_pose(b).origin if b >= 0 else Vector3.ZERO


func _frame_mats(sk: Skeleton3D, skel_xf: Transform3D, binds: Array, norm: Transform3D) -> Array:
	var out := []
	for bd in binds:
		out.append(norm * skel_xf * sk.get_bone_global_pose(bd.bone) * (bd.pose as Transform3D))
	return out


func _skin(mats: Array, v: Vector3, bones: PackedFloat32Array, weights: PackedFloat32Array, i: int) -> Vector3:
	var p := Vector3.ZERO
	for k in 4:
		var w := weights[i * 4 + k]
		if w > 0.0:
			p += (mats[int(bones[i * 4 + k])] as Transform3D) * v * w
	return p


func _v3(v: Vector3) -> Array:
	return [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)]
