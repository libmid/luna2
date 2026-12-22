import pathlib
import re
import sys


def get_nand2_area(lib_path: pathlib.Path) -> float:
    text = lib_path.read_text()
    match = re.search(
        r"cell\s*\(\s*gf180mcu_fd_sc_mcu7t5v0__nand2_1\s*\).*?area\s*:\s*([0-9.]+)\s*;",
        text,
        re.DOTALL,
    )
    if not match:
        sys.exit(f"Could not find nand2_1 area in {lib_path}")
    return float(match.group(1))


def main() -> None:
    if len(sys.argv) != 3:
        sys.exit(f"Usage: {sys.argv[0]} <synth.log> <liberty.lib>")

    log_path = pathlib.Path(sys.argv[1])
    lib_path = pathlib.Path(sys.argv[2])
    nand2_area = get_nand2_area(lib_path)
    text = log_path.read_text()

    mods = re.findall(r"Chip area for (?:top )?module '\\?([^':]+)':\s*([0-9.]+)", text)
    if not mods:
        sys.exit(f"No area reports found in {log_path}")

    seen = {}
    for name, area in mods:
        seen[name] = float(area)

    print(f"Reference nand2_1 area: {nand2_area:.3f} um^2\n")
    print(f"{'Module':<28} {'Area (um^2)':>12} {'GE':>10} {'kGE':>8}")
    print("-" * 62)
    for name, area in seen.items():
        if name.startswith("$paramod"):
            short = name.split("\\")[-1]
        else:
            short = name
        ge = area / nand2_area
        print(f"{short:<28} {area:>12.2f} {ge:>10.0f} {ge / 1000.0:>8.2f}")


if __name__ == "__main__":
    main()
