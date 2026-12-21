#!/usr/bin/env python3
"""Bake upstream Telegram 3D premium OBJ meshes and textures for Flutter."""

from __future__ import annotations

import shutil
import struct
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SRC_DIR = ROOT / "Telegram" / "Resources" / "art" / "premium"
OUT_DIR = ROOT / "flutter_ui" / "assets" / "models"


def _resolve_index(token: str, count: int) -> int | None:
    if not token:
        return None
    idx = int(token)
    if idx < 0:
        resolved = count + idx
    else:
        resolved = idx - 1
    if 0 <= resolved < count:
        return resolved
    return None


def parse_obj(path: Path) -> tuple[list[float], list[int], tuple[float, float, float], tuple[float, float, float]]:
    positions: list[tuple[float, float, float]] = []
    uvs: list[tuple[float, float]] = []
    normals: list[tuple[float, float, float]] = []

    vertex_map: dict[tuple[int, int | None, int | None], int] = {}
    vertices: list[float] = []
    indices: list[int] = []

    min_xyz = [float("inf"), float("inf"), float("inf")]
    max_xyz = [float("-inf"), float("-inf"), float("-inf")]

    with path.open("r", encoding="utf-8") as handle:
        for raw_line in handle:
            line = raw_line.strip()
            if not line or line.startswith("#"):
                continue
            parts = line.split()
            tag = parts[0]
            if tag == "v" and len(parts) >= 4:
                x, y, z = float(parts[1]), float(parts[2]), float(parts[3])
                positions.append((x, y, z))
            elif tag == "vt" and len(parts) >= 3:
                uvs.append((float(parts[1]), float(parts[2])))
            elif tag == "vn" and len(parts) >= 4:
                normals.append((float(parts[1]), float(parts[2]), float(parts[3])))
            elif tag == "f" and len(parts) >= 4:
                face_indices: list[int] = []
                for token in parts[1:]:
                    comps = token.split("/")
                    pos_i = _resolve_index(comps[0], len(positions))
                    if pos_i is None:
                        raise ValueError(f"{path.name}: invalid position index in {token!r}")
                    uv_i = _resolve_index(comps[1], len(uvs)) if len(comps) >= 2 else None
                    norm_i = _resolve_index(comps[2], len(normals)) if len(comps) >= 3 else None

                    key = (pos_i, uv_i, norm_i)
                    v_idx = vertex_map.get(key)
                    if v_idx is None:
                        px, py, pz = positions[pos_i]
                        nx, ny, nz = normals[norm_i] if norm_i is not None else (0.0, 0.0, 0.0)
                        if uv_i is not None:
                            u, raw_v = uvs[uv_i]
                            # Match upstream premium_3d_mesh.cpp:104 V-flip.
                            v = 1.0 - raw_v
                        else:
                            u, v = 0.0, 0.0

                        min_xyz[0] = min(min_xyz[0], px)
                        min_xyz[1] = min(min_xyz[1], py)
                        min_xyz[2] = min(min_xyz[2], pz)
                        max_xyz[0] = max(max_xyz[0], px)
                        max_xyz[1] = max(max_xyz[1], py)
                        max_xyz[2] = max(max_xyz[2], pz)

                        v_idx = len(vertices) // 8
                        vertex_map[key] = v_idx
                        vertices.extend((px, py, pz, nx, ny, nz, u, v))
                    face_indices.append(v_idx)

                for i in range(1, len(face_indices) - 1):
                    indices.extend((face_indices[0], face_indices[i], face_indices[i + 1]))

    vertex_count = len(vertices) // 8
    assert vertex_count < 65536, f"{path.name}: vertexCount {vertex_count} exceeds uint16 limit"
    if vertex_count == 0:
        raise ValueError(f"{path.name}: no vertices produced")
    return (
        vertices,
        indices,
        (min_xyz[0], min_xyz[1], min_xyz[2]),
        (max_xyz[0], max_xyz[1], max_xyz[2]),
    )


def pack_shell(vertices: list[float], indices: list[int]) -> bytes:
    vertex_count = len(vertices) // 8
    index_count = len(indices)
    header = struct.pack("<II", vertex_count, index_count)
    v_buf = struct.pack(f"<{len(vertices)}f", *vertices)
    i_buf = struct.pack(f"<{index_count}H", *indices)
    return header + v_buf + i_buf


def render_star_texture(svg_path: Path, out_path: Path, size: int = 240) -> str:
    if shutil.which("rsvg-convert"):
        subprocess.run(
            ["rsvg-convert", "-w", str(size), "-h", str(size), "-o", str(out_path), str(svg_path)],
            check=True,
        )
        return "rsvg-convert"
    try:
        import cairosvg  # type: ignore[import-not-found]

        cairosvg.svg2png(url=str(svg_path), write_to=str(out_path), output_width=size, output_height=size)
        return "cairosvg"
    except ImportError:
        pass
    if shutil.which("inkscape"):
        subprocess.run(
            ["inkscape", str(svg_path), "-w", str(size), "-h", str(size), "-o", str(out_path)],
            check=True,
        )
        return "inkscape"
    if shutil.which("magick"):
        subprocess.run(
            ["magick", "-background", "none", str(svg_path), "-resize", f"{size}x{size}", f"PNG32:{out_path}"],
            check=True,
        )
        return "magick"
    raise RuntimeError("No SVG rasterizer available (rsvg-convert, cairosvg, inkscape, magick).")


def fmt_vec(v: tuple[float, float, float]) -> str:
    return f"({v[0]:.3f}, {v[1]:.3f}, {v[2]:.3f})"


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    star_v, star_i, star_min, star_max = parse_obj(SRC_DIR / "star.obj")
    star_bin = OUT_DIR / "star.bin"
    star_bin.write_bytes(pack_shell(star_v, star_i))
    print(
        f"star.bin ({star_bin.stat().st_size} B): "
        f"verts={len(star_v)//8}, tris={len(star_i)//3}, "
        f"min={fmt_vec(star_min)}, max={fmt_vec(star_max)}"
    )

    coin_names = ["coin_outer", "coin_inner", "coin_logo", "coin_stars"]
    chunks = [struct.pack("<I", len(coin_names))]
    shell_logs: list[str] = []
    for name in coin_names:
        v, idx, bmin, bmax = parse_obj(SRC_DIR / f"{name}.obj")
        chunks.append(pack_shell(v, idx))
        shell_logs.append(
            f"  {name}: verts={len(v)//8}, tris={len(idx)//3}, "
            f"min={fmt_vec(bmin)}, max={fmt_vec(bmax)}"
        )
    coin_bin = OUT_DIR / "coin.bin"
    coin_bin.write_bytes(b"".join(chunks))
    print(f"coin.bin ({coin_bin.stat().st_size} B): shells={len(coin_names)}")
    for line in shell_logs:
        print(line)

    star_tex_out = OUT_DIR / "star_texture.png"
    tool = render_star_texture(SRC_DIR / "star_texture.svg", star_tex_out, size=240)
    print(f"star_texture.png ({star_tex_out.stat().st_size} B): rendered via {tool}")

    for asset in ("flecks.png", "coin_border.png"):
        dst = OUT_DIR / asset
        shutil.copy2(SRC_DIR / asset, dst)
        print(f"{asset} ({dst.stat().st_size} B): copied")


if __name__ == "__main__":
    main()
