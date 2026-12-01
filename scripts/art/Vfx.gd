class_name Vfx
extends RefCounted
## 特效工具集。
## 全部基于 assets/art/fx_*.png 独立贴图 + 叠加混合，动画参数在关卡里推进，
## 所以特效强度可以逐帧调，不需要重烘焙素材。

# ---------------------------------------------------------------- 贴图精灵


static func sprite(parent: Node, id: String, pos: Vector2, size_px: float,
		z: int = 0) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = ArtAssets.tex(id)
	if s.texture != null:
		var w: float = maxf(float(s.texture.get_width()), 1.0)
		s.scale = Vector2.ONE * (size_px / w)
	s.position = pos
	s.z_index = z
	parent.add_child(s)
	return s


static func additive(parent: Node, id: String, pos: Vector2, size_px: float,
		color: Color, z: int = 0) -> Sprite2D:
	var s := sprite(parent, id, pos, size_px, z)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	s.material = mat
	s.modulate = color
	return s


## 柔光晕：太阳、灯光、指尖红光都用它
static func glow(parent: Node, pos: Vector2, size_px: float, color: Color,
		z: int = 0) -> Sprite2D:
	return additive(parent, ArtAssets.FX_GLOW, pos, size_px, color, z)


## 放射光线：叠在太阳后面，靠旋转与呼吸动
static func rays(parent: Node, pos: Vector2, size_px: float, color: Color,
		z: int = 0) -> Sprite2D:
	return additive(parent, ArtAssets.FX_RAYS, pos, size_px, color, z)


## 地表投影：压扁的暗柔光
static func shadow(parent: Node, pos: Vector2, size: Vector2, alpha: float = 0.16,
		z: int = -1) -> Sprite2D:
	var s := sprite(parent, ArtAssets.FX_GLOW, pos, 256.0, z)
	s.scale = Vector2(size.x / 256.0, size.y / 256.0)
	s.modulate = Color(0.30, 0.21, 0.14, alpha)
	return s


# ---------------------------------------------------------------- 粒子

## 上浮的金色尘埃 / 光点。area 以画布坐标给出。
static func motes(parent: Node, area: Rect2, amount: int, color: Color,
		rise: float = -10.0, size: Vector2 = Vector2(0.10, 0.30)) -> GPUParticles2D:
	var p := GPUParticles2D.new()
	p.texture = ArtAssets.tex(ArtAssets.FX_SPARK)
	p.amount = amount
	p.lifetime = 7.0
	p.preprocess = 4.0
	p.position = area.get_center()
	p.z_index = 5

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(area.size.x * 0.5, area.size.y * 0.5, 0.0)
	pm.direction = Vector3(0.0, -1.0, 0.0)
	pm.spread = 26.0
	pm.initial_velocity_min = 3.0
	pm.initial_velocity_max = 14.0
	pm.gravity = Vector3(0.0, rise, 0.0)
	pm.scale_min = size.x
	pm.scale_max = size.y
	pm.color = color

	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.0))
	g.set_color(1, Color(1, 1, 1, 0.0))
	g.add_point(0.25, Color(1, 1, 1, 1.0))
	g.add_point(0.72, Color(1, 1, 1, 0.85))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt

	p.process_material = pm
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.material = mat
	p.visibility_rect = Rect2(-area.size * 1.5, area.size * 3.0)
	parent.add_child(p)
	return p


# ---------------------------------------------------------------- 文字


## 带柔光衬底的中英文字：任何底色上都读得清。
static func text(ci: CanvasItem, center: Vector2, s: String, size: int, col: Color,
		halo: Color = Color(1.0, 0.99, 0.96, 0.7), outline: int = 8) -> void:
	var f := Fonts.story()
	var w: float = f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var pos := Vector2(center.x - w * 0.5, center.y + float(size) * 0.36)
	if outline > 0:
		ci.draw_string_outline(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, halo)
	ci.draw_string(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


static func text_at(ci: CanvasItem, pos: Vector2, s: String, size: int, col: Color) -> void:
	ci.draw_string(Fonts.story(), pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


static func measure(s: String, size: int) -> float:
	return Fonts.story().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


# ---------------------------------------------------------------- 曲线


## 0..1 的柔和呼吸（sin 去负半轴）
static func breathe(t: float, hz: float, phase: float = 0.0) -> float:
	return 0.5 + 0.5 * sin(t * TAU * hz + phase)


## 进场用的回弹：0 -> 1，末端轻微过冲
static func pop_in(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	var c1 := 1.70158
	var c3 := c1 + 1.0
	return 1.0 + c3 * pow(k - 1.0, 3.0) + c1 * pow(k - 1.0, 2.0)


## 0..1 的 S 曲线：首尾速度都为 0。
## 位移与淡出必须走它 —— 线性插值在开头和结尾都是「硬起硬停」，看起来就是卡顿。
static func smooth01(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	return k * k * (3.0 - 2.0 * k)


## 0..1 的快出慢收：进场、弹出用（起步快，落点稳）
static func ease_out(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	return 1.0 - pow(1.0 - k, 3.0)


## 0..1 的慢起快收：离场、掉落用（起步轻，末端加速）
static func ease_in(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	return k * k * k


## 与帧率无关的指数平滑系数：60fps 与 144fps 下收敛速度一致。
## speed 越大跟得越紧（16 ≈ 0.15s 到位，8 ≈ 0.3s）。
static func follow(delta: float, speed: float) -> float:
	return 1.0 - exp(-maxf(delta, 0.0) * maxf(speed, 0.001))
