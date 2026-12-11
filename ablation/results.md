# 消融实验结果（16 个代表性配置）

- 脚本：`verification/runners/run_ablation.py`
- 基准：`baseline`，IPC = 1.100201，总周期 = 288,847
- 测量口径：官方 6 个 `perf_*`，`LATENCY=10`，`MAX_CYCLES=100000000`
- 综合：本轮未运行（本机缺少 Yosys/OpenSTA）；面积/频率列为空
- 矩阵 SHA-256：`b69a069d69574c20b42b7713d90dfe5efe6f57455736af90705b23b9632bef27`

| 实验 | 组 | 参数覆盖 | 状态 | IPC 几何平均 | ΔIPC | 总周期 | Δ周期 |
| --- | --- | --- | --- | ---: | ---: | ---: | ---: |
| baseline | baseline | default | ok | 1.100201 | +0.00% | 288,847 | +0.00% |
| width-scalar | width | FETCH_WIDTH=1, RENAME_WIDTH=1, ISSUE_WIDTH=1, COMMIT_WIDTH=1 | ok | 0.792552 | -27.96% | 437,667 | +51.52% |
| issue-width-1 | width | ISSUE_WIDTH=1 | ok | 0.795185 | -27.72% | 435,501 | +50.77% |
| rename-width-1 | width | RENAME_WIDTH=1 | ok | 0.797234 | -27.54% | 435,016 | +50.60% |
| commit-width-1 | width | COMMIT_WIDTH=1 | ok | 0.836749 | -23.95% | 408,909 | +41.57% |
| rob-64 | capacity | ROB_DEPTH=64 | ok | 1.100205 | +0.00% | 288,849 | +0.00% |
| prf-48 | capacity | PRF_SIZE=48 | ok | 1.077235 | -2.09% | 299,568 | +3.71% |
| lsq-32 | capacity | LSQ_DEPTH=32 | ok | 1.099891 | -0.03% | 288,856 | +0.00% |
| checkpoints-16 | capacity | BRANCH_CHECKPOINTS=16 | ok | 1.101361 | +0.11% | 288,431 | -0.14% |
| no-select-load | feature | SELECT_LOAD=0 | ok | 1.080672 | -1.78% | 298,350 | +3.29% |
| no-early-recovery | feature | EARLY_RECOVERY=0 | ok | 1.040485 | -5.43% | 308,144 | +6.68% |
| no-parallel-completion | feature | PARALLEL_COMPLETION=0 | ok | 1.093550 | -0.60% | 293,115 | +1.48% |
| train-execute | feature | TRAIN_EXECUTE=1 | ok | 1.102880 | +0.24% | 288,442 | -0.14% |
| icache-line-64 | cache | ICACHE_LINE_BYTES=64 | ok | 1.098525 | -0.15% | 288,976 | +0.04% |
| dcache-1way | cache | DCACHE_WAYS=1 | ok | 1.100201 | +0.00% | 288,847 | +0.00% |
| write-through | cache | DCACHE_WRITE_BACK=0, DCACHE_WAYS=1 | ok | 0.383015 | -65.19% | 1,158,605 | +301.11% |

## 各基准周期

| 实验 | perf_median | perf_multiply | perf_qsort | perf_rsort | perf_towers | perf_vvadd |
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

## 关键结论

- 双宽流水贡献最大：四宽度全 1 使 IPC 下降 27.96%，周期增加 51.52%。
- 提前恢复与提前 Load 是次重要收益：`EARLY_RECOVERY=0` 下降 5.43%，`SELECT_LOAD=0` 下降 1.78%。
- 写穿 D-Cache 代价极高：IPC 下降 65.19%，周期增加 301.11%。
- 当前负载下 ROB/LSQ/相联度已饱和：`ROB=64`、`LSQ=32`、`DCACHE_WAYS=1` 几乎无变化。
- 容量瓶颈更接近 PRF：`PRF=48` 下降 2.09%；更大窗口需要更多物理寄存器才能发挥。
- `TRAIN_EXECUTE=1` 略增 0.24%，但属于实验路径，未进入生产默认。
- `write-through`、`no-early-recovery`、窄发射等配置说明：面积/频率优化不能只看 IPC，需在容器内补综合数据。

完整逐项数据见 `results.json`；原始运行输出见 `summary.md` 和 `summary.json`。
