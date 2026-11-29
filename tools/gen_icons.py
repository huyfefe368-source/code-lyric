#!/usr/bin/env python3
"""Tạo icon placeholder nếu thiếu.

Repo được đẩy qua GitHub MCP snapshot (chỉ file UTF-8), nên icon nhị phân
mặc định của Flutter không có trong repo. Script này tạo PNG/ICO một màu
đúng kích thước mà asset catalog / AndroidManifest tham chiếu, chỉ khi file
chưa tồn tại, để CI build được. Thay bằng icon thật sau này nếu muốn.
"""
import os
import struct
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
COLOR = (30, 30, 46)  # nền tối


def png_bytes(w, h, rgb=COLOR):
    def chunk(tag, data):
        c = tag + data
        return struct.pack(">I", len(data)) + c + struct.pack(">I", zlib.crc32(c) & 0xFFFFFFFF)

    raw = b"".join(b"\x00" + bytes(rgb) * w for _ in range(h))
    return (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(raw))
        + chunk(b"IEND", b"")
    )


def ico_bytes(png):
    # ICO chứa 1 ảnh PNG 256x256 (kích thước 0 = 256 trong header ICO).
    header = struct.pack("<HHH", 0, 1, 1)
    entry = struct.pack("<BBBBHHII", 0, 0, 0, 0, 1, 32, len(png), 6 + 16)
    return header + entry + png


def ensure(path, data):
    full = os.path.join(ROOT, path)
    if os.path.exists(full):
        return
    os.makedirs(os.path.dirname(full), exist_ok=True)
    with open(full, "wb") as f:
        f.write(data)
    print("created", path)


def main():
    # Android launcher icons
    for density, size in [("mdpi", 48), ("hdpi", 72), ("xhdpi", 96),
                          ("xxhdpi", 144), ("xxxhdpi", 192)]:
        ensure(f"android/app/src/main/res/mipmap-{density}/ic_launcher.png",
               png_bytes(size, size))
    # iOS app icons (theo Contents.json mặc định của Flutter)
    ios_icons = [
        ("Icon-App-20x20@1x.png", 20), ("Icon-App-20x20@2x.png", 40),
        ("Icon-App-20x20@3x.png", 60), ("Icon-App-29x29@1x.png", 29),
        ("Icon-App-29x29@2x.png", 58), ("Icon-App-29x29@3x.png", 87),
        ("Icon-App-40x40@1x.png", 40), ("Icon-App-40x40@2x.png", 80),
        ("Icon-App-40x40@3x.png", 120), ("Icon-App-60x60@2x.png", 120),
        ("Icon-App-60x60@3x.png", 180), ("Icon-App-76x76@1x.png", 76),
        ("Icon-App-76x76@2x.png", 152), ("Icon-App-83.5x83.5@2x.png", 167),
        ("Icon-App-1024x1024@1x.png", 1024),
    ]
    for name, size in ios_icons:
        ensure(f"ios/Runner/Assets.xcassets/AppIcon.appiconset/{name}",
               png_bytes(size, size))
    # iOS launch images
    for name, size in [("LaunchImage.png", 168), ("LaunchImage@2x.png", 336),
                       ("LaunchImage@3x.png", 504)]:
        ensure(f"ios/Runner/Assets.xcassets/LaunchImage.imageset/{name}",
               png_bytes(size, size))
    # Windows icon
    ensure("windows/runner/resources/app_icon.ico", ico_bytes(png_bytes(256, 256)))


if __name__ == "__main__":
    main()
