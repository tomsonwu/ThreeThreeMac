#!/usr/bin/env python3
import os
import sqlite3
import struct
import zlib

OUT_DIR = os.path.dirname(os.path.abspath(__file__))
FILES_DIR = os.path.join(OUT_DIR, "files")
os.makedirs(FILES_DIR, exist_ok=True)


def create_placeholder_db(db_path: str):
    if os.path.exists(db_path):
        os.remove(db_path)
    conn = sqlite3.connect(db_path)
    cur = conn.cursor()
    cur.executescript("""
    CREATE TABLE mapped_table (
        id INTEGER PRIMARY KEY,
        characters TEXT,
        weight INTEGER DEFAULT 0
    );
    CREATE TABLE related_candidates_table (
        character TEXT PRIMARY KEY,
        candidates TEXT
    );
    CREATE TABLE word_meta (
        ping TEXT,
        ping2 TEXT,
        char TEXT,
        sc TEXT
    );
    CREATE TABLE ts_chinese_table (
        traditional TEXT PRIMARY KEY,
        simplified TEXT
    );
    """)
    # Minimal punctuation, openclose pairs, and quick-select placeholders matching ThreeThree schema
    cur.execute("INSERT INTO mapped_table (id, characters, weight) VALUES (0, '，。、？！：；「」', 0);")
    cur.execute("INSERT INTO mapped_table (id, characters, weight) VALUES (1, '「」（）『』【】《》“”‘’〈〉〔〕', 0);")
    cur.execute("INSERT INTO mapped_table (id, characters, weight) VALUES (1000, '的是一不在了有和人', 0);")
    conn.commit()
    conn.close()


def write_png(path: str, width: int, height: int, rgba_bytes: bytearray):
    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    raw_rows = bytearray()
    stride = width * 4
    for y in range(height):
        raw_rows.append(0)
        raw_rows.extend(rgba_bytes[y * stride:(y + 1) * stride])

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    idat = zlib.compress(bytes(raw_rows), level=6)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def create_placeholder_spritesheet(png_path: str):
    # 900x1000 (9 cols x 10 rows, each cell 100x100) light grid placeholder
    w, h = 900, 1000
    buf = bytearray([255, 255, 255, 0] * (w * h))
    # Draw subtle cell borders so users see the 9x10 grid if using placeholder
    for y in range(h):
        for x in range(w):
            if x % 100 == 0 or y % 100 == 0:
                idx = (y * w + x) * 4
                buf[idx:idx + 4] = bytes([200, 200, 200, 180])
    write_png(png_path, w, h, buf)


def create_menu_icon(icon_path: str):
    # 32x32 crisp dark-mode-friendly "33" badge icon
    w, h = 32, 32
    buf = bytearray([0, 0, 0, 0] * (w * h))
    for y in range(3, 29):
        for x in range(3, 29):
            # Rounded square border
            if x in (3, 28) or y in (3, 28):
                idx = (y * w + x) * 4
                buf[idx:idx + 4] = bytes([40, 40, 40, 255])
            elif 8 <= x <= 14 and y in (9, 15, 22):
                idx = (y * w + x) * 4
                buf[idx:idx + 4] = bytes([40, 40, 40, 255])
            elif x == 14 and 9 <= y <= 22:
                idx = (y * w + x) * 4
                buf[idx:idx + 4] = bytes([40, 40, 40, 255])
            elif 17 <= x <= 23 and y in (9, 15, 22):
                idx = (y * w + x) * 4
                buf[idx:idx + 4] = bytes([40, 40, 40, 255])
            elif x == 23 and 9 <= y <= 22:
                idx = (y * w + x) * 4
                buf[idx:idx + 4] = bytes([40, 40, 40, 255])
    write_png(icon_path, w, h, buf)


if __name__ == "__main__":
    create_placeholder_db(os.path.join(FILES_DIR, "dataset.db"))
    create_placeholder_spritesheet(os.path.join(FILES_DIR, "default90.png"))
    create_menu_icon(os.path.join(OUT_DIR, "icon.png"))
    print("Generated placeholder assets successfully.")
