import pathlib
import struct
import sys


def main():
    data = pathlib.Path(sys.argv[1]).read_bytes()
    data += b"\0" * ((-len(data)) % 4)
    lines = [f"{word:08x}" for (word,) in struct.iter_unpack("<I", data)]
    pathlib.Path(sys.argv[2]).write_text("\n".join(lines) + "\n")


if __name__ == "__main__":
    main()
