extends Node
## 主角手绘立绘资源约束测试：确保移植只裁透明边，不重采样、不引入半透明假像素。
## 运行：godot --headless --path . res://tests/player_art_test.tscn

var _failures: Array[String] = []


func _ready() -> void:
    var art := HeroArt.TEXTURE.get_image()
    var flash := HeroArt.FLASH_TEXTURE.get_image()
    _check(art != null and not art.is_empty(), "主角待机立绘可作为 Texture2D 加载")
    _check(flash != null and not flash.is_empty(), "受击白闪遮罩可作为 Texture2D 加载")
    if art == null or flash == null or art.is_empty() or flash.is_empty():
        _finish()
        return

    _check(art.get_size() == Vector2i(22, 38) and HeroArt.SIZE == Vector2(art.get_size()), "手绘立绘归一化为 22×38，共享尺寸与贴图一致")
    _check(flash.get_size() == art.get_size(), "白闪遮罩沿用立绘尺寸")
    _check(art.detect_alpha() != Image.ALPHA_NONE, "手绘立绘含真实透明通道")
    _check(art.get_used_rect() == Rect2i(0, 0, 22, 38), "内容紧贴四边：只裁掉了源画布透明留白")

    var opaque_pixels := 0
    var transparent_pixels := 0
    var binary_alpha := true
    var white_mask_matches := true
    var visible_colors := {}
    for y in art.get_height():
        for x in art.get_width():
            var pixel := art.get_pixel(x, y)
            var mask_pixel := flash.get_pixel(x, y)
            if not (is_zero_approx(pixel.a) or is_equal_approx(pixel.a, 1.0)):
                binary_alpha = false
            if not is_equal_approx(pixel.a, mask_pixel.a):
                white_mask_matches = false
            if pixel.a > 0.5:
                opaque_pixels += 1
                visible_colors[pixel.to_rgba32() >> 8] = true
                if mask_pixel.r < 0.999 or mask_pixel.g < 0.999 or mask_pixel.b < 0.999:
                    white_mask_matches = false
            elif pixel.a == 0.0:
                transparent_pixels += 1

    _check(binary_alpha, "手绘立绘只有全透明 / 全不透明像素，无抗锯齿混色")
    _check(opaque_pixels == 550 and transparent_pixels == 286, "源帧 2 的可见与透明像素数原样保留（550 / 286）")
    _check(visible_colors.size() == 31, "手绘立绘保留源帧 2 的 31 种可见颜色")
    _check(white_mask_matches, "受击白闪遮罩只把可见像素设为纯白，透明度与立绘逐像素一致")

    _check(HeroArt.tint_for_face(true) == HeroArt.DEVOUT_TINT and HeroArt.DEVOUT_TINT == Color.WHITE, "顺面保留原画本色（纯白调制）")
    var defiant := HeroArt.tint_for_face(false)
    _check(defiant == HeroArt.DEFIANT_TINT and defiant.r > defiant.g and is_equal_approx(defiant.a, 1.0), "逆面使用不同的暗红调制，换面仍有清晰外观区分")
    _check(HeroArt.FALLEN_TINT.r < 1.0 and HeroArt.FALLEN_TINT.g < 1.0, "倒地状态压暗立绘")
    _finish()


func _check(cond: bool, label: String) -> void:
    print(("[PASS] " if cond else "[FAIL] ") + label)
    if not cond:
        _failures.append(label)


func _finish() -> void:
    if _failures.is_empty():
        print("PLAYER_ART_TEST_OK")
        get_tree().quit(0)
    else:
        print("PLAYER_ART_TEST_FAILED: ", _failures)
        get_tree().quit(1)
