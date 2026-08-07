#!/usr/bin/env python3
"""Upload several images to VC707 and receive processed frames.

The application preserves the original image dimensions up to 128x128.  It
converts color to lossless GRAY8 pixels, pads only the right/bottom edges to a
multiple of four, and arranges the upload as signed/centered 4x4 tiles for the
systolic array.  Every returned frame is saved as PNG, raw BIN, and text HEX.
"""

from __future__ import annotations

import argparse
import struct
import time
import zlib
from pathlib import Path

from PIL import Image


MAX_FRAMES = 4
MAX_SIDE = 128
HEADER = struct.Struct("<4sIHHHHII")
STATUS = struct.Struct("<4sII")


def read_exact(port, count: int) -> bytes:
    data = bytearray()
    while len(data) < count:
        chunk = port.read(count - len(data))
        if not chunk:
            raise TimeoutError(f"UART timeout after {len(data)}/{count} bytes")
        data.extend(chunk)
    return bytes(data)


def wait_for(port, marker: bytes) -> None:
    window = bytearray()
    while True:
        value = read_exact(port, 1)
        window.extend(value)
        if len(window) > len(marker):
            del window[0]
        if bytes(window) == marker:
            return


def pad_and_tile(path: Path) -> tuple[int, int, int, int, bytes, Image.Image]:
    with Image.open(path) as source:
        gray = source.convert("L")
    orig_w, orig_h = gray.size
    if orig_w == 0 or orig_h == 0:
        raise ValueError(f"Empty image: {path}")
    if orig_w > MAX_SIDE or orig_h > MAX_SIDE:
        raise ValueError(
            f"{path.name}: {orig_w}x{orig_h} exceeds {MAX_SIDE}x{MAX_SIDE}; "
            "the image is intentionally not resized"
        )

    pad_w = (orig_w + 3) & ~3
    pad_h = (orig_h + 3) & ~3
    padded = Image.new("L", (pad_w, pad_h), color=128)
    padded.paste(gray, (0, 0))
    raster = padded.tobytes()

    tiled = bytearray()
    for tile_y in range(0, pad_h, 4):
        for tile_x in range(0, pad_w, 4):
            for row in range(4):
                start = (tile_y + row) * pad_w + tile_x
                for pixel in raster[start : start + 4]:
                    tiled.append((pixel - 128) & 0xFF)
    return orig_w, orig_h, pad_w, pad_h, bytes(tiled), gray


def write_hex(path: Path, payload: bytes) -> None:
    path.write_text("".join(f"{value:02X}\n" for value in payload),
                    encoding="ascii")


def save_input_reference(directory: Path, frame_id: int, source: Path,
                         gray: Image.Image, tiled: bytes) -> None:
    stem = f"frame_{frame_id:04d}_input"
    gray.save(directory / f"{stem}.png")
    tiled_path = directory / f"{stem}_tiled.bin"
    tiled_path.write_bytes(tiled)
    write_hex(directory / f"{stem}_tiled.hex", tiled)
    (directory / f"{stem}.txt").write_text(
        f"source={source.resolve()}\nwidth={gray.width}\nheight={gray.height}\n",
        encoding="utf-8",
    )


def upload_one(port, frame_id: int, path: Path, output_dir: Path) -> None:
    orig_w, orig_h, pad_w, pad_h, payload, gray = pad_and_tile(path)
    crc = zlib.crc32(payload) & 0xFFFFFFFF
    header = HEADER.pack(
        b"UPL1", frame_id, orig_w, orig_h, pad_w, pad_h, len(payload), crc
    )
    port.write(header)
    port.flush()

    ready = read_exact(port, 8)
    marker, ready_id = struct.unpack("<4sI", ready)
    if marker != b"RDY1" or ready_id != frame_id:
        raise RuntimeError(f"Unexpected upload-ready response: {ready!r}")

    port.write(payload)
    port.flush()
    marker, ack_id, status = STATUS.unpack(read_exact(port, STATUS.size))
    if marker != b"ACK1" or ack_id != frame_id or status != 0:
        raise RuntimeError(
            f"Upload rejected: marker={marker!r} id={ack_id} status={status}"
        )
    save_input_reference(output_dir, frame_id, path, gray, payload)
    print(
        f"UPLOAD PASS frame={frame_id} source={path.name} "
        f"original={orig_w}x{orig_h} padded={pad_w}x{pad_h} "
        f"bytes={len(payload)} crc=0x{crc:08X}"
    )


def receive_one(port, output_dir: Path) -> int:
    wait_for(port, b"OUT1")
    rest = read_exact(port, HEADER.size - 4)
    marker, frame_id, orig_w, orig_h, pad_w, pad_h, length, expected_crc = (
        HEADER.unpack(b"OUT1" + rest)
    )
    if marker != b"OUT1" or length != pad_w * pad_h:
        raise RuntimeError("Invalid output frame header")
    payload = read_exact(port, length)
    actual_crc = zlib.crc32(payload) & 0xFFFFFFFF
    if actual_crc != expected_crc:
        raise RuntimeError(
            f"Frame {frame_id} CRC mismatch: expected 0x{expected_crc:08X}, "
            f"got 0x{actual_crc:08X}"
        )
    if read_exact(port, 4) != b"PASS":
        raise RuntimeError(f"Frame {frame_id}: missing PASS trailer")

    stem = f"frame_{frame_id:04d}_output"
    (output_dir / f"{stem}.bin").write_bytes(payload)
    write_hex(output_dir / f"{stem}.hex", payload)
    padded = Image.frombytes("L", (pad_w, pad_h), payload)
    result = padded.crop((0, 0, orig_w, orig_h))
    result.save(output_dir / f"{stem}.png")
    (output_dir / f"{stem}.txt").write_text(
        f"frame_id={frame_id}\noriginal={orig_w}x{orig_h}\n"
        f"padded={pad_w}x{pad_h}\nbytes={length}\ncrc32=0x{actual_crc:08X}\n",
        encoding="utf-8",
    )
    print(
        f"OUTPUT PASS frame={frame_id} size={orig_w}x{orig_h} "
        f"bytes={length} crc=0x{actual_crc:08X} -> {output_dir.resolve()}"
    )
    return frame_id


def image_files(directory: Path) -> list[Path]:
    extensions = {".png", ".jpg", ".jpeg", ".bmp", ".tif", ".tiff"}
    files = sorted(
        path for path in directory.iterdir()
        if path.is_file() and path.suffix.lower() in extensions
    )
    if not files:
        raise SystemExit(f"No supported images found in {directory.resolve()}")
    return files


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("port", help="Serial port, for example COM5")
    parser.add_argument(
        "--input-dir", type=Path,
        default=Path("firmware/images/uart_batch_input"),
    )
    parser.add_argument(
        "--output-dir", type=Path,
        default=Path("reports/uart_batch_output"),
    )
    parser.add_argument("--baud", type=int, default=115200)
    parser.add_argument("--timeout", type=float, default=120.0)
    args = parser.parse_args()

    try:
        import serial
    except ImportError as exc:
        raise SystemExit("Install pyserial: python -m pip install pyserial") from exc

    files = image_files(args.input_dir)
    # Validate every source before opening COM and consuming BCH1.  A bad
    # image must not leave the FPGA waiting halfway through a batch.
    for path in files:
        pad_and_tile(path)
    timestamp = time.strftime("%Y%m%d_%H%M%S")
    output_dir = args.output_dir / timestamp
    output_dir.mkdir(parents=True, exist_ok=True)

    with serial.Serial(args.port, args.baud, timeout=args.timeout) as port:
        port.reset_input_buffer()
        total_completed = 0
        next_file = 0
        batch_number = 0
        while next_file < len(files):
            batch_number += 1
            print(
                f"Waiting for BCH1 (batch {batch_number}). Program the FPGA "
                "or press/release CPU_RESET if this is the first batch."
            )
            wait_for(port, b"BCH1")
            capacity = int.from_bytes(read_exact(port, 4), "little")
            if capacity == 0 or capacity > MAX_FRAMES:
                raise RuntimeError(f"Invalid FPGA batch capacity={capacity}")
            batch = files[next_file : next_file + capacity]
            print(
                f"FPGA ready: resident capacity={capacity}; sending "
                f"batch {batch_number} with {len(batch)} image(s)"
            )

            for local_index, path in enumerate(batch):
                frame_id = next_file + local_index + 1
                upload_one(port, frame_id, path, output_dir)

            port.write(struct.pack("<4sI", b"RUN1", len(batch)))
            port.flush()
            received = [receive_one(port, output_dir) for _ in batch]
            wait_for(port, b"DONE")
            completed = int.from_bytes(read_exact(port, 4), "little")
            if completed != len(batch) or len(received) != len(batch):
                raise RuntimeError(
                    f"Incomplete batch {batch_number}: completed={completed}, "
                    f"received={received}"
                )
            next_file += len(batch)
            total_completed += completed
            print(f"BATCH {batch_number} PASS: {completed} image(s)")
    print(
        f"ALL BATCHES PASS: {total_completed} images; BIN/HEX/PNG saved in "
        f"{output_dir}"
    )


if __name__ == "__main__":
    main()
