extends RefCounted
class_name HeroArt
## 主角像素立绘与分层动作资源的共享绘制入口。
## 战斗与大厅都从同一套资源取样，避免两处外观漂移。
## 归一化母版为 22×38（只裁透明边、未缩放），原点在脚底中心，原画朝右。
## 若 assets/sprites/player/anim/ 存在打包后的精灵表与 manifest.json，
## draw_body / draw_weapon_layer 会自动切换到逐帧像素动画，否则回退到母版。

const TEXTURE: Texture2D = preload("res://assets/sprites/player/hero_idle.png")
const FLASH_TEXTURE: Texture2D = preload("res://assets/sprites/player/hero_idle_flash.png")
const SIZE := Vector2(22.0, 38.0)

const ANIM_DIR := "res://assets/sprites/player/anim"
const MANIFEST_PATH := "res://assets/sprites/player/anim/manifest.json"

## 顺面保留手绘原色；逆面用暗红调区分形态，不另画或改写源像素。
const DEVOUT_TINT := Color(1.0, 1.0, 1.0, 1.0)
const DEFIANT_TINT := Color(1.0, 0.56, 0.52, 1.0)
const FALLEN_TINT := Color(0.57, 0.53, 0.56, 1.0)

static var _anim_loaded: bool = false
static var _manifest: Dictionary = {}
static var _sheet_cache: Dictionary = {}


static func tint_for_face(devout: bool) -> Color:
    return DEVOUT_TINT if devout else DEFIANT_TINT


static func ensure_anim_loaded() -> void:
    if _anim_loaded:
        return
    reload_anim_manifest(MANIFEST_PATH)


static func reload_anim_manifest(manifest_path: String = MANIFEST_PATH) -> void:
    _anim_loaded = true
    _manifest = {}
    _sheet_cache = {}
    if not FileAccess.file_exists(manifest_path):
        return
    var text := FileAccess.get_file_as_string(manifest_path)
    var parsed: Variant = JSON.parse_string(text)
    if typeof(parsed) == TYPE_DICTIONARY:
        load_anim_manifest_dict(parsed as Dictionary)


static func load_anim_manifest_dict(data: Dictionary) -> void:
    _anim_loaded = true
    _manifest = data.duplicate(true)
    _sheet_cache = {}


static func clip_meta(layer_key: String, clip: StringName) -> Dictionary:
    ensure_anim_loaded()
    var layers: Variant = _manifest.get("layers", {})
    if typeof(layers) != TYPE_DICTIONARY:
        return {}
    var layer_dict: Variant = (layers as Dictionary).get(layer_key, {})
    if typeof(layer_dict) != TYPE_DICTIONARY:
        return {}
    var entry: Variant = (layer_dict as Dictionary).get(String(clip), {})
    if typeof(entry) != TYPE_DICTIONARY:
        return {}
    return entry as Dictionary


static func has_sheet(layer_key: String, clip: StringName) -> bool:
    return _resolve_sheet(layer_key, clip, false) != null


static func _resolve_sheet(layer_key: String, clip: StringName, flash: bool) -> Texture2D:
    ensure_anim_loaded()
    var cache_key := "%s:%s:%s" % [layer_key, String(clip), "flash" if flash else "base"]
    if _sheet_cache.has(cache_key):
        return _sheet_cache[cache_key] as Texture2D

    var meta := clip_meta(layer_key, clip)
    var rel_path := ""
    if flash:
        rel_path = str(meta.get("flash_sheet", ""))
    else:
        rel_path = str(meta.get("sheet", ""))
    if rel_path == "":
        var suffix := "_flash.png" if flash else ".png"
        rel_path = "%s/%s_%s%s" % [ANIM_DIR, layer_key, String(clip), suffix]
    elif not rel_path.begins_with("res://"):
        rel_path = "%s/%s" % [ANIM_DIR, rel_path]

    var tex: Texture2D = null
    if ResourceLoader.exists(rel_path):
        var loaded := ResourceLoader.load(rel_path)
        if loaded is Texture2D:
            tex = loaded as Texture2D
    _sheet_cache[cache_key] = tex
    return tex


static func draw_standing(canvas: CanvasItem, facing: int, feet: Vector2, tint: Color, hit_flash: bool = false) -> void:
    ## feet 是屏幕上的脚底中心（含蓄力抖动或大厅呼吸偏移）；仅水平镜像，不缩放、不插值。
    var direction := -1.0 if facing < 0 else 1.0
    canvas.draw_set_transform(feet, 0.0, Vector2(direction, 1.0))
    canvas.draw_texture_rect(
        FLASH_TEXTURE if hit_flash else TEXTURE,
        Rect2(-SIZE.x * 0.5, -SIZE.y, SIZE.x, SIZE.y),
        false,
        tint
    )
    canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func draw_body(canvas: CanvasItem, anim: HeroAnim, facing: int, feet: Vector2, tint: Color, hit_flash: bool = false) -> bool:
    ## 绘制主角身体层：优先使用 assets/sprites/player/anim/ 下的逐帧精灵表，
    ## 若该动作尚未提供美术帧，则回退到母版 + 整像素跑跳偏移。返回值表示是否命中外部精灵表。
    var tex := _resolve_sheet("body", anim.body_clip, hit_flash)
    if tex == null and hit_flash:
        tex = _resolve_sheet("body", anim.body_clip, false)
    if tex == null:
        draw_standing(canvas, facing, feet + anim.body_offset_px(), tint, hit_flash)
        return false

    _draw_sheet_frame(canvas, tex, clip_meta("body", anim.body_clip), anim.body_frame, facing, feet, tint)
    return true


static func draw_weapon_layer(canvas: CanvasItem, anim: HeroAnim, facing: int, feet: Vector2, tint: Color, hit_flash: bool = false) -> bool:
    ## 绘制外部像素武器层（weapon_axe_<clip>.png / weapon_dual_<clip>.png）。
    ## 若未提供该武器的像素序列帧，返回 false 交由调用方走程序武器绘制。
    var layer_key := "weapon_" + String(anim.weapon_set)
    var tex := _resolve_sheet(layer_key, anim.weapon_clip, hit_flash)
    if tex == null and hit_flash:
        tex = _resolve_sheet(layer_key, anim.weapon_clip, false)
    if tex == null:
        return false

    _draw_sheet_frame(canvas, tex, clip_meta(layer_key, anim.weapon_clip), anim.weapon_frame, facing, feet, tint)
    return true


static func _draw_sheet_frame(
    canvas: CanvasItem,
    tex: Texture2D,
    meta: Dictionary,
    frame_idx: int,
    facing: int,
    feet: Vector2,
    tint: Color
) -> void:
    var tex_size := tex.get_size()
    var frame_count := maxi(int(meta.get("frames", 1)), 1)
    var fw := float(meta.get("frame_width", tex_size.x / float(frame_count)))
    var fh := float(meta.get("frame_height", tex_size.y))
    var anchor_x := float(meta.get("foot_x", fw * 0.5))
    var anchor_y := float(meta.get("foot_y", fh))
    var idx := posmod(frame_idx, frame_count)
    var src := Rect2(float(idx) * fw, 0.0, fw, fh)
    var dst := Rect2(-anchor_x, -anchor_y, fw, fh)
    var direction := -1.0 if facing < 0 else 1.0
    canvas.draw_set_transform(feet, 0.0, Vector2(direction, 1.0))
    canvas.draw_texture_rect_region(tex, dst, src, tint)
    canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
