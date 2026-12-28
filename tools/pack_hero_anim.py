#!/usr/bin/env python3
"""
将 Aseprite / Pixelorama 导出的主角散帧序列打包为 Godot 像素精灵表与 manifest.json。

目录约定（默认 --input art/source/exports）：
  art/source/exports/
    body/
      idle/01.png 02.png ...
      run/01.png 02.png ...
      jump_up/01.png ...
      jump_fall/01.png ...
    weapon_axe/
      idle/01.png ...
      run/01.png ...
      attack_light/01.png ...
      attack_heavy/01.png ...
    weapon_dual/
      idle/01.png ...
      run/01.png ...
      attack_light/01.png ...
      attack_heavy/01.png ...

输出到 assets/sprites/player/anim/：
  - <layer>_<clip>.png（横向精灵表，不重采样）
  - <layer>_<clip>_flash.png（逐像素对齐的受击纯白遮罩）
  - manifest.json（供 scripts/hero_art.gd 与 scripts/hero_anim.gd 自动读取）
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Dict, List, Tuple

try:
    from PIL import Image
except ImportError as exc:
    raise SystemExit("需要 Pillow：pip install pillow") from exc


DEFAULT_CLIP_CONFIG: Dict[str, Tuple[float, bool]] = {
    "idle": (6.0, True),
    "run": (10.0, True),
    "jump_up": (10.0, False),
    "jump_fall": (10.0, True),
    "dash": (16.0, False),
    "hurt": (12.0, False),
    "dead": (6.0, False),
    "charge": (10.0, True),
    "attack_light": (16.0, False),
    "attack_heavy": (14.0, False),
    "block": (8.0, True),
    "parry": (16.0, False),
    "skill": (14.0, False),
}

VALID_LAYERS = ("body", "weapon_axe", "weapon_dual")


def validate_binary_alpha(img: Image.Image, path: Path) -> None:
    alpha = img.getchannel("A")
    bad = [v for v in set(alpha.getdata()) if v not in (0, 255)]
    if bad:
        raise ValueError(
            f"{path} 存在非二值透明像素（alpha={bad[:5]}），请检查导出是否误开抗锯齿或半透明画笔"
        )


def make_flash_image(sheet: Image.Image) -> Image.Image:
    flash = Image.new("RGBA", sheet.size, (0, 0, 0, 0))
    src = sheet.load()
    dst = flash.load()
    w, h = sheet.size
    for y in range(h):
        for x in range(w):
            a = src[x, y][3]
            if a > 0:
                dst[x, y] = (255, 255, 255, a)
    return flash


def pack_clip(
    frame_paths: List[Path],
    out_sheet: Path,
    out_flash: Path,
    clip_name: str,
    strict_alpha: bool,
    trim_common_box: bool,
) -> Dict[str, object]:
    frames: List[Image.Image] = []
    for p in frame_paths:
        img = Image.open(p).convert("RGBA")
        if strict_alpha:
            validate_binary_alpha(img, p)
        frames.append(img)

    base_size = frames[0].size
    for p, img in zip(frame_paths, frames):
        if img.size != base_size:
            raise ValueError(f"{p} 尺寸 {img.size} 与首帧 {base_size} 不一致")

    if trim_common_box:
        bboxes = [im.getbbox() for im in frames if im.getbbox() is not None]
        if bboxes:
            left = min(b[0] for b in bboxes)
            top = min(b[1] for b in bboxes)
            right = max(b[2] for b in bboxes)
            bottom = max(b[3] for b in bboxes)
            frames = [im.crop((left, top, right, bottom)) for im in frames]

    fw, fh = frames[0].size
    sheet = Image.new("RGBA", (fw * len(frames), fh), (0, 0, 0, 0))
    for i, im in enumerate(frames):
        sheet.paste(im, (i * fw, 0))

    out_sheet.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out_sheet, "PNG")
    make_flash_image(sheet).save(out_flash, "PNG")

    fps, loop = DEFAULT_CLIP_CONFIG.get(clip_name, (10.0, True))
    return {
        "sheet": out_sheet.name,
        "flash_sheet": out_flash.name,
        "frames": len(frames),
        "frame_width": fw,
        "frame_height": fh,
        "foot_x": fw / 2.0,
        "foot_y": float(fh),
        "fps": fps,
        "loop": loop,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="打包主角分层像素动画精灵表与 manifest.json")
    parser.add_argument("--input", default="art/source/exports", help="散帧输入根目录")
    parser.add_argument("--output", default="assets/sprites/player/anim", help="精灵表输出目录")
    parser.add_argument("--allow-soft-alpha", action="store_true", help="跳过二值 Alpha 校验")
    parser.add_argument("--no-trim", action="store_true", help="保留原始画布尺寸，不裁剪公共透明边")
    args = parser.parse_args()

    in_root = Path(args.input)
    out_root = Path(args.output)
    out_root.mkdir(parents=True, exist_ok=True)

    manifest: Dict[str, object] = {"version": 1, "layers": {}}
    layers_dict: Dict[str, Dict[str, object]] = {}

    if in_root.exists():
        for layer_name in VALID_LAYERS:
            layer_dir = in_root / layer_name
            if not layer_dir.is_dir():
                continue
            clips_dict: Dict[str, object] = {}
            for clip_dir in sorted(p for p in layer_dir.iterdir() if p.is_dir()):
                pngs = sorted(clip_dir.glob("*.png"))
                if not pngs:
                    continue
                clip_name = clip_dir.name
                out_sheet = out_root / f"{layer_name}_{clip_name}.png"
                out_flash = out_root / f"{layer_name}_{clip_name}_flash.png"
                meta = pack_clip(
                    pngs,
                    out_sheet,
                    out_flash,
                    clip_name,
                    strict_alpha=not args.allow_soft_alpha,
                    trim_common_box=not args.no_trim,
                )
                clips_dict[clip_name] = meta
                print(f"[PACK] {layer_name}/{clip_name}: {meta['frames']} 帧 ({meta['frame_width']}x{meta['frame_height']})")
            if clips_dict:
                layers_dict[layer_name] = clips_dict

    manifest["layers"] = layers_dict
    manifest_path = out_root / "manifest.json"
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"[OK] 已写入 {manifest_path}（共 {sum(len(v) for v in layers_dict.values())} 个动作条）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
