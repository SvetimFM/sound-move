#!/usr/bin/env python3
"""Check Homer’s synthetic 4 × 6 carton label from rendered paper pixels.

Run with the fixture directory from HOMER_TEST_BRIEFING. Requires pdftoppm.
The page is upright, unobstructed and rendered at an exact scale. This is
a print regression test, not a general scanner or correction algorithm.
It handles the version 3 and 4 level M codes used for one box reference.
References for placement, modes, format and block layout
https://www.thonky.com/qr-code-tutorial/module-placement-matrix
https://www.thonky.com/qr-code-tutorial/data-encoding
https://www.thonky.com/qr-code-tutorial/format-version-tables
https://www.thonky.com/qr-code-tutorial/mask-patterns
https://www.thonky.com/qr-code-tutorial/error-correction-table
"""

import argparse
import subprocess
import uuid
from pathlib import Path

MASKS = (0x5412, 0x5125, 0x5E7C, 0x5B4B, 0x45F9, 0x40CE, 0x4F97, 0x4AA0)
ALPHABET = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ $%*+-./:"


def check(condition, why):
    if not condition:
        raise ValueError(why)


def read_page(filename, scale):
    data = subprocess.check_output(
        ["pdftoppm", "-singlefile", "-gray", "-r", str(scale * 72), str(filename)]
    )
    kind, dims, depth, image = data.split(b"\n", 3)
    width, height = map(int, dims.split())
    check(kind == b"P5" and depth == b"255" and width * height == len(image), "Expected grayscale")
    check((width, height) == (scale * 288, scale * 432), "Incorrect sticker dimensions")

    # Locate the three large dark square targets below the headings.
    points = [
        (i % width, i // width)
        for i in range(192 * scale * width, len(image)) if image[i] < 128
    ]
    check(points, "Missing barcode")
    x0, x1 = min(p[0] for p in points), max(p[0] for p in points)
    y0, y1 = min(p[1] for p in points), max(p[1] for p in points)
    check(abs((x1 - x0) - (y1 - y0)) <= 1, "Code is not square")
    run = 0
    while x0 + run < width and image[(y0 + 1) * width + x0 + run] < 128:
        run += 1
    pitch = run / 7
    check(pitch >= 3 * scale, "Missing top-left target")
    side = round((y1 + 1 - y0) / pitch)
    check(side in (29, 33), "Unexpected dimensions")
    check(min(x0, y0 - 192 * scale, width - 1 - x1, height - 1 - y1) >= pitch * 4, "Quiet zone")
    dx, dy = (x1 + 1 - x0) / side, (y1 + 1 - y0) / side
    grid = [
        [int(image[int(y0 + (y + 0.5) * dy) * width + int(x0 + (x + 0.5) * dx)] < 128)
         for x in range(side)]
        for y in range(side)
    ]
    for left, top in [(0, 0), (side - 7, 0), (0, side - 7)]:
        for y in range(7):
            for x in range(7):
                dark = max(abs(x - 3), abs(y - 3)) != 2
                check(grid[top + y][left + x] == dark, "Missing finder square")
    return grid


def unmask(index, row, col):
    both, mul = row + col, row * col
    return (
        both % 2,
        row % 2,
        col % 3,
        both % 3,
        (row // 2 + col // 3) % 2,
        mul % 2 + mul % 3,
        (mul % 2 + mul % 3) % 2,
        (both % 2 + mul % 3) % 2,
    )[index] == 0


def bits(grid):
    side = len(grid)
    first = [grid[y][8] for y in (0, 1, 2, 3, 4, 5, 7, 8)]
    first += [grid[8][x] for x in (7, 5, 4, 3, 2, 1, 0)]
    second = [grid[8][side - 1 - i] for i in range(8)] + [row[8] for row in grid[-7:]]
    check(first == second, "Mismatched format information")
    pattern = MASKS.index(sum(b << i for i, b in enumerate(first)))

    def reserved(x, y):
        return (
            x == 6 or y == 6 or (x < 9 and y < 9)
            or (x >= side - 8 and y < 9) or (x < 9 and y >= side - 8)
            or (side - 9 <= x <= side - 5 and side - 9 <= y <= side - 5)
        )

    stream = []
    upward = True
    right = side - 1
    while right > 0:
        if right == 6:
            right -= 1
        for step in range(side):
            y = side - 1 - step if upward else step
            for x in (right, right - 1):
                if not reserved(x, y):
                    stream.append(str(grid[y][x] ^ unmask(pattern, y, x)))
        upward = not upward
        right -= 2
    count, blocks = (44, 1) if side == 29 else (64, 2)
    words = ["".join(stream[i:i + 8]) for i in range(0, count * 8, 8)]
    return "".join("".join(words[i::blocks]) for i in range(blocks))


def decode(sequence):
    pos = 0
    text = ""

    def take(width):
        nonlocal pos
        check(pos + width <= len(sequence), "Truncated payload")
        result = int(sequence[pos:pos + width], 2)
        pos += width
        return result

    while pos + 4 <= len(sequence):
        mode = take(4)
        if mode == 0:
            break
        if mode == 7:
            check(take(8) in (3, 26), "Unsupported character set")
        elif mode == 4:
            text += bytes(take(8) for _ in range(take(8))).decode("ascii")
        elif mode == 1:
            length = take(10)
            for i in range(0, length, 3):
                digits = min(length - i, 3)
                text += str(take((0, 4, 7, 10)[digits])).zfill(digits)
        elif mode == 2:
            length = take(9)
            for _ in range(length // 2):
                a, b = divmod(take(11), 45)
                text += ALPHABET[a] + ALPHABET[b]
            if length % 2:
                text += ALPHABET[take(6)]
        else:
            raise ValueError("Unrecognized barcode mode")
    return text


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    root = parser.parse_args().directory
    expected = (root / "expected.txt").read_text(encoding="ascii").strip()
    check(expected == "homer:box:" + str(uuid.UUID(expected.removeprefix("homer:box:"))), "Reference")
    for lang in ("en", "es"):
        for scale in (2, 3):
            page = read_page(root / f"carton-{lang}.pdf", scale)
            check(decode(bits(page)) == expected, "Wrong carton")
            print(f"Passed {lang.upper()} at {scale * 72} dpi with {len(page)} × {len(page)} modules")


if __name__ == "__main__":
    main()
