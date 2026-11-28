#!/usr/bin/env python3
# Convert a raw binary into a hex file for $readmemh
# (one little-endian 32-bit word per line).

import sys


def main():
    if len(sys.argv) != 3:
        print("usage: bin2hex.py input.bin output.hex")
        sys.exit(1)

    with open(sys.argv[1], "rb") as f:
        data = f.read()

    # pad to a full word
    while len(data) % 4 != 0:
        data += b"\x00"

    with open(sys.argv[2], "w") as f:
        for i in range(0, len(data), 4):
            word = int.from_bytes(data[i:i + 4], "little")
            f.write(f"{word:08x}\n")


if __name__ == "__main__":
    main()
