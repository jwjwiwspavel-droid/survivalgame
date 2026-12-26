extends RefCounted
## Геометрия тела зомби: в какую часть попала пуля, культи на месте оторванных
## конечностей и высота земли под ногами.

const MeshKit := preload("res://scripts/meshkit.gd")
const ZombieLook := preload("res://scripts/zombie_look.gd")

# конечности: сустав целиком и нижняя половина
const LIMBS := [["armL", "elbowL"], ["armR", "elbowR"], ["legL", "kneeL"], ["legR", "kneeR"]]

static var _stump: ArrayMesh


## Высота видимой поверхности: тротуары выше дороги и дворов.
static func ground_height(p: Vector3) -> float:
	var ax := absf(p.x)
	var az := absf(p.z)
	if (ax > 4.0 and ax < 6.5 and az > 5.0) or (az > 4.0 and az < 6.5 and ax > 5.0):
		return 0.2
	return 0.045


static func stump_mesh() -> ArrayMesh:
	if _stump == null:
		var k := MeshKit.new()
		k.ball(Vector3.ZERO, Vector3(1.05, 0.55, 1.05), Color(0.33, 0.02, 0.025), 10, 6)
		k.ball(Vector3(0.2, -0.3, -0.15), Vector3(0.65, 0.5, 0.65), Color(0.5, 0.06, 0.06), 8, 5)
		k.tube(Vector3(0, 0, 0), Vector3(0.1, -1.25, 0.05), 0.34, 0.22, Color(0.82, 0.78, 0.64), 7)
		k.mottle(0.5)
		_stump = k.build(ZombieLook.material())
	return _stump


## Что пробивает луч пули: "head", "body" или номер конечности * 2 + (0 — вся, 1 — нижняя часть).
## Возвращает -1 для туловища, -2 для головы.
static func hit_part(pivots: Dictionary, dims: Dictionary, severed: int, at: Vector3, dir: Vector3, k: float) -> int:
	var from := at - dir * 0.8
	var to := at + dir * 0.9
	var best := -1
	var best_d := INF
	var chest: Node3D = pivots["chest"]
	var hips: Node3D = pivots["hips"]
	var head: Node3D = pivots["head"]
	var segs := []
	var hc: Vector3 = head.global_transform * Vector3(0, float(dims["head_r"]), 0)
	segs.append([-2, hc, hc + Vector3(0, 0.01, 0), float(dims["head_r"]) * 1.2])
	segs.append([-1, hips.global_position, chest.global_transform * Vector3(0, float(dims["chest"]) * 0.8, 0), (float(dims["ww"]) + float(dims["cw"])) * 0.5])
	var hip: float = dims["hip"]
	var thigh: float = dims["thigh"]
	for i in 4:
		var level := (severed >> (i * 2)) & 3
		if level == 2:
			continue
		var top: Node3D = pivots[LIMBS[i][0]]
		var mid: Node3D = pivots[LIMBS[i][1]]
		var arm := i < 2
		var r: float = float(dims["arm_r"]) * 1.9 if arm else float(dims["leg_r"]) * 1.35
		segs.append([i * 2, top.global_position, mid.global_position, r])
		if level == 0:
			var ln: float = float(dims["fore"]) + float(dims["arm_r"]) * 2.5 if arm else hip - thigh
			segs.append([i * 2 + 1, mid.global_position, mid.global_transform * Vector3(0, -ln, 0), r * 0.95])
	for s in segs:
		var pts := Geometry3D.get_closest_points_between_segments(from, to, s[1], s[2])
		if pts[0].distance_to(pts[1]) > float(s[3]) * k:
			continue
		# из всего, что на пути пули, берём то, что ближе к стрелку
		var d: float = from.distance_to(pts[0]) - float(s[3]) * k * 0.5
		if d < best_d:
			best_d = d
			best = s[0]
	return best
