"""生成《祭品》邪教朋克像素 UI 素材（assets/ui/icon_*.png 与九宫格边框素材）。

全部素材为无抗锯齿的硬边像素图，方便直接用于 480x270 视口，也可随时在 Aseprite 中打开精修。
"""

from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "assets" / "ui"


def render_grid(rows: list[str], palette: dict[str, tuple[int, int, int, int]]) -> Image.Image:
    h = len(rows)
    w = len(rows[0])
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = img.load()
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch in palette:
                px[x, y] = palette[ch]
    return img


def build_assets() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    # 1. 圣骸心（血量图标 9x9）
    heart_pal = {
        "o": (22, 14, 14, 255),
        "d": (132, 34, 34, 255),
        "r": (204, 58, 52, 255),
        "h": (248, 168, 146, 255),
        "g": (232, 184, 86, 255),
    }
    heart_rows = [
        ".oo...oo.",
        "oHro.orro".replace("H", "h"),
        "ohrrgrrdo",
        "orrrgrrdo",
        "orrrdrrdo",
        ".orrdrdo.",
        "..orrdo..",
        "...odo...",
        "....o....",
    ]
    render_grid(heart_rows, heart_pal).save(OUT_DIR / "icon_heart.png")

    # 2. 祭品/焚值香炉（10x12）
    incense_pal = {
        "o": (20, 15, 12, 255),
        "s": (196, 178, 148, 170),
        "f": (248, 214, 124, 255),
        "g": (212, 164, 72, 255),
        "b": (138, 102, 52, 255),
        "d": (84, 62, 38, 255),
    }
    incense_rows = [
        "...s..s...",
        "..s....s..",
        "...f..f...",
        "..of..fo..",
        "..og..go..",
        ".ooggggoo.",
        "ooggbbggoo",
        ".obbbbbbo.",
        ".obddddbo.",
        "..oddddo..",
        "..oo..oo..",
        ".ooo..ooo.",
    ]
    render_grid(incense_rows, incense_pal).save(OUT_DIR / "icon_incense.png")

    # 3. 灵媒晶/魂烛（10x12）
    media_pal = {
        "o": (14, 22, 28, 255),
        "w": (224, 250, 255, 255),
        "c": (146, 218, 232, 255),
        "m": (86, 164, 186, 255),
        "d": (44, 96, 118, 255),
    }
    media_rows = [
        "....oo....",
        "...owwo...",
        "..owccwo..",
        "..occcmo..",
        ".owcccmmo.",
        ".occcmmmo.",
        ".occmmdmo.",
        "..ommdmo..",
        "..omdddo..",
        "...oddo...",
        "....oo....",
        "..........",
    ]
    render_grid(media_rows, media_pal).save(OUT_DIR / "icon_spirit_media.png")

    # 4. 顺面技能：杖芒贯穿（14x14）
    devout_pal = {
        "o": (22, 16, 12, 255),
        "w": (255, 246, 214, 255),
        "y": (244, 200, 96, 255),
        "g": (196, 138, 52, 255),
        "b": (118, 82, 42, 255),
    }
    devout_rows = [
        "..........oo..",
        ".........owyo.",
        "........owwyo.",
        ".......owyygo.",
        "......owyygo..",
        "....oowyygo...",
        "...owwyygo....",
        "..owyybgo.....",
        "...ooobgo.....",
        "....obbo......",
        "...obbo.......",
        "..obbo........",
        ".obbo.........",
        "..oo..........",
    ]
    render_grid(devout_rows, devout_pal).save(OUT_DIR / "icon_skill_devout.png")

    # 5. 逆面技能：双刃旋刃（14x14）
    defiant_pal = {
        "o": (24, 12, 14, 255),
        "w": (255, 232, 218, 255),
        "r": (236, 92, 68, 255),
        "d": (152, 38, 34, 255),
        "s": (184, 194, 206, 255),
    }
    defiant_rows = [
        "....ooooo.....",
        "..oorrrwwoo...",
        ".orrddoowwro..",
        ".ordo....owro.",
        "ordo..oo..orro",
        "oro..oswo..odo",
        "oo..ossswo..oo",
        "oo..owssso..oo",
        "odo..owso..oro",
        "orro..oo..ordo",
        ".orwo....odro.",
        "..orwwooodro..",
        "...oowwrrro...",
        ".....ooooo....",
    ]
    render_grid(defiant_rows, defiant_pal).save(OUT_DIR / "icon_skill_defiant.png")

    # 6. 迷你遗物图标（10x10，按类型区分轮廓）
    # 恩典：鎏金十字印
    grace_pal = {"o": (22, 16, 10, 255), "w": (255, 240, 190, 255), "g": (236, 188, 86, 255), "d": (146, 104, 40, 255)}
    grace_rows = [
        "...oooo...",
        "...owgo...",
        "...ogdo...",
        "oooogdoooo",
        "owggggggdo",
        "ogddggdddo",
        "oooogdoooo",
        "...ogdo...",
        "...oddo...",
        "...oooo...",
    ]
    render_grid(grace_rows, grace_pal).save(OUT_DIR / "icon_relic_grace.png")

    # 妄念：猩红弯刃
    delusion_pal = {"o": (24, 12, 12, 255), "w": (255, 214, 196, 255), "r": (236, 98, 76, 255), "d": (144, 40, 36, 255)}
    delusion_rows = [
        ".....oooo.",
        "...oowrrro",
        "..owrrdddo",
        ".owrdoooo.",
        ".orwo.....",
        "orrdo.....",
        "ordo..oo..",
        "oddo.orro.",
        ".oo..oddo.",
        "......oo..",
    ]
    render_grid(delusion_rows, delusion_pal).save(OUT_DIR / "icon_relic_delusion.png")

    # 一体：青银双环
    unity_pal = {"o": (14, 22, 28, 255), "w": (226, 248, 255, 255), "c": (136, 206, 232, 255), "d": (68, 124, 152, 255)}
    unity_rows = [
        "..oooooo..",
        ".owccccdo.",
        "owcoooocdo",
        "oco.oo.odo",
        "ocoowwooco",
        "ocooccooco",
        "odo.oo.odo",
        "odcoooocdo",
        ".odccccdo.",
        "..oooooo..",
    ]
    render_grid(unity_rows, unity_pal).save(OUT_DIR / "icon_relic_unity.png")

    # 诅咒：紫红裂纹晦印
    curse_pal = {"o": (20, 10, 18, 255), "w": (246, 196, 222, 255), "p": (214, 96, 148, 255), "d": (122, 42, 82, 255)}
    curse_rows = [
        "..oooooo..",
        ".opwpppdo.",
        "opwpooppdo",
        "oppo..oddo",
        "opo.ww.odo",
        "opo.pp.odo",
        "oddo..oppo",
        "odppoopppo",
        ".odppppdo.",
        "..oooooo..",
    ]
    render_grid(curse_rows, curse_pal).save(OUT_DIR / "icon_relic_curse.png")

    # 补给：药草/圣水瓶
    supply_pal = {"o": (14, 22, 14, 255), "w": (224, 250, 218, 255), "g": (146, 212, 138, 255), "d": (74, 132, 72, 255)}
    supply_rows = [
        "...oooo...",
        "...owgo...",
        "..ooggdo..",
        ".owggggdo.",
        "owggwwggdo",
        "ogggwwggdo",
        "ogggggggdo",
        ".ogddddgo.",
        "..oddddo..",
        "...oooo...",
    ]
    render_grid(supply_rows, supply_pal).save(OUT_DIR / "icon_relic_supply.png")

    # 7. 九宫格边框参考素材（24x24）：祭坛暗铜铆钉框 / 晦龛裂纹框
    def make_frame(bg, border, highlight, rivet, crack=None) -> Image.Image:
        img = Image.new("RGBA", (24, 24), (0, 0, 0, 0))
        px = img.load()
        for y in range(24):
            for x in range(24):
                # 四角切掉 1px 形成硬朗像素切角
                if (x in (0, 23)) and (y in (0, 23)):
                    continue
                if x in (0, 23) or y in (0, 23):
                    px[x, y] = border
                elif y == 1 and 1 <= x <= 22:
                    px[x, y] = highlight
                elif x in (2, 21) and y in (2, 21):
                    px[x, y] = rivet
                else:
                    px[x, y] = bg
        if crack is not None:
            for cx, cy in [(6, 0), (7, 1), (17, 23), (16, 22), (0, 11), (1, 12)]:
                px[cx, cy] = crack
        return img

    make_frame(
        bg=(16, 13, 12, 248),
        border=(142, 112, 76, 240),
        highlight=(242, 198, 118, 230),
        rivet=(214, 170, 92, 255),
    ).save(OUT_DIR / "frame_altar.png")

    make_frame(
        bg=(14, 10, 14, 250),
        border=(198, 98, 144, 230),
        highlight=(234, 132, 176, 235),
        rivet=(220, 112, 158, 255),
        crack=(28, 14, 24, 255),
    ).save(OUT_DIR / "frame_curse.png")

    print("Generated cult-punk pixel UI assets in:", OUT_DIR)


if __name__ == "__main__":
    build_assets()
