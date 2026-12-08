"""Convert an image from tb/core/input to packed layer 1 activation SRAM words."""

import argparse
import io
import shutil
import subprocess
from pathlib import Path

import numpy as np
from PIL import Image, ImageOps, UnidentifiedImageError


SIM_DIR = Path(__file__).resolve().parents[1] / "hardware/sim"
COMP_SIM_DIR = Path(__file__).resolve().parents[2] / "alpha7/hardware/sim"
INPUT_DIR = SIM_DIR / "input"
IMAGE_SIZE = 28
MAP_SIZE = 32
LANES = 8
F = 12


def image_pixels(path):
    try:
        source = Image.open(path)
    except UnidentifiedImageError:
        # Older Pillow builds may need an external decoder for AVIF or HEIC.
        magick = shutil.which("magick")
        if magick is None:
            raise ValueError(f"Cannot decode {path}. Install ImageMagick for additional formats.")
        converted = subprocess.run(
            [magick, f"{path.resolve()}[0]", "-auto-orient", "png:-"],
            capture_output=True, check=True,
        )
        source = Image.open(io.BytesIO(converted.stdout))
    with source as image:
        rgb = ImageOps.exif_transpose(image).convert("RGB")
        # Resize floating-point channels to retain fractional interpolated samples.
        channels = [
            channel.convert("F").resize((IMAGE_SIZE, IMAGE_SIZE), Image.Resampling.BILINEAR)
            for channel in rgb.split()
        ]
        pixels = np.stack(channels, axis=-1).astype(np.float64) * (15.0 / 255.0)
    border = (MAP_SIZE - IMAGE_SIZE) // 2
    return np.pad(pixels, ((border, border), (border, border), (0, 0)))


def signed(value, bits):
    sign = 1 << (bits - 1)
    return (value ^ sign) - sign


def layer0(pixels, data_dir):
    # Each layer 0 coefficient lane contains signed M[14:0] above N[16:0].
    coeffs = []
    for word in (data_dir / "mn_layer0.txt").read_text().split():
        packed = int(word, 2)
        coeffs.extend((packed >> (32 * lane)) & 0xffffffff for lane in range(LANES))
    coeffs = np.array(coeffs, dtype=np.int64)
    m = signed(coeffs >> 17, 15)
    n = signed(coeffs & 0x1ffff, 17)

    words = (data_dir / "weight_layer0.txt").read_text().split()
    packed = np.array([int(word, 2) for word in words], dtype=np.int64)
    weights = signed((packed[:, None] >> np.array([0, 4, 8])) & 15, 4)
    weights = weights.reshape(3, 3, len(m), 3)
    height, width, _ = pixels.shape
    padded = np.pad(pixels, ((1, 1), (1, 1), (0, 0)))
    psum = np.zeros((height, width, len(m)), dtype=np.float64)
    for y in range(3):
        for x in range(3):
            psum += padded[y:y + height, x:x + width] @ weights[y, x].T
    return np.clip(np.floor((psum * m + n) / (1 << F)), 0, 15).astype(np.int64)


def write_activation(path, activation):
    height, width, channels = activation.shape
    tiles = activation.reshape(height, width, channels // LANES, LANES)
    words = (tiles << (4 * np.arange(LANES))).sum(axis=-1)
    with path.open("w", encoding="ascii") as output:
        for word in words.transpose(2, 0, 1).flat:
            output.write(f"{word:032b}\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "image", type=Path,
        help="image path or filename in ../hardware/sim/input, e.g. PNG, JPG/JPEG, WebP, BMP, GIF, TIFF, or AVIF "
             "(first frame for multi-frame images)",
    )
    parser.add_argument("--compressed", action="store_true", help="use the 24-channel model")
    parser.add_argument("--data-dir", type=Path, default=None, help="directory containing weight_layer0.txt and mn_layer0.txt")
    args = parser.parse_args()

    data_dir = args.data_dir if args.data_dir is not None else (COMP_SIM_DIR if args.compressed else SIM_DIR)
    img_path = args.image if args.image.exists() else (INPUT_DIR / args.image)

    activation = layer0(image_pixels(img_path), data_dir)
    output = INPUT_DIR / "act_layer1_in.txt"
    output.parent.mkdir(parents=True, exist_ok=True)
    write_activation(output, activation)
    print(output)


if __name__ == "__main__":
    main()
