#!/usr/bin/env python3
"""Generate and verify macos/rNotes.icns from the existing rNotes woodcut icon."""

from io import BytesIO
from pathlib import Path
import struct
import sys

from PIL import Image

REPO_ROOT = Path(__file__).resolve().parent.parent
SRC_ICON_CANDIDATES = [
    REPO_ROOT / "android/app/src/main/res/mipmap-xxxhdpi/ic_launcher_foreground.png",
    REPO_ROOT / "linux/icons/rnotes-256.png",
]
OUT_ICNS = Path(__file__).resolve().parent / "rNotes.icns"

# Modern PNG-based Apple ICNS chunk types supported since macOS 10.7+
ICON_SPECS = [
    (b"icp4", 16),
    (b"icp5", 32),
    (b"icp6", 64),
    (b"ic07", 128),
    (b"ic08", 256),
    (b"ic09", 512),
    (b"ic10", 1024),
    (b"ic11", 32),   # 16x16@2x
    (b"ic12", 64),   # 32x32@2x
    (b"ic13", 256),  # 128x128@2x
    (b"ic14", 512),  # 256x256@2x
]


def prepare_square_master(src_path: Path) -> Image.Image:
    img = Image.open(src_path).convert("RGBA")
    bbox = img.getbbox()
    if bbox:
        img = img.crop(bbox)
    w, h = img.size
    side = max(w, h)
    # Apply ~8% transparent margin so the medallion sits comfortably in the macOS Dock
    padded_side = int(round(side / 0.84))
    canvas = Image.new("RGBA", (padded_side, padded_side), (0, 0, 0, 0))
    canvas.paste(img, ((padded_side - w) // 2, (padded_side - h) // 2), img)
    return canvas


def build_icns(out_path: Path) -> None:
    src = next((p for p in SRC_ICON_CANDIDATES if p.exists()), None)
    if src is None:
        raise FileNotFoundError(f"No source icon found among: {SRC_ICON_CANDIDATES}")

    master = prepare_square_master(src)
    chunks = bytearray()
    for chunk_type, px in ICON_SPECS:
        resized = master.resize((px, px), Image.Resampling.LANCZOS)
        buf = BytesIO()
        resized.save(buf, format="PNG", optimize=True)
        png_bytes = buf.getvalue()
        chunks += chunk_type
        chunks += struct.pack(">I", 8 + len(png_bytes))
        chunks += png_bytes

    total_len = 8 + len(chunks)
    out_path.write_bytes(b"icns" + struct.pack(">I", total_len) + chunks)
    print(f"Wrote {out_path} ({total_len} bytes) from {src.relative_to(REPO_ROOT)}")


def verify_icns(icns_path: Path) -> None:
    data = icns_path.read_bytes()
    if len(data) < 8 or data[:4] != b"icns":
        raise ValueError("Invalid ICNS magic header")
    declared_len = struct.unpack(">I", data[4:8])[0]
    if declared_len != len(data):
        raise ValueError(f"ICNS length mismatch: declared {declared_len}, actual {len(data)}")

    offset = 8
    found = {}
    while offset < len(data):
        if offset + 8 > len(data):
            raise ValueError("Truncated ICNS chunk header")
        ctype = data[offset : offset + 4]
        clen = struct.unpack(">I", data[offset + 4 : offset + 8])[0]
        if clen < 8 or offset + clen > len(data):
            raise ValueError(f"Invalid ICNS chunk length for {ctype!r}: {clen}")
        payload = data[offset + 8 : offset + clen]
        if payload[:8] != b"\x89PNG\r\n\x1a\n":
            raise ValueError(f"Chunk {ctype!r} is not a PNG payload")
        im = Image.open(BytesIO(payload))
        found[ctype] = im.size
        offset += clen

    for ctype, expected_px in ICON_SPECS:
        if ctype not in found:
            raise ValueError(f"Missing ICNS chunk {ctype!r}")
        if found[ctype] != (expected_px, expected_px):
            raise ValueError(f"Chunk {ctype!r} size mismatch: {found[ctype]} != {(expected_px, expected_px)}")

    print(f"Verified {icns_path}: {len(found)} valid PNG icon chunks ({len(data)} bytes)")


if __name__ == "__main__":
    if "--verify" in sys.argv:
        verify_icns(OUT_ICNS)
    else:
        build_icns(OUT_ICNS)
        verify_icns(OUT_ICNS)
