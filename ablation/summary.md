# CPU ablation summary

- Matrix SHA-256: `37d1bc50403d39fdbc679c15ac7b41f4fc633210d563a34386480c35e2371d72`
- Latency: `10` cycles
- Cycle limit: `100000000`
- Synthesis selection: `all`
- Baseline: `baseline`

| experiment | group | overrides | status | IPC geo | dIPC | cycles | dCycles | area um^2 | dArea | MHz | dMHz |
| --- | --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| baseline | baseline | default | ok | 1.100201 | +0.00% | 288,847 | +0.00% | 34,226.892 | +0.00% | 513.80 | +0.00% |
| width-scalar | width | FETCH_WIDTH=1, RENAME_WIDTH=1, ISSUE_WIDTH=1, COMMIT_WIDTH=1 | ok | 0.792552 | -27.96% | 437,667 | +51.52% | 31,451.458 | -8.11% | 507.68 | -1.19% |
| fetch-width-1 | width | FETCH_WIDTH=1 | ok | 0.823790 | -25.12% | 421,675 | +45.99% | 33,665.694 | -1.64% | 506.68 | -1.39% |
| issue-width-1 | width | ISSUE_WIDTH=1 | ok | 0.795185 | -27.72% | 435,501 | +50.77% | 32,585.651 | -4.80% | 494.93 | -3.67% |
| rename-width-1 | width | RENAME_WIDTH=1 | ok | 0.797234 | -27.54% | 435,016 | +50.60% | 33,572.002 | -1.91% | 495.88 | -3.49% |
| commit-width-1 | width | COMMIT_WIDTH=1 | ok | 0.836749 | -23.95% | 408,909 | +41.57% | 33,753.349 | -1.38% | 492.07 | -4.23% |
| no-predict | frontend | PREDICT_ENABLE=0 | ok | 0.818409 | -25.61% | 374,747 | +29.74% | 28,909.144 | -15.54% | 496.12 | -3.44% |
| btb-16 | frontend | BTB_ENTRIES=16 | ok | 1.080249 | -1.81% | 291,273 | +0.84% | 31,229.244 | -8.76% | 493.97 | -3.86% |
| btb-256 | frontend | BTB_ENTRIES=256 | ok | 1.101291 | +0.10% | 288,063 | -0.27% | 46,216.522 | +35.03% | 498.54 | -2.97% |
| local-history-0 | frontend | LOCAL_HISTORY_BITS=0 | ok | 1.092993 | -0.66% | 288,598 | -0.09% | 33,717.146 | -1.49% | 512.00 | -0.35% |
| local-history-2 | frontend | LOCAL_HISTORY_BITS=2 | ok | 1.100218 | +0.00% | 289,164 | +0.11% | 34,513.491 | +0.84% | 509.71 | -0.80% |
| btb-index-plain | frontend | BTB_INDEX_XOR=0 | ok | 1.099904 | -0.03% | 289,062 | +0.07% | 34,039.233 | -0.55% | 510.72 | -0.60% |
| redirect-overlap-0 | frontend | REDIRECT_OVERLAP=0 | ok | 1.100201 | +0.00% | 288,847 | +0.00% | 33,942.524 | -0.83% | 480.08 | -6.56% |
| response-bypass-0 | frontend | RESPONSE_BYPASS=0 | ok | 1.087322 | -1.17% | 291,017 | +0.75% | 33,928.192 | -0.87% | 494.45 | -3.77% |
| redirect-request-0 | frontend | REDIRECT_REQUEST=0 | ok | 1.089673 | -0.96% | 290,619 | +0.61% | 33,490.427 | -2.15% | 508.19 | -1.09% |
| fetch-queue-8 | frontend | FETCH_QUEUE_DEPTH=8 | ok | 1.098029 | -0.20% | 289,250 | +0.14% | 33,619.140 | -1.78% | 496.36 | -3.39% |
| fetch-queue-32 | frontend | FETCH_QUEUE_DEPTH=32 | ok | 1.102136 | +0.18% | 288,172 | -0.23% | 34,955.484 | +2.13% | 485.77 | -5.46% |
| fetch-outstanding-2 | frontend | FETCH_OUTSTANDING=2 | ok | 1.100201 | +0.00% | 288,847 | +0.00% | 34,024.041 | -0.59% | 499.76 | -2.73% |
| fetch-outstanding-8 | frontend | FETCH_OUTSTANDING=8 | ok | 1.100201 | +0.00% | 288,847 | +0.00% | 34,363.711 | +0.40% | 507.94 | -1.14% |
| rob-16 | capacity | ROB_DEPTH=16 | ok | 1.072512 | -2.52% | 295,977 | +2.47% | 30,619.902 | -10.54% | 479.85 | -6.61% |
| rob-64 | capacity | ROB_DEPTH=64 | ok | 1.100205 | +0.00% | 288,849 | +0.00% | 40,803.887 | +19.22% | 384.38 | -25.19% |
| prf-48 | capacity | PRF_SIZE=48 | ok | 1.077235 | -2.09% | 299,568 | +3.71% | 33,571.755 | -1.91% | 505.18 | -1.68% |
| prf-96 | capacity | PRF_SIZE=96 | ok | 1.100201 | +0.00% | 288,847 | +0.00% | 35,649.448 | +4.16% | 475.62 | -7.43% |
| iq-6 | capacity | IQ_DEPTH=6 | ok | 1.087538 | -1.15% | 293,002 | +1.44% | 31,905.261 | -6.78% | 510.47 | -0.65% |
| iq-16 | capacity | IQ_DEPTH=16 | ok | 1.100192 | -0.00% | 288,810 | -0.01% | 35,655.455 | +4.17% | 481.66 | -6.26% |
| lsq-8 | capacity | LSQ_DEPTH=8 | ok | 1.086665 | -1.23% | 291,008 | +0.75% | 34,103.035 | -0.36% | 500.73 | -2.54% |
| lsq-32 | capacity | LSQ_DEPTH=32 | ok | 1.099891 | -0.03% | 288,856 | +0.00% | 34,222.300 | -0.01% | 491.60 | -4.32% |
| mq-8 | capacity | MEM_QUEUE_DEPTH=8 | ok | 1.095917 | -0.39% | 289,603 | +0.26% | 33,340.078 | -2.59% | 506.18 | -1.48% |
| mq-32 | capacity | MEM_QUEUE_DEPTH=32 | ok | 1.101283 | +0.10% | 288,134 | -0.25% | 36,130.836 | +5.56% | 478.06 | -6.96% |
| checkpoints-4 | capacity | BRANCH_CHECKPOINTS=4 | ok | 1.091618 | -0.78% | 290,061 | +0.42% | 33,752.722 | -1.39% | 487.62 | -5.10% |
| checkpoints-16 | capacity | BRANCH_CHECKPOINTS=16 | ok | 1.101361 | +0.11% | 288,431 | -0.14% | 34,892.542 | +1.94% | 469.72 | -8.58% |
| no-select-load | feature | SELECT_LOAD=0 | ok | 1.080672 | -1.78% | 298,350 | +3.29% | 31,323.271 | -8.48% | 554.11 | +7.85% |
| no-execute-redirect | feature | EXECUTE_REDIRECT=0 | ok | 1.089781 | -0.95% | 290,660 | +0.63% | 34,197.630 | -0.09% | 485.54 | -5.50% |
| no-early-recovery | feature | EARLY_RECOVERY=0 | ok | 1.040485 | -5.43% | 308,144 | +6.68% | 33,493.416 | -2.14% | 490.89 | -4.46% |
| no-early-fetch | feature | EARLY_FETCH=0 | ok | 1.100201 | +0.00% | 288,847 | +0.00% | 34,226.892 | +0.00% | 513.80 | +0.00% |
| no-load-request-bypass | feature | LOAD_REQUEST_BYPASS=0 | ok | 1.089059 | -1.01% | 293,713 | +1.68% | 34,307.155 | +0.23% | 506.18 | -1.48% |
| no-parallel-store | feature | PARALLEL_STORE_ENQUEUE=0 | ok | 1.083897 | -1.48% | 289,940 | +0.38% | 34,159.883 | -0.20% | 488.08 | -5.00% |
| no-parallel-completion | feature | PARALLEL_COMPLETION=0 | ok | 1.093550 | -0.60% | 293,115 | +1.48% | 33,267.514 | -2.80% | 476.72 | -7.22% |
| train-execute | feature | TRAIN_EXECUTE=1 | ok | 1.102880 | +0.24% | 288,442 | -0.14% | 32,728.331 | -4.38% | 475.17 | -7.52% |
| icache-1k | cache | ICACHE_BYTES=1024 | ok | 1.095747 | -0.40% | 288,978 | +0.05% | 33,733.086 | -1.44% | 501.47 | -2.40% |
| icache-4k | cache | ICACHE_BYTES=4096 | ok | 1.100201 | +0.00% | 288,847 | +0.00% | 34,645.943 | +1.22% | 482.56 | -6.08% |
| icache-line-64 | cache | ICACHE_LINE_BYTES=64 | ok | 1.098525 | -0.15% | 288,976 | +0.04% | 34,043.967 | -0.53% | 476.28 | -7.30% |
| dcache-8k | cache | DCACHE_BYTES=8192 | ok | 0.869799 | -20.94% | 657,757 | +127.72% | 25,476.679 | -25.57% | 468.22 | -8.87% |
| dcache-16k | cache | DCACHE_BYTES=16384 | ok | 1.087334 | -1.17% | 298,297 | +3.27% | 28,406.146 | -17.01% | 496.12 | -3.44% |
| dcache-64k | cache | DCACHE_BYTES=65536 | ok | 1.098444 | -0.16% | 288,943 | +0.03% | 45,638.492 | +33.34% | 516.65 | +0.55% |
| dcache-1way | cache | DCACHE_WAYS=1 | ok | 1.100201 | +0.00% | 288,847 | +0.00% | 34,101.238 | -0.37% | 501.47 | -2.40% |
| dcache-2way | cache | DCACHE_WAYS=2 | ok | 1.100201 | +0.00% | 288,847 | +0.00% | 34,083.212 | -0.42% | 506.68 | -1.39% |
| dcache-line-64 | cache | DCACHE_LINE_BYTES=64 | ok | 1.035369 | -5.89% | 298,935 | +3.49% | 35,098.987 | +2.55% | 478.73 | -6.83% |
| dcache-line-512 | cache | DCACHE_LINE_BYTES=512 | ok | 1.092879 | -0.67% | 288,965 | +0.04% | 33,974.993 | -0.74% | 487.16 | -5.19% |
| write-through | cache | DCACHE_WRITE_BACK=0, DCACHE_WAYS=1 | ok | 0.383015 | -65.19% | 1,158,605 | +301.11% | 35,093.277 | +2.53% | 487.39 | -5.14% |
| fast-hit-off | cache | FAST_HIT_RESPONSE=0 | ok | 1.079126 | -1.92% | 298,858 | +3.47% | 34,138.771 | -0.26% | 499.51 | -2.78% |
| pipelined-store-off | cache | PIPELINED_STORE_HITS=0 | ok | 1.077533 | -2.06% | 290,125 | +0.44% | 34,234.518 | +0.02% | 490.66 | -4.50% |
| fast-instr-off | cache | FAST_INSTRUCTION_RESPONSE=0 | ok | 1.087349 | -1.17% | 291,015 | +0.75% | 34,215.155 | -0.03% | 512.00 | -0.35% |
| rob16-prf48 | interaction | ROB_DEPTH=16, PRF_SIZE=48 | ok | 1.072512 | -2.52% | 295,977 | +2.47% | 30,174.790 | -11.84% | 526.75 | +2.52% |
| rob16-prf96 | interaction | ROB_DEPTH=16, PRF_SIZE=96 | ok | 1.072512 | -2.52% | 295,977 | +2.47% | 32,058.511 | -6.34% | 464.19 | -9.66% |
| rob64-prf48 | interaction | ROB_DEPTH=64, PRF_SIZE=48 | ok | 1.077235 | -2.09% | 299,568 | +3.71% | 40,089.598 | +17.13% | 376.47 | -26.73% |
| rob64-prf96 | interaction | ROB_DEPTH=64, PRF_SIZE=96 | ok | 1.100246 | +0.00% | 288,848 | +0.00% | 42,821.190 | +25.11% | 373.72 | -27.26% |

## Cycles per benchmark

| experiment | perf_median | perf_multiply | perf_qsort | perf_rsort | perf_towers | perf_vvadd |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| baseline | 8624 | 16694 | 132395 | 121282 | 5317 | 4535 |
| width-scalar | 10459 | 24604 | 182805 | 206997 | 6496 | 6306 |
| fetch-width-1 | 10052 | 23895 | 170445 | 205002 | 6270 | 6011 |
| issue-width-1 | 10548 | 24749 | 180967 | 206577 | 6364 | 6296 |
| rename-width-1 | 10530 | 24746 | 180988 | 206166 | 6332 | 6254 |
| commit-width-1 | 9691 | 23280 | 157223 | 206163 | 6261 | 6291 |
| no-predict | 11154 | 33479 | 171470 | 146811 | 5833 | 6000 |
| btb-16 | 9042 | 17627 | 133458 | 121294 | 5317 | 4535 |
| btb-256 | 8624 | 16694 | 131611 | 121282 | 5317 | 4535 |
| local-history-0 | 8866 | 16645 | 131852 | 121282 | 5418 | 4535 |
| local-history-2 | 8670 | 16645 | 132742 | 121282 | 5290 | 4535 |
| btb-index-plain | 8624 | 16694 | 132610 | 121282 | 5317 | 4535 |
| redirect-overlap-0 | 8624 | 16694 | 132395 | 121282 | 5317 | 4535 |
| response-bypass-0 | 8727 | 17433 | 133659 | 121317 | 5339 | 4542 |
| redirect-request-0 | 8712 | 17277 | 133467 | 121284 | 5342 | 4537 |
| fetch-queue-8 | 8648 | 16699 | 132550 | 121474 | 5314 | 4565 |
| fetch-queue-32 | 8568 | 16710 | 132111 | 120924 | 5359 | 4500 |
| fetch-outstanding-2 | 8624 | 16694 | 132395 | 121282 | 5317 | 4535 |
| fetch-outstanding-8 | 8624 | 16694 | 132395 | 121282 | 5317 | 4535 |
| rob-16 | 8666 | 16702 | 132757 | 127500 | 5704 | 4648 |
| rob-64 | 8624 | 16694 | 132395 | 121282 | 5331 | 4523 |
| prf-48 | 8648 | 16698 | 132676 | 131491 | 5432 | 4623 |
| prf-96 | 8624 | 16694 | 132395 | 121282 | 5317 | 4535 |
| iq-6 | 8624 | 16694 | 132438 | 125192 | 5516 | 4538 |
| iq-16 | 8624 | 16694 | 132396 | 121242 | 5319 | 4535 |
| lsq-8 | 8624 | 16695 | 132400 | 123116 | 5625 | 4548 |
| lsq-32 | 8624 | 16694 | 132395 | 121282 | 5326 | 4535 |
| mq-8 | 8624 | 16695 | 132391 | 121945 | 5412 | 4536 |
| mq-32 | 8624 | 16694 | 132395 | 120569 | 5317 | 4535 |
| checkpoints-4 | 8773 | 16702 | 132912 | 121722 | 5315 | 4637 |
| checkpoints-16 | 8614 | 16692 | 132398 | 120883 | 5317 | 4527 |
| no-select-load | 8806 | 16742 | 139616 | 123258 | 5386 | 4542 |
| no-execute-redirect | 8712 | 17277 | 133513 | 121284 | 5337 | 4537 |
| no-early-recovery | 9353 | 17310 | 150012 | 121116 | 5733 | 4620 |
| no-early-fetch | 8624 | 16694 | 132395 | 121282 | 5317 | 4535 |
| no-load-request-bypass | 8765 | 16743 | 137041 | 121273 | 5350 | 4541 |
| no-parallel-store | 8448 | 16685 | 130723 | 123724 | 5480 | 4880 |
| no-parallel-completion | 8646 | 16694 | 133180 | 124744 | 5317 | 4534 |
| train-execute | 8624 | 16590 | 132134 | 121277 | 5273 | 4544 |
| icache-1k | 8624 | 16694 | 132395 | 121282 | 5448 | 4535 |
| icache-4k | 8624 | 16694 | 132395 | 121282 | 5317 | 4535 |
| icache-line-64 | 8627 | 16714 | 132410 | 121335 | 5357 | 4533 |
| dcache-8k | 8612 | 16682 | 136085 | 486550 | 5298 | 4530 |
| dcache-16k | 8616 | 16686 | 132516 | 130643 | 5309 | 4527 |
| dcache-64k | 8640 | 16710 | 132411 | 121298 | 5333 | 4551 |
| dcache-1way | 8624 | 16694 | 132395 | 121282 | 5317 | 4535 |
| dcache-2way | 8624 | 16694 | 132395 | 121282 | 5317 | 4535 |
| dcache-line-64 | 9546 | 17014 | 134789 | 126832 | 5278 | 5476 |
| dcache-line-512 | 8704 | 16728 | 132235 | 121292 | 5433 | 4573 |
| write-through | 18177 | 18159 | 474694 | 604818 | 32631 | 10126 |
| fast-hit-off | 8915 | 16743 | 139035 | 124278 | 5351 | 4536 |
| pipelined-store-off | 8624 | 16698 | 132527 | 121748 | 5990 | 4538 |
| fast-instr-off | 8727 | 17434 | 133657 | 121317 | 5338 | 4542 |
| rob16-prf48 | 8666 | 16702 | 132757 | 127500 | 5704 | 4648 |
| rob16-prf96 | 8666 | 16702 | 132757 | 127500 | 5704 | 4648 |
| rob64-prf48 | 8648 | 16698 | 132676 | 131491 | 5432 | 4623 |
| rob64-prf96 | 8624 | 16694 | 132395 | 121282 | 5331 | 4522 |

## Notes

- `overrides` lists only parameters changed from the `student_top` defaults.
- `dIPC`, `dCycles`, `dArea`, and `dMHz` are relative to the baseline row.
- Cycles start after reset and include cold fills and the exit drain.
- All configurations were synthesized with the ABC submodule pinned by Yosys.
- Full machine-readable data is in `summary.json` and each experiment’s `results/<name>/result.json`.
