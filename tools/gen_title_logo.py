"""生成《祭品》主界面的硬边像素标题 Logo（assets/ui/title_logo.png）。

使用 NotoSerifSC-VF.ttf（衬线粗体）做基底，量化为无抗锯齿的硬边像素，
叠加上高光、骨白主体、旧金/暗铜底影、1px 硬黑描边和极克制的裂痕/缺口细节。
"""

from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
OUT_PATH = ROOT / "assets" / "ui" / "title_logo.png"
FONT_PATH = Path(r"C:\Windows\Fonts\NotoSerifSC-VF.ttf")


def load_serif_font(size: int) -> ImageFont.FreeTypeFont:
    font = ImageFont.truetype(str(FONT_PATH), size=size)
    # 可变字体尽量拉到粗体字重，让字形在低像素分辨率下有足够分量
    try:
        axes = font.get_variation_axes()
        values = []
        for ax in axes:
            name = ax.get("name", b"").decode("utf-8", errors="ignore").lower()
            if "weight" in name or "wght" in name:
                values.append(min(ax["maximum"], max(ax["minimum"], 800)))
            else:
                values.append(ax["default"])
        font.set_variation_by_axes(values)
    except Exception:
        pass
    return font


def build_logo() -> None:
    OUT_PATH.parent.mkdir(parents=True, exist_ok=True)

    # 先按 1x 像素目标画布绘制（两个字各占约 46x46 像素，加中间间距）
    w, h = 152, 60
    mask_img = Image.new("L", (w, h), 0)
    draw = ImageDraw.Draw(mask_img)
    font = load_serif_font(46)

    chars = ["祭", "品"]
    positions = []
    # 测量两字宽高并留出舒展的仪式感字距
    gap = 20
    metrics = []
    for ch in chars:
        bbox = draw.textbbox((0, 0), ch, font=font)
        cw = bbox[2] - bbox[0]
        ch_h = bbox[3] - bbox[1]
        metrics.append((bbox, cw, ch_h))
    total_w = metrics[0][1] + gap + metrics[1][1]
    cur_x = (w - total_w) // 2
    max_h = max(metrics[0][2], metrics[1][2])
    base_top = (h - max_h) // 2 - 1

    for ch, (bbox, cw, ch_h) in zip(chars, metrics):
        tx = cur_x - bbox[0]
        ty = base_top - bbox[1] + (max_h - ch_h) // 2
        draw.text((tx, ty), ch, font=font, fill=255)
        positions.append((cur_x, base_top, cw, ch_h))
        cur_x += cw + gap

    # 硬边二值化（去掉模糊灰边，保证纯像素锐利度）
    px_mask = mask_img.load()
    solid = [[px_mask[x, y] >= 112 for x in range(w)] for y in range(h)]

    # 极克制的“刻痕/风化”缺口：只在笔画边缘敲掉少数像素，增强手工雕刻与邪教朋克质感
    chips = [
        (positions[0][0] + 6, positions[0][1] + 10),
        (positions[0][0] + 22, positions[0][1] + 28),
        (positions[1][0] + 14, positions[1][1] + 7),
        (positions[1][0] + 31, positions[1][1] + 34),
    ]
    for cx, cy in chips:
        if 0 <= cx < w and 0 <= cy < h:
            solid[cy][cx] = False

    # 找出整个字的垂直范围用于轻微明暗过渡
    ys = [y for y in range(h) for x in range(w) if solid[y][x]]
    y_min, y_max = min(ys), max(ys)
    span = max(1, y_max - y_min)

    # 配色（严格克制的邪教朋克调色板）
    OUTLINE = (9, 7, 8, 255)
    SHADOW_DEEP = (46, 32, 18, 255)
    GOLD_SHADOW = (146, 106, 42, 255)
    BONE_HIGHLIGHT = (248, 240, 224, 255)
    BONE_MAIN = (232, 219, 195, 255)
    BONE_MID = (206, 190, 162, 255)
    CRIMSON_DOT = (196, 56, 52, 255)

    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = out.load()

    # 第 1 层：1px 硬黑外描边 + 2px 右下暗铜底影（立体感，不发虚）
    for y in range(h):
        for x in range(w):
            if solid[y][x]:
                if y + 2 < h and x + 1 < w and not solid[y + 2][x + 1]:
                    px[x + 1, y + 2] = SHADOW_DEEP
                if y + 1 < h and not solid[y + 1][x]:
                    px[x, y + 1] = GOLD_SHADOW

    for y in range(h):
        for x in range(w):
            if not solid[y][x]:
                # 4 邻域描边
                has_nb = False
                for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < w and 0 <= ny < h and solid[ny][nx]:
                        has_nb = True
                        break
                if has_nb and px[x, y][3] == 0:
                    px[x, y] = OUTLINE

    # 第 2 层：字面填充（顶部 1px 骨白高光 + 中部骨白 + 下沿微暗暖灰）
    for y in range(h):
        t = (y - y_min) / span
        for x in range(w):
            if not solid[y][x]:
                continue
            top_empty = (y == 0) or (not solid[y - 1][x])
            bot_empty = (y == h - 1) or (not solid[y + 1][x])
            if top_empty:
                px[x, y] = BONE_HIGHLIGHT
            elif bot_empty and t > 0.35:
                px[x, y] = BONE_MID
            elif t < 0.55:
                px[x, y] = BONE_MAIN
            else:
                px[x, y] = BONE_MID

    # 第 3 层：极克制的仪式细节——两字正中的一根细小旧金/绯红裂点菱形
    mid_x = w // 2
    mid_y = (y_min + y_max) // 2 + 1
    for dx, dy, col in [
        (0, -3, (212, 162, 70, 220)),
        (0, -2, (212, 162, 70, 240)),
        (-1, 0, (146, 106, 42, 230)),
        (0, 0, CRIMSON_DOT),
        (1, 0, (146, 106, 42, 230)),
        (0, 2, (212, 162, 70, 240)),
        (0, 3, (212, 162, 70, 220)),
    ]:
        px[mid_x + dx, mid_y + dy] = col

    out.save(OUT_PATH)
    print(f"Saved {OUT_PATH} ({out.size[0]}x{out.size[1]})")


if __name__ == "__main__":
    build_logo()
