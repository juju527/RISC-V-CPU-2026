# RISC-V CPU 2026 · V10

English | [简体中文](README-ZH.md)

An RV32IM out-of-order CPU with dual fetch, rename, issue selection and retirement, physical register renaming, selective branch recovery, and an AXI4-Lite memory interface. V10 uses a two-cycle Booth/CSA multiplier, leading-zero skipping in division, and quotient/remainder reuse.

## Start here

| Task | Entry point |
| --- | --- |
| Understand the architecture and data flow | [Architecture](docs/arch.md) (Chinese) |
| Read the implementation from the top | [student_top.sv](verilog/student_top.sv) → [cpu_core.sv](verilog/cpu_core.sv) → [core source dependencies](verilog/core/README.md) |
| Set up native Mac or course Linux tools | [Local environment](docs/local-environment.md) |
| Run tests, debug failures, or qualify a release | [Verification guide](verification/README.md) |
| Find version history and measurements | [Documentation index](docs/README.md) |
| Check course interfaces, grading, and OJ submission | [Course framework reference](docs/course/framework-EN.md) |

## Default configuration

[student_top.sv](verilog/student_top.sv) defines the full CPU defaults. The standalone `cpu_core` defaults are smaller and should not be confused with this configuration.

| Component | Configuration |
| --- | --- |
| Backend | 32-entry ROB, 64 physical registers, 12-entry IQ |
| Memory and recovery | 16-entry LSQ limit, 16-entry MQ, 8 branch checkpoints |
| Frontend | 16-entry fetch queue, 4 outstanding requests, 64-entry BTB, 1-bit local history, RAS disabled |
| I Cache | 2 KiB, direct mapped, 128-byte lines |
| D Cache | 32 KiB, 4 ways, 256-byte lines, write back and write allocate |

The [V10 qualification](docs/experiments/v10.md) records **1.1002013686** geometric-mean IPC across six official benchmarks, **506.429278 MHz** estimated maximum frequency, and **34,170.190724 μm²** total area. Frequency and area come from the course Yosys/ASAP7/OpenSTA flow under its recorded constraints; see the [measurement and source identities](docs/experiments/v10-results.json).

## Daily workflow

Run these commands from the repository root after following the [environment setup](docs/local-environment.md) and initializing the testcase submodule.

```sh
# Native Mac: build once, then reuse the simulator
tools/dev mac build
tools/dev mac test SIM=build/macos/sim
tools/dev mac perf SIM=build/macos/sim LATENCY=10

# Linux synthesis in the configured course environment
tools/dev start
tools/dev linux synth MODE=opt
```

Rebuild after changing RTL, included files, or parameters. `SIM=...` reuses a binary without checking whether its sources changed. Full qualification has one entry point:

```sh
tools/dev verify --jobs 3
```

This runs official tests, directed/random tests, compatibility profiles, fault injection, unit tests, formal checks, and synthesis inside the course Linux container, with the 500 MHz acceptance target. Build the container image first as described in the [verification guide](verification/README.md).

## Repository layout

| Path | Purpose |
| --- | --- |
| `verilog/` | Synthesizable RTL; `filelist.f` lists independent compilation units |
| `verilog/core/` | 16 textually included fragments sharing the `cpu_core` module scope |
| `scripts/` | Course-based build, simulation, synthesis, SRAM, and timing tools |
| `verification/` | Additional tests, reference model, checkers, and qualification runner |
| `testcases/` | Official testcase submodule |
| `tools/`, `config*.mk` | Local platform entry points and build configuration |
| `docs/` | Architecture, historical experiments, and course reference |
| `build/` | Generated simulators, logs, and reports; ignored by version control |

The source split preserves the module, pipeline boundaries, and statement order. Do not compile `.svh` fragments separately. The [source guide](verilog/core/README.md) explains include resolution and the synthesis-only logical source locations that preserve the original optimization ordering.
