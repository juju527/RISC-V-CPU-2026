# CPU ablation summary

- Matrix SHA-256: `b69a069d69574c20b42b7713d90dfe5efe6f57455736af90705b23b9632bef27`
- Latency: `10` cycles
- Cycle limit: `100000000`
- Synthesis selection: `none`
- Baseline: `baseline`

| experiment | group | overrides | status | IPC geo | dIPC | cycles | dCycles | area um^2 | dArea | MHz | dMHz |
| --- | --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| baseline | baseline | default | ok | 1.100201 | +0.00% | 288,847 | +0.00% | 33,985.039 | +0.00% | 468.01 | +0.00% |
| width-scalar | width | FETCH_WIDTH=1, RENAME_WIDTH=1, ISSUE_WIDTH=1, COMMIT_WIDTH=1 | ok | 0.792552 | -27.96% | 437,667 | +51.52% | 31,264.338 | -8.01% | 473.85 | +1.25% |
| issue-width-1 | width | ISSUE_WIDTH=1 | ok | 0.795185 | -27.72% | 435,501 | +50.77% | 32,590.506 | -4.10% | 469.29 | +0.27% |
| rename-width-1 | width | RENAME_WIDTH=1 | ok | 0.797234 | -27.54% | 435,016 | +50.60% | - | - | - | - |
| commit-width-1 | width | COMMIT_WIDTH=1 | ok | 0.836749 | -23.95% | 408,909 | +41.57% | - | - | - | - |
| rob-64 | capacity | ROB_DEPTH=64 | ok | 1.100205 | +0.00% | 288,849 | +0.00% | - | - | - | - |
| prf-48 | capacity | PRF_SIZE=48 | ok | 1.077235 | -2.09% | 299,568 | +3.71% | - | - | - | - |
| lsq-32 | capacity | LSQ_DEPTH=32 | ok | 1.099891 | -0.03% | 288,856 | +0.00% | - | - | - | - |
| checkpoints-16 | capacity | BRANCH_CHECKPOINTS=16 | ok | 1.101361 | +0.11% | 288,431 | -0.14% | - | - | - | - |
| no-select-load | feature | SELECT_LOAD=0 | ok | 1.080672 | -1.78% | 298,350 | +3.29% | - | - | - | - |
| no-early-recovery | feature | EARLY_RECOVERY=0 | ok | 1.040485 | -5.43% | 308,144 | +6.68% | - | - | - | - |
| no-parallel-completion | feature | PARALLEL_COMPLETION=0 | ok | 1.093550 | -0.60% | 293,115 | +1.48% | - | - | - | - |
| train-execute | feature | TRAIN_EXECUTE=1 | ok | 1.102880 | +0.24% | 288,442 | -0.14% | - | - | - | - |
| icache-line-64 | cache | ICACHE_LINE_BYTES=64 | ok | 1.098525 | -0.15% | 288,976 | +0.04% | - | - | - | - |
| dcache-1way | cache | DCACHE_WAYS=1 | ok | 1.100201 | +0.00% | 288,847 | +0.00% | - | - | - | - |
| write-through | cache | DCACHE_WRITE_BACK=0, DCACHE_WAYS=1 | ok | 0.383015 | -65.19% | 1,158,605 | +301.11% | - | - | - | - |

## Cycles per benchmark

| experiment | perf_median | perf_multiply | perf_qsort | perf_rsort | perf_towers | perf_vvadd |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| baseline | 8624 | 16694 | 132395 | 121282 | 5317 | 4535 |
| width-scalar | 10459 | 24604 | 182805 | 206997 | 6496 | 6306 |
| issue-width-1 | 10548 | 24749 | 180967 | 206577 | 6364 | 6296 |
| rename-width-1 | 10530 | 24746 | 180988 | 206166 | 6332 | 6254 |
| commit-width-1 | 9691 | 23280 | 157223 | 206163 | 6261 | 6291 |
| rob-64 | 8624 | 16694 | 132395 | 121282 | 5331 | 4523 |
| prf-48 | 8648 | 16698 | 132676 | 131491 | 5432 | 4623 |
| lsq-32 | 8624 | 16694 | 132395 | 121282 | 5326 | 4535 |
| checkpoints-16 | 8614 | 16692 | 132398 | 120883 | 5317 | 4527 |
| no-select-load | 8806 | 16742 | 139616 | 123258 | 5386 | 4542 |
| no-early-recovery | 9353 | 17310 | 150012 | 121116 | 5733 | 4620 |
| no-parallel-completion | 8646 | 16694 | 133180 | 124744 | 5317 | 4534 |
| train-execute | 8624 | 16590 | 132134 | 121277 | 5273 | 4544 |
| icache-line-64 | 8627 | 16714 | 132410 | 121335 | 5357 | 4533 |
| dcache-1way | 8624 | 16694 | 132395 | 121282 | 5317 | 4535 |
| write-through | 18177 | 18159 | 474694 | 604818 | 32631 | 10126 |

## Notes

- `overrides` lists only parameters changed from the `student_top` defaults.
- `dIPC`, `dCycles`, `dArea`, and `dMHz` are relative to the baseline row.
- Cycles include reset, cache fills, and exit drain, matching the official perf protocol.
- Only configurations marked for synthesis are run through Yosys/OpenSTA by default.
- Full machine-readable data is in `summary.json` and each experiment's `result.json`.
