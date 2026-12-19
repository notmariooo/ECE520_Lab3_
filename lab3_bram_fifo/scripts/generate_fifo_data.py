"""
Generate test stimulus for the Lab 3 FIFO testbench.
Writes 32 random 16-bit words, one hex value per line, to sim/input_data.txt.
"""
import argparse
import pathlib
import random

parser = argparse.ArgumentParser(description="Generate FIFO test data")
parser.add_argument("--count", type=int, default=32, help="number of words (FIFO DEPTH)")
parser.add_argument("--width", type=int, default=16, help="bits per word (FIFO WIDTH)")
parser.add_argument("--seed", type=int, default=520, help="random seed, so the file is the same every run")
args = parser.parse_args()

random.seed(args.seed)
max_value = (1 << args.width) - 1        # 16 bits -> 0xFFFF
hex_digits = (args.width + 3) // 4       # 16 bits -> 4 hex digits

# Always include the corner cases (all 0s, all 1s), then fill the rest randomly
words = [0, max_value]
while len(words) < args.count:
    words.append(random.randint(0, max_value))

# scripts/ and sim/ sit side by side, so go up one folder, then into sim/
out_path = pathlib.Path(__file__).resolve().parent.parent / "sim" / "input_data.txt"
with open(out_path, "w") as f:
    for w in words:
        f.write(f"{w:0{hex_digits}X}\n")

print(f"Wrote {len(words)} {args.width}-bit words to {out_path}")