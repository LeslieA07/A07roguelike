extends RefCounted
class_name HeroArt
## 主角像素立绘的共享绘制参数。战斗与大厅都从同一张原画取样，避免两处外观漂移。
## 归一化资源为 22×38（只裁透明边、未缩放），原点在脚底中心，原画朝右。

const TEXTURE: Texture2D = preload("res://assets/sprites/player/hero_idle.png")
const FLASH_TEXTURE: Texture2D = preload("res://assets/sprites/player/hero_idle_flash.png")
const SIZE := Vector2(22.0, 38.0)

## 顺面保留手绘原色；逆面用暗红调区分形态，不另画或改写源像素。
const DEVOUT_TINT := Color(1.0, 1.0, 1.0, 1.0)
const DEFIANT_TINT := Color(1.0, 0.56, 0.52, 1.0)
const FALLEN_TINT := Color(0.57, 0.53, 0.56, 1.0)


static func tint_for_face(devout: bool) -> Color:
    return DEVOUT_TINT if devout else DEFIANT_TINT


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
