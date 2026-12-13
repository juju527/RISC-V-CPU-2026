"""Generate the extra V10 forwarding tests from the repository root."""
from pathlib import Path
import argparse
import random
import sys

sys.path.insert(0, str(Path("verification/directed").resolve()))
from generate import Program, save
from selective_cases import build_selective_programs


class AdjacentStore(Program):
    def store(self, op, rs, base, offset=0):
        # Keep the single-port Store hit. Leave the pointer word unmodified
        # so that even the most aggressive policy needs a real Load response.
        if self.name == "selective_response_collision" and base == rs == 6 and op == "sw":
            offset = 4
        super().store(op, rs, base, offset)


def forward(mode):
    p = Program("forward_" + mode, "Check the local completion path with an outstanding miss and older Stores")
    p.li(1, 0x12345678)
    p.li(2, 0xABCD)
    p.li(3, 0xEF)
    p.li(6, 0x89ABCDEF)
    p.li(20, 0x1C000)
    for i in range(5):
        p.store("sw", 6, 20, 4 * i)
    p.r("divu", 7, 1, 3)
    if mode == "wrong":
        p.branch("bne", 7, 0, "safe")
    if mode != "partial":
        p.store("sw", 1, 31)
    p.store("sh", 2, 31, 2)
    p.store("sb", 3, 31, 1)
    p.label("test")
    p.load("lw", 0 if mode == "zero" else 4, 31)
    if mode == "dual":
        p.load("lw", 5, 31)
        p.r("add", 4, 4, 5)
    elif mode == "chain":
        p.i("addi", 5, 4, 42)
        p.store("sw", 5, 31, 4)
        p.load("lw", 4, 31, 4)
    elif mode == "reuse":
        p.store("sw", 6, 31)
        p.load("lw", 5, 31)
        p.r("xor", 4, 4, 5)
    elif mode == "wrong":
        p.load("lw", 4, 31)
        p.label("safe")
        p.i("addi", 4, 0, 42)
    p.checksum(4)
    p.finish()
    return p


def mixed(seed):
    rng = random.Random(121300 + seed)
    p = Program(f"forward_mixed_{seed:02}", "Mixed widths, overwrites, branches and full-word forwarding")
    p.li(1, 0xE7A83684)
    p.li(2, 7)
    for reg in range(3, 11):
        p.li(reg, rng.getrandbits(32))
    for g in range(32):
        offset = rng.randrange(-8, 9) * 4
        p.i("addi", 1, 1, 5)
        p.r("divu", 11, 1, 2)
        for _ in range(rng.randrange(5)):
            p.store("sw", rng.randrange(3, 11), 31, 128 + 4 * rng.randrange(64))
        if g % 4 == 0:
            p.branch("bne", 11, 0, f"safe_{g}")
        if g % 3 == 1:
            p.store("sh", 3, 31, offset)
            p.store("sh", 4, 31, offset + 2)
        elif g % 3 == 0:
            p.store("sw", 5, 31, offset)
        for _ in range(rng.randrange(1, 6)):
            op = rng.choice(("sh", "sb"))
            byte = rng.randrange(4) if op == "sb" else 2 * rng.randrange(2)
            p.store(op, rng.randrange(3, 11), 31, offset + byte)
        p.load("lw", 12, 31, offset)
        p.load("lw", 13, 31, offset)
        p.r("add", 14, 12, 13)
        p.store("sw", 14, 31, offset)
        p.load("lw", 14, 31, offset)
        p.i("addi", 5, 14, -7)
        if g % 4 == 0:
            p.label(f"safe_{g}")
        p.load("lw", 15, 31, offset)
        p.checksum(15)
        for op, off in (("lh", 2), ("lhu", 0), ("lb", 1), ("lbu", 3)):
            p.load(op, 16, 31, offset + off)
            p.r("xor", 28, 28, 16)
        p.i("addi", rng.randrange(3, 11), 28, rng.randrange(-2048, 2048))
    p.finish()
    return p


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", required=True, type=Path)
    out = parser.parse_args().out
    programs = build_selective_programs(AdjacentStore, wide=True, v7=True)
    collision = next(p for p in programs if p.name == "selective_response_collision")
    collision.name = "same_line_response_collision"
    save(collision, out)
    for mode in ("multi", "partial", "wrong", "zero", "chain", "dual", "reuse"):
        save(forward(mode), out)
    for seed in range(12):
        save(mixed(seed), out)
