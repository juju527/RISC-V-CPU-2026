# RV32IM 消融实验结果

57 组全部完成六程序仿真、面积综合和静态时序分析。21 组的六项 IPC 几何平均 G 达到 1.0985，均通过 19 项官方正确性测试。其中 17 组同时满足第三阶段面积和频率要求，7 组还达到 500 MHz。

同频下 G 最高的是 **train-execute**（1.102880）。按各自估算最高频率计算，达到第三阶段要求的配置中 **baseline** 和 **no-early-fetch** 的 G × MHz 最高，为 565.282。

[复跑与校验](README.md) · [机器可读结果](results.json) · [逐程序周期](#逐程序周期) · [面积分解与最差路径](#面积分解与最差路径)

## 读表方法

配置名链接到原始综合报告。ΔG 和吞吐量变化均相对双宽基线。吞吐量按六程序等权计算，单位为百万条指令每秒，并假设外存延迟固定为 10 拍。裕量按 2 ns 目标计算。表格保留有限小数，判断门槛使用原始值。

末列按[课程要求](../docs/course/framework-ZH.md)标注。第三阶段要求 G ≥ 1.0985、含 SRAM 面积 ≤ 36,000 μm²、估计最高频率 ≥ 300 MHz。达到 400 或 500 MHz 时分别加 2 或 4 分。未达第三阶段的行列出限制项。所有分档都是本地估算。`baseline` 和 `no-early-fetch` 的映射网表完全相同，覆盖统计按配置计数。

## 满足第三阶段且达到 500 MHz 的配置

按 G × MHz 从高到低排列。固定 500 MHz 时，两位局部历史的 G 最高。直接索引 BTB 的面积最小。

| 配置 | 变化参数 | G | ΔG | 面积 / μm² | MHz | 裕量 / ps | G × MHz | 吞吐量变化 | 本地分档或限制项 |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| [baseline](results/baseline/synth/report.json) | 默认值 | 1.100201 | 0.000% | 34,226.892 | 513.798 | +53.848 | 565.282 | 0.000% | 阶段 3 +4 |
| [no-early-fetch](results/no-early-fetch/synth/report.json) | `EARLY_FETCH=0` | 1.100201 | 0.000% | 34,226.892 | 513.798 | +53.848 | 565.282 | 0.000% | 阶段 3 +4 |
| [btb-index-plain](results/btb-index-plain/synth/report.json) | `BTB_INDEX_XOR=0` | 1.099904 | -0.027% | 34,039.233 | 510.723 | +42.140 | 561.746 | -0.625% | 阶段 3 +4 |
| [local-history-2](results/local-history-2/synth/report.json) | `LOCAL_HISTORY_BITS=2` | 1.100218 | +0.002% | 34,513.491 | 509.706 | +38.473 | 560.788 | -0.795% | 阶段 3 +4 |
| [fetch-outstanding-8](results/fetch-outstanding-8/synth/report.json) | `FETCH_OUTSTANDING=8` | 1.100201 | 0.000% | 34,363.711 | 507.937 | +32.178 | 558.832 | -1.141% | 阶段 3 +4 |
| [dcache-2way](results/dcache-2way/synth/report.json) | `DCACHE_WAYS=2` | 1.100201 | 0.000% | 34,083.212 | 506.680 | +27.070 | 557.450 | -1.385% | 阶段 3 +4 |
| [dcache-1way](results/dcache-1way/synth/report.json) | `DCACHE_WAYS=1` | 1.100201 | 0.000% | 34,101.238 | 501.469 | +5.888 | 551.717 | -2.400% | 阶段 3 +4 |

## 默认配置

| 配置 | 变化参数 | G | ΔG | 面积 / μm² | MHz | 裕量 / ps | G × MHz | 吞吐量变化 | 本地分档或限制项 |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| [baseline](results/baseline/synth/report.json) | 默认值 | 1.100201 | 0.000% | 34,226.892 | 513.798 | +53.848 | 565.282 | 0.000% | 阶段 3 +4 |

## 流水线宽度

| 配置 | 变化参数 | G | ΔG | 面积 / μm² | MHz | 裕量 / ps | G × MHz | 吞吐量变化 | 本地分档或限制项 |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| [width-scalar](results/width-scalar/synth/report.json) | `FETCH_WIDTH=1`，`RENAME_WIDTH=1`，`ISSUE_WIDTH=1`，`COMMIT_WIDTH=1` | 0.792552 | -27.963% | 31,451.458 | 507.685 | +30.433 | 402.366 | -28.820% | IPC |
| [fetch-width-1](results/fetch-width-1/synth/report.json) | `FETCH_WIDTH=1` | 0.823790 | -25.124% | 33,665.694 | 506.680 | +27.166 | 417.398 | -26.161% | IPC |
| [issue-width-1](results/issue-width-1/synth/report.json) | `ISSUE_WIDTH=1` | 0.795185 | -27.724% | 32,585.651 | 494.925 | -19.536 | 393.557 | -30.379% | IPC |
| [rename-width-1](results/rename-width-1/synth/report.json) | `RENAME_WIDTH=1` | 0.797234 | -27.537% | 33,572.002 | 495.884 | -16.543 | 395.335 | -30.064% | IPC |
| [commit-width-1](results/commit-width-1/synth/report.json) | `COMMIT_WIDTH=1` | 0.836749 | -23.946% | 33,753.349 | 492.071 | -31.347 | 411.740 | -27.162% | IPC |

## 分支预测与取指

| 配置 | 变化参数 | G | ΔG | 面积 / μm² | MHz | 裕量 / ps | G × MHz | 吞吐量变化 | 本地分档或限制项 |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| [no-predict](results/no-predict/synth/report.json) | `PREDICT_ENABLE=0` | 0.818409 | -25.613% | 28,909.144 | 496.124 | -14.768 | 406.032 | -28.172% | IPC |
| [btb-16](results/btb-16/synth/report.json) | `BTB_ENTRIES=16` | 1.080249 | -1.814% | 31,229.244 | 493.970 | -23.912 | 533.611 | -5.603% | IPC |
| [btb-256](results/btb-256/synth/report.json) | `BTB_ENTRIES=256` | 1.101291 | +0.099% | 46,216.522 | 498.539 | -5.321 | 549.037 | -2.874% | 面积 |
| [local-history-0](results/local-history-0/synth/report.json) | `LOCAL_HISTORY_BITS=0` | 1.092993 | -0.655% | 33,717.146 | 512.000 | +47.359 | 559.612 | -1.003% | IPC |
| [local-history-2](results/local-history-2/synth/report.json) | `LOCAL_HISTORY_BITS=2` | 1.100218 | +0.002% | 34,513.491 | 509.706 | +38.473 | 560.788 | -0.795% | 阶段 3 +4 |
| [btb-index-plain](results/btb-index-plain/synth/report.json) | `BTB_INDEX_XOR=0` | 1.099904 | -0.027% | 34,039.233 | 510.723 | +42.140 | 561.746 | -0.625% | 阶段 3 +4 |
| [redirect-overlap-0](results/redirect-overlap-0/synth/report.json) | `REDIRECT_OVERLAP=0` | 1.100201 | 0.000% | 33,942.524 | 480.075 | -82.670 | 528.179 | -6.564% | 阶段 3 +2 |
| [response-bypass-0](results/response-bypass-0/synth/report.json) | `RESPONSE_BYPASS=0` | 1.087322 | -1.171% | 33,928.192 | 494.447 | -21.724 | 537.623 | -4.893% | IPC |
| [redirect-request-0](results/redirect-request-0/synth/report.json) | `REDIRECT_REQUEST=0` | 1.089673 | -0.957% | 33,490.427 | 508.189 | +32.842 | 553.760 | -2.038% | IPC |
| [fetch-queue-8](results/fetch-queue-8/synth/report.json) | `FETCH_QUEUE_DEPTH=8` | 1.098029 | -0.197% | 33,619.140 | 496.365 | -14.297 | 545.023 | -3.584% | IPC |
| [fetch-queue-32](results/fetch-queue-32/synth/report.json) | `FETCH_QUEUE_DEPTH=32` | 1.102136 | +0.176% | 34,955.484 | 485.769 | -58.515 | 535.383 | -5.289% | 阶段 3 +2 |
| [fetch-outstanding-2](results/fetch-outstanding-2/synth/report.json) | `FETCH_OUTSTANDING=2` | 1.100201 | 0.000% | 34,024.041 | 499.756 | -0.689 | 549.832 | -2.733% | 阶段 3 +2 |
| [fetch-outstanding-8](results/fetch-outstanding-8/synth/report.json) | `FETCH_OUTSTANDING=8` | 1.100201 | 0.000% | 34,363.711 | 507.937 | +32.178 | 558.832 | -1.141% | 阶段 3 +4 |

## 乱序窗口和队列

| 配置 | 变化参数 | G | ΔG | 面积 / μm² | MHz | 裕量 / ps | G × MHz | 吞吐量变化 | 本地分档或限制项 |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| [rob-16](results/rob-16/synth/report.json) | `ROB_DEPTH=16` | 1.072512 | -2.517% | 30,619.902 | 479.850 | -83.020 | 514.645 | -8.958% | IPC |
| [rob-64](results/rob-64/synth/report.json) | `ROB_DEPTH=64` | 1.100205 | 0.000% | 40,803.887 | 384.384 | -600.914 | 422.902 | -25.187% | 面积 |
| [prf-48](results/prf-48/synth/report.json) | `PRF_SIZE=48` | 1.077235 | -2.087% | 33,571.755 | 505.180 | +20.909 | 544.197 | -3.730% | IPC |
| [prf-96](results/prf-96/synth/report.json) | `PRF_SIZE=96` | 1.100201 | 0.000% | 35,649.448 | 475.615 | -102.085 | 523.273 | -7.431% | 阶段 3 +2 |
| [iq-6](results/iq-6/synth/report.json) | `IQ_DEPTH=6` | 1.087538 | -1.151% | 31,905.261 | 510.469 | +41.879 | 555.154 | -1.792% | IPC |
| [iq-16](results/iq-16/synth/report.json) | `IQ_DEPTH=16` | 1.100192 | -0.001% | 35,655.455 | 481.656 | -75.271 | 529.914 | -6.257% | 阶段 3 +2 |
| [lsq-8](results/lsq-8/synth/report.json) | `LSQ_DEPTH=8` | 1.086665 | -1.230% | 34,103.035 | 500.733 | +3.789 | 544.129 | -3.742% | IPC |
| [lsq-32](results/lsq-32/synth/report.json) | `LSQ_DEPTH=32` | 1.099891 | -0.028% | 34,222.300 | 491.599 | -33.393 | 540.705 | -4.348% | 阶段 3 +2 |
| [mq-8](results/mq-8/synth/report.json) | `MEM_QUEUE_DEPTH=8` | 1.095917 | -0.389% | 33,340.078 | 506.179 | +24.776 | 554.730 | -1.867% | IPC |
| [mq-32](results/mq-32/synth/report.json) | `MEM_QUEUE_DEPTH=32` | 1.101283 | +0.098% | 36,130.836 | 478.058 | -91.133 | 526.477 | -6.865% | 面积 |
| [checkpoints-4](results/checkpoints-4/synth/report.json) | `BRANCH_CHECKPOINTS=4` | 1.091618 | -0.780% | 33,752.722 | 487.619 | -49.893 | 532.294 | -5.836% | IPC |
| [checkpoints-16](results/checkpoints-16/synth/report.json) | `BRANCH_CHECKPOINTS=16` | 1.101361 | +0.105% | 34,892.542 | 469.725 | -127.998 | 517.336 | -8.482% | 阶段 3 +2 |

## 调度与恢复

| 配置 | 变化参数 | G | ΔG | 面积 / μm² | MHz | 裕量 / ps | G × MHz | 吞吐量变化 | 本地分档或限制项 |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| [no-select-load](results/no-select-load/synth/report.json) | `SELECT_LOAD=0` | 1.080672 | -1.775% | 31,323.271 | 554.113 | +195.707 | 598.814 | +5.932% | IPC |
| [no-execute-redirect](results/no-execute-redirect/synth/report.json) | `EXECUTE_REDIRECT=0` | 1.089781 | -0.947% | 34,197.630 | 485.538 | -58.906 | 529.130 | -6.395% | IPC |
| [no-early-recovery](results/no-early-recovery/synth/report.json) | `EARLY_RECOVERY=0` | 1.040485 | -5.428% | 33,493.416 | 490.892 | -36.834 | 510.765 | -9.644% | IPC |
| [no-early-fetch](results/no-early-fetch/synth/report.json) | `EARLY_FETCH=0` | 1.100201 | 0.000% | 34,226.892 | 513.798 | +53.848 | 565.282 | 0.000% | 阶段 3 +4 |
| [no-load-request-bypass](results/no-load-request-bypass/synth/report.json) | `LOAD_REQUEST_BYPASS=0` | 1.089059 | -1.013% | 34,307.155 | 506.179 | +24.476 | 551.259 | -2.481% | IPC |
| [no-parallel-store](results/no-parallel-store/synth/report.json) | `PARALLEL_STORE_ENQUEUE=0` | 1.083897 | -1.482% | 34,159.883 | 488.084 | -47.951 | 529.033 | -6.413% | IPC |
| [no-parallel-completion](results/no-parallel-completion/synth/report.json) | `PARALLEL_COMPLETION=0` | 1.093550 | -0.605% | 33,267.514 | 476.723 | -97.309 | 521.320 | -7.777% | IPC |
| [train-execute](results/train-execute/synth/report.json) | `TRAIN_EXECUTE=1` | 1.102880 | +0.243% | 32,728.331 | 475.174 | -104.118 | 524.060 | -7.292% | 阶段 3 +2 |

## 缓存

| 配置 | 变化参数 | G | ΔG | 面积 / μm² | MHz | 裕量 / ps | G × MHz | 吞吐量变化 | 本地分档或限制项 |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| [icache-1k](results/icache-1k/synth/report.json) | `ICACHE_BYTES=1024` | 1.095747 | -0.405% | 33,733.086 | 501.469 | +5.864 | 549.484 | -2.795% | IPC |
| [icache-4k](results/icache-4k/synth/report.json) | `ICACHE_BYTES=4096` | 1.100201 | 0.000% | 34,645.943 | 482.564 | -71.850 | 530.917 | -6.079% | 阶段 3 +2 |
| [icache-line-64](results/icache-line-64/synth/report.json) | `ICACHE_LINE_BYTES=64` | 1.098525 | -0.152% | 34,043.967 | 476.279 | -99.206 | 523.204 | -7.444% | 阶段 3 +2 |
| [dcache-8k](results/dcache-8k/synth/report.json) | `DCACHE_BYTES=8192` | 0.869799 | -20.942% | 25,476.679 | 468.221 | -135.180 | 407.259 | -27.955% | IPC |
| [dcache-16k](results/dcache-16k/synth/report.json) | `DCACHE_BYTES=16384` | 1.087334 | -1.170% | 28,406.146 | 496.124 | -14.962 | 539.453 | -4.569% | IPC |
| [dcache-64k](results/dcache-64k/synth/report.json) | `DCACHE_BYTES=65536` | 1.098444 | -0.160% | 45,638.492 | 516.650 | +65.072 | 567.511 | +0.394% | IPC、面积 |
| [dcache-1way](results/dcache-1way/synth/report.json) | `DCACHE_WAYS=1` | 1.100201 | 0.000% | 34,101.238 | 501.469 | +5.888 | 551.717 | -2.400% | 阶段 3 +4 |
| [dcache-2way](results/dcache-2way/synth/report.json) | `DCACHE_WAYS=2` | 1.100201 | 0.000% | 34,083.212 | 506.680 | +27.070 | 557.450 | -1.385% | 阶段 3 +4 |
| [dcache-line-64](results/dcache-line-64/synth/report.json) | `DCACHE_LINE_BYTES=64` | 1.035369 | -5.893% | 35,098.987 | 478.728 | -88.202 | 495.660 | -12.316% | IPC |
| [dcache-line-512](results/dcache-line-512/synth/report.json) | `DCACHE_LINE_BYTES=512` | 1.092879 | -0.666% | 33,974.993 | 487.155 | -51.881 | 532.401 | -5.817% | IPC |
| [write-through](results/write-through/synth/report.json) | `DCACHE_WRITE_BACK=0`，`DCACHE_WAYS=1` | 0.383015 | -65.187% | 35,093.277 | 487.387 | -51.638 | 186.676 | -66.976% | IPC |
| [fast-hit-off](results/fast-hit-off/synth/report.json) | `FAST_HIT_RESPONSE=0` | 1.079126 | -1.916% | 34,138.771 | 499.512 | -1.011 | 539.037 | -4.643% | IPC |
| [pipelined-store-off](results/pipelined-store-off/synth/report.json) | `PIPELINED_STORE_HITS=0` | 1.077533 | -2.060% | 34,234.518 | 490.656 | -37.437 | 528.698 | -6.472% | IPC |
| [fast-instr-off](results/fast-instr-off/synth/report.json) | `FAST_INSTRUCTION_RESPONSE=0` | 1.087349 | -1.168% | 34,215.155 | 512.000 | +47.737 | 556.723 | -1.514% | IPC |

## ROB 与 PRF 交叉点

| 配置 | 变化参数 | G | ΔG | 面积 / μm² | MHz | 裕量 / ps | G × MHz | 吞吐量变化 | 本地分档或限制项 |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| [rob16-prf48](results/rob16-prf48/synth/report.json) | `ROB_DEPTH=16`，`PRF_SIZE=48` | 1.072512 | -2.517% | 30,174.790 | 526.749 | +101.744 | 564.945 | -0.060% | IPC |
| [rob16-prf96](results/rob16-prf96/synth/report.json) | `ROB_DEPTH=16`，`PRF_SIZE=96` | 1.072512 | -2.517% | 32,058.511 | 464.189 | -153.793 | 497.848 | -11.929% | IPC |
| [rob64-prf48](results/rob64-prf48/synth/report.json) | `ROB_DEPTH=64`，`PRF_SIZE=48` | 1.077235 | -2.087% | 40,089.598 | 376.471 | -655.357 | 405.547 | -28.257% | IPC、面积 |
| [rob64-prf96](results/rob64-prf96/synth/report.json) | `ROB_DEPTH=64`，`PRF_SIZE=96` | 1.100246 | +0.004% | 42,821.190 | 373.723 | -674.958 | 411.187 | -27.260% | 面积 |

## 逐程序周期

配置名链接到逐项仿真记录。程序名省略 `perf_` 前缀。最后一列为 19 项官方正确性测试的通过数，未跑的配置标为“未测”。

| 配置 | median | multiply | qsort | rsort | towers | vvadd | 总周期 | 正确性 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| [baseline](results/baseline/result.json) | 8,624 | 16,694 | 132,395 | 121,282 | 5,317 | 4,535 | 288,847 | [19 / 19](results/baseline/correctness.log) |
| [width-scalar](results/width-scalar/result.json) | 10,459 | 24,604 | 182,805 | 206,997 | 6,496 | 6,306 | 437,667 | 未测 |
| [fetch-width-1](results/fetch-width-1/result.json) | 10,052 | 23,895 | 170,445 | 205,002 | 6,270 | 6,011 | 421,675 | 未测 |
| [issue-width-1](results/issue-width-1/result.json) | 10,548 | 24,749 | 180,967 | 206,577 | 6,364 | 6,296 | 435,501 | 未测 |
| [rename-width-1](results/rename-width-1/result.json) | 10,530 | 24,746 | 180,988 | 206,166 | 6,332 | 6,254 | 435,016 | 未测 |
| [commit-width-1](results/commit-width-1/result.json) | 9,691 | 23,280 | 157,223 | 206,163 | 6,261 | 6,291 | 408,909 | 未测 |
| [no-predict](results/no-predict/result.json) | 11,154 | 33,479 | 171,470 | 146,811 | 5,833 | 6,000 | 374,747 | 未测 |
| [btb-16](results/btb-16/result.json) | 9,042 | 17,627 | 133,458 | 121,294 | 5,317 | 4,535 | 291,273 | 未测 |
| [btb-256](results/btb-256/result.json) | 8,624 | 16,694 | 131,611 | 121,282 | 5,317 | 4,535 | 288,063 | [19 / 19](results/btb-256/correctness.log) |
| [local-history-0](results/local-history-0/result.json) | 8,866 | 16,645 | 131,852 | 121,282 | 5,418 | 4,535 | 288,598 | 未测 |
| [local-history-2](results/local-history-2/result.json) | 8,670 | 16,645 | 132,742 | 121,282 | 5,290 | 4,535 | 289,164 | [19 / 19](results/local-history-2/correctness.log) |
| [btb-index-plain](results/btb-index-plain/result.json) | 8,624 | 16,694 | 132,610 | 121,282 | 5,317 | 4,535 | 289,062 | [19 / 19](results/btb-index-plain/correctness.log) |
| [redirect-overlap-0](results/redirect-overlap-0/result.json) | 8,624 | 16,694 | 132,395 | 121,282 | 5,317 | 4,535 | 288,847 | [19 / 19](results/redirect-overlap-0/correctness.log) |
| [response-bypass-0](results/response-bypass-0/result.json) | 8,727 | 17,433 | 133,659 | 121,317 | 5,339 | 4,542 | 291,017 | 未测 |
| [redirect-request-0](results/redirect-request-0/result.json) | 8,712 | 17,277 | 133,467 | 121,284 | 5,342 | 4,537 | 290,619 | 未测 |
| [fetch-queue-8](results/fetch-queue-8/result.json) | 8,648 | 16,699 | 132,550 | 121,474 | 5,314 | 4,565 | 289,250 | 未测 |
| [fetch-queue-32](results/fetch-queue-32/result.json) | 8,568 | 16,710 | 132,111 | 120,924 | 5,359 | 4,500 | 288,172 | [19 / 19](results/fetch-queue-32/correctness.log) |
| [fetch-outstanding-2](results/fetch-outstanding-2/result.json) | 8,624 | 16,694 | 132,395 | 121,282 | 5,317 | 4,535 | 288,847 | [19 / 19](results/fetch-outstanding-2/correctness.log) |
| [fetch-outstanding-8](results/fetch-outstanding-8/result.json) | 8,624 | 16,694 | 132,395 | 121,282 | 5,317 | 4,535 | 288,847 | [19 / 19](results/fetch-outstanding-8/correctness.log) |
| [rob-16](results/rob-16/result.json) | 8,666 | 16,702 | 132,757 | 127,500 | 5,704 | 4,648 | 295,977 | 未测 |
| [rob-64](results/rob-64/result.json) | 8,624 | 16,694 | 132,395 | 121,282 | 5,331 | 4,523 | 288,849 | [19 / 19](results/rob-64/correctness.log) |
| [prf-48](results/prf-48/result.json) | 8,648 | 16,698 | 132,676 | 131,491 | 5,432 | 4,623 | 299,568 | 未测 |
| [prf-96](results/prf-96/result.json) | 8,624 | 16,694 | 132,395 | 121,282 | 5,317 | 4,535 | 288,847 | [19 / 19](results/prf-96/correctness.log) |
| [iq-6](results/iq-6/result.json) | 8,624 | 16,694 | 132,438 | 125,192 | 5,516 | 4,538 | 293,002 | 未测 |
| [iq-16](results/iq-16/result.json) | 8,624 | 16,694 | 132,396 | 121,242 | 5,319 | 4,535 | 288,810 | [19 / 19](results/iq-16/correctness.log) |
| [lsq-8](results/lsq-8/result.json) | 8,624 | 16,695 | 132,400 | 123,116 | 5,625 | 4,548 | 291,008 | 未测 |
| [lsq-32](results/lsq-32/result.json) | 8,624 | 16,694 | 132,395 | 121,282 | 5,326 | 4,535 | 288,856 | [19 / 19](results/lsq-32/correctness.log) |
| [mq-8](results/mq-8/result.json) | 8,624 | 16,695 | 132,391 | 121,945 | 5,412 | 4,536 | 289,603 | 未测 |
| [mq-32](results/mq-32/result.json) | 8,624 | 16,694 | 132,395 | 120,569 | 5,317 | 4,535 | 288,134 | [19 / 19](results/mq-32/correctness.log) |
| [checkpoints-4](results/checkpoints-4/result.json) | 8,773 | 16,702 | 132,912 | 121,722 | 5,315 | 4,637 | 290,061 | 未测 |
| [checkpoints-16](results/checkpoints-16/result.json) | 8,614 | 16,692 | 132,398 | 120,883 | 5,317 | 4,527 | 288,431 | [19 / 19](results/checkpoints-16/correctness.log) |
| [no-select-load](results/no-select-load/result.json) | 8,806 | 16,742 | 139,616 | 123,258 | 5,386 | 4,542 | 298,350 | 未测 |
| [no-execute-redirect](results/no-execute-redirect/result.json) | 8,712 | 17,277 | 133,513 | 121,284 | 5,337 | 4,537 | 290,660 | 未测 |
| [no-early-recovery](results/no-early-recovery/result.json) | 9,353 | 17,310 | 150,012 | 121,116 | 5,733 | 4,620 | 308,144 | 未测 |
| [no-early-fetch](results/no-early-fetch/result.json) | 8,624 | 16,694 | 132,395 | 121,282 | 5,317 | 4,535 | 288,847 | [19 / 19](results/no-early-fetch/correctness.log) |
| [no-load-request-bypass](results/no-load-request-bypass/result.json) | 8,765 | 16,743 | 137,041 | 121,273 | 5,350 | 4,541 | 293,713 | 未测 |
| [no-parallel-store](results/no-parallel-store/result.json) | 8,448 | 16,685 | 130,723 | 123,724 | 5,480 | 4,880 | 289,940 | 未测 |
| [no-parallel-completion](results/no-parallel-completion/result.json) | 8,646 | 16,694 | 133,180 | 124,744 | 5,317 | 4,534 | 293,115 | 未测 |
| [train-execute](results/train-execute/result.json) | 8,624 | 16,590 | 132,134 | 121,277 | 5,273 | 4,544 | 288,442 | [19 / 19](results/train-execute/correctness.log) |
| [icache-1k](results/icache-1k/result.json) | 8,624 | 16,694 | 132,395 | 121,282 | 5,448 | 4,535 | 288,978 | 未测 |
| [icache-4k](results/icache-4k/result.json) | 8,624 | 16,694 | 132,395 | 121,282 | 5,317 | 4,535 | 288,847 | [19 / 19](results/icache-4k/correctness.log) |
| [icache-line-64](results/icache-line-64/result.json) | 8,627 | 16,714 | 132,410 | 121,335 | 5,357 | 4,533 | 288,976 | [19 / 19](results/icache-line-64/correctness.log) |
| [dcache-8k](results/dcache-8k/result.json) | 8,612 | 16,682 | 136,085 | 486,550 | 5,298 | 4,530 | 657,757 | 未测 |
| [dcache-16k](results/dcache-16k/result.json) | 8,616 | 16,686 | 132,516 | 130,643 | 5,309 | 4,527 | 298,297 | 未测 |
| [dcache-64k](results/dcache-64k/result.json) | 8,640 | 16,710 | 132,411 | 121,298 | 5,333 | 4,551 | 288,943 | 未测 |
| [dcache-1way](results/dcache-1way/result.json) | 8,624 | 16,694 | 132,395 | 121,282 | 5,317 | 4,535 | 288,847 | [19 / 19](results/dcache-1way/correctness.log) |
| [dcache-2way](results/dcache-2way/result.json) | 8,624 | 16,694 | 132,395 | 121,282 | 5,317 | 4,535 | 288,847 | [19 / 19](results/dcache-2way/correctness.log) |
| [dcache-line-64](results/dcache-line-64/result.json) | 9,546 | 17,014 | 134,789 | 126,832 | 5,278 | 5,476 | 298,935 | 未测 |
| [dcache-line-512](results/dcache-line-512/result.json) | 8,704 | 16,728 | 132,235 | 121,292 | 5,433 | 4,573 | 288,965 | 未测 |
| [write-through](results/write-through/result.json) | 18,177 | 18,159 | 474,694 | 604,818 | 32,631 | 10,126 | 1,158,605 | 未测 |
| [fast-hit-off](results/fast-hit-off/result.json) | 8,915 | 16,743 | 139,035 | 124,278 | 5,351 | 4,536 | 298,858 | 未测 |
| [pipelined-store-off](results/pipelined-store-off/result.json) | 8,624 | 16,698 | 132,527 | 121,748 | 5,990 | 4,538 | 290,125 | 未测 |
| [fast-instr-off](results/fast-instr-off/result.json) | 8,727 | 17,434 | 133,657 | 121,317 | 5,338 | 4,542 | 291,015 | 未测 |
| [rob16-prf48](results/rob16-prf48/result.json) | 8,666 | 16,702 | 132,757 | 127,500 | 5,704 | 4,648 | 295,977 | 未测 |
| [rob16-prf96](results/rob16-prf96/result.json) | 8,666 | 16,702 | 132,757 | 127,500 | 5,704 | 4,648 | 295,977 | 未测 |
| [rob64-prf48](results/rob64-prf48/result.json) | 8,648 | 16,698 | 132,676 | 131,491 | 5,432 | 4,623 | 299,568 | 未测 |
| [rob64-prf96](results/rob64-prf96/result.json) | 8,624 | 16,694 | 132,395 | 121,282 | 5,331 | 4,522 | 288,848 | [19 / 19](results/rob64-prf96/correctness.log) |

## 面积分解与最差路径

面积单位均为 μm²。配置名链接到 OpenSTA 的前五条最差路径。表内显示最差路径起点，端点与具体延迟可在原始报告中查看。

| 配置 | 组合 | 时序 | SRAM | Δ总面积 | 最小周期 / ns | 最差路径起点 |
| --- | ---: | ---: | ---: | ---: | ---: | --- |
| [baseline](results/baseline/synth/timing.rpt) | 15,096.292 | 7,318.868 | 11,811.732 | 0.000% | 1.946289 | `_399537_/QN` |
| [width-scalar](results/width-scalar/synth/timing.rpt) | 12,430.791 | 7,208.935 | 11,811.732 | -8.109% | 1.969727 | `memory.write_back.data_cache.arrays[2].tags.lane_0/rd_out[0]` |
| [fetch-width-1](results/fetch-width-1/synth/timing.rpt) | 14,539.759 | 7,314.203 | 11,811.732 | -1.640% | 1.973633 | `_390595_/QN` |
| [issue-width-1](results/issue-width-1/synth/timing.rpt) | 13,508.414 | 7,265.506 | 11,811.732 | -4.795% | 2.020508 | `memory.instruction_cache.per_line_tags.tag_array.lane_0/rd_out[8]` |
| [rename-width-1](results/rename-width-1/synth/timing.rpt) | 14,444.902 | 7,315.369 | 11,811.732 | -1.913% | 2.016602 | `_386669_/QN` |
| [commit-width-1](results/commit-width-1/synth/timing.rpt) | 14,622.749 | 7,318.868 | 11,811.732 | -1.384% | 2.032227 | `_413654_/QN` |
| [no-predict](results/no-predict/synth/timing.rpt) | 11,865.233 | 5,232.179 | 11,811.732 | -15.537% | 2.015625 | `_313807_/QN` |
| [btb-16](results/btb-16/synth/timing.rpt) | 13,190.395 | 6,227.118 | 11,811.732 | -8.758% | 2.024414 | `_351264_/QN` |
| [btb-256](results/btb-256/synth/timing.rpt) | 22,718.920 | 11,685.870 | 11,811.732 | +35.030% | 2.005859 | `_606294_/QN` |
| [local-history-0](results/local-history-0/synth/timing.rpt) | 14,717.183 | 7,188.232 | 11,811.732 | -1.489% | 1.953125 | `_390409_/QN` |
| [local-history-2](results/local-history-2/synth/timing.rpt) | 15,289.579 | 7,412.180 | 11,811.732 | +0.837% | 1.961914 | `_428212_/QN` |
| [btb-index-plain](results/btb-index-plain/synth/timing.rpt) | 14,908.633 | 7,318.868 | 11,811.732 | -0.548% | 1.958008 | `_420398_/QN` |
| [redirect-overlap-0](results/redirect-overlap-0/synth/timing.rpt) | 14,811.341 | 7,319.452 | 11,811.732 | -0.831% | 2.083008 | `_393582_/QN` |
| [response-bypass-0](results/response-bypass-0/synth/timing.rpt) | 14,797.592 | 7,318.868 | 11,811.732 | -0.873% | 2.022461 | `_393497_/QN` |
| [redirect-request-0](results/redirect-request-0/synth/timing.rpt) | 14,359.827 | 7,318.868 | 11,811.732 | -2.152% | 1.967773 | `_383243_/QN` |
| [fetch-queue-8](results/fetch-queue-8/synth/timing.rpt) | 14,717.737 | 7,089.671 | 11,811.732 | -1.776% | 2.014648 | `_387693_/QN` |
| [fetch-queue-32](results/fetch-queue-32/synth/timing.rpt) | 15,366.781 | 7,776.972 | 11,811.732 | +2.129% | 2.058594 | `_434323_/QN` |
| [fetch-outstanding-2](results/fetch-outstanding-2/synth/timing.rpt) | 14,951.469 | 7,260.840 | 11,811.732 | -0.593% | 2.000977 | `_397470_/QN` |
| [fetch-outstanding-8](results/fetch-outstanding-8/synth/timing.rpt) | 15,117.638 | 7,434.342 | 11,811.732 | +0.400% | 1.968750 | `_403764_/QN` |
| [rob-16](results/rob-16/synth/timing.rpt) | 12,388.305 | 6,419.866 | 11,811.732 | -10.538% | 2.083984 | `_352073_/QN` |
| [rob-64](results/rob-64/synth/timing.rpt) | 19,892.485 | 9,099.670 | 11,811.732 | +19.216% | 2.601562 | `_525228_/QN` |
| [prf-48](results/prf-48/synth/timing.rpt) | 14,599.785 | 7,160.238 | 11,811.732 | -1.914% | 1.979492 | `memory.write_back.data_cache.arrays[0].tags.lane_0/rd_out[9]` |
| [prf-96](results/prf-96/synth/timing.rpt) | 16,073.284 | 7,764.433 | 11,811.732 | +4.156% | 2.102539 | `_447890_/QN` |
| [iq-6](results/iq-6/synth/timing.rpt) | 13,154.324 | 6,939.205 | 11,811.732 | -6.783% | 1.958984 | `_351858_/QN` |
| [iq-16](results/iq-16/synth/timing.rpt) | 16,260.083 | 7,583.641 | 11,811.732 | +4.174% | 2.076172 | `_426882_/QN` |
| [lsq-8](results/lsq-8/synth/timing.rpt) | 14,972.727 | 7,318.577 | 11,811.732 | -0.362% | 1.997070 | `memory.write_back.data_cache.arrays[2].tags.lane_0/rd_out[3]` |
| [lsq-32](results/lsq-32/synth/timing.rpt) | 15,091.408 | 7,319.160 | 11,811.732 | -0.013% | 2.034180 | `_400354_/QN` |
| [mq-8](results/mq-8/synth/timing.rpt) | 14,579.519 | 6,948.828 | 11,811.732 | -2.591% | 1.975586 | `_383290_/QN` |
| [mq-32](results/mq-32/synth/timing.rpt) | 16,261.613 | 8,057.491 | 11,811.732 | +5.563% | 2.091797 | `_433137_/QN` |
| [checkpoints-4](results/checkpoints-4/synth/timing.rpt) | 14,862.692 | 7,078.298 | 11,811.732 | -1.385% | 2.050781 | `_416000_/QN` |
| [checkpoints-16](results/checkpoints-16/synth/timing.rpt) | 15,290.425 | 7,790.386 | 11,811.732 | +1.945% | 2.128906 | `memory.instruction_cache.per_line_tags.tag_array.lane_0/rd_out[4]` |
| [no-select-load](results/no-select-load/synth/timing.rpt) | 12,304.645 | 7,206.894 | 11,811.732 | -8.483% | 1.804688 | `_360692_/QN` |
| [no-execute-redirect](results/no-execute-redirect/synth/timing.rpt) | 15,067.030 | 7,318.868 | 11,811.732 | -0.085% | 2.059570 | `_398897_/QN` |
| [no-early-recovery](results/no-early-recovery/synth/timing.rpt) | 14,470.708 | 7,210.976 | 11,811.732 | -2.143% | 2.037109 | `_383223_/QN` |
| [no-early-fetch](results/no-early-fetch/synth/timing.rpt) | 15,096.292 | 7,318.868 | 11,811.732 | 0.000% | 1.946289 | `_399537_/QN` |
| [no-load-request-bypass](results/no-load-request-bypass/synth/timing.rpt) | 15,176.555 | 7,318.868 | 11,811.732 | +0.235% | 1.975586 | `_401247_/QN` |
| [no-parallel-store](results/no-parallel-store/synth/timing.rpt) | 15,029.283 | 7,318.868 | 11,811.732 | -0.196% | 2.048828 | `_422138_/QN` |
| [no-parallel-completion](results/no-parallel-completion/synth/timing.rpt) | 14,136.914 | 7,318.868 | 11,811.732 | -2.803% | 2.097656 | `memory.write_back.data_cache.arrays[2].tags.lane_0/rd_out[6]` |
| [train-execute](results/train-execute/synth/timing.rpt) | 14,204.259 | 6,712.340 | 11,811.732 | -4.378% | 2.104492 | `memory.write_back.data_cache.arrays[2].tags.lane_0/rd_out[15]` |
| [icache-1k](results/icache-1k/synth/timing.rpt) | 14,955.522 | 7,316.536 | 11,461.028 | -1.443% | 1.994141 | `memory.instruction_cache.per_line_tags.tag_array.lane_0/rd_out[2]` |
| [icache-4k](results/icache-4k/synth/timing.rpt) | 14,809.941 | 7,323.534 | 12,512.467 | +1.224% | 2.072266 | `_392466_/QN` |
| [icache-line-64](results/icache-line-64/synth/timing.rpt) | 14,895.176 | 7,322.951 | 11,825.840 | -0.534% | 2.099609 | `memory.write_back.data_cache.arrays[0].tags.lane_0/rd_out[16]` |
| [dcache-8k](results/dcache-8k/synth/timing.rpt) | 14,746.197 | 7,248.301 | 3,482.180 | -25.565% | 2.135742 | `memory.instruction_cache.per_line_tags.tag_array.lane_0/rd_out[6]` |
| [dcache-16k](results/dcache-16k/synth/timing.rpt) | 14,874.633 | 7,271.921 | 6,259.593 | -17.006% | 2.015625 | `_394575_/QN` |
| [dcache-64k](results/dcache-64k/synth/timing.rpt) | 15,315.386 | 7,412.472 | 22,910.634 | +33.341% | 1.935547 | `memory.instruction_cache.per_line_tags.tag_array.lane_0/rd_out[11]` |
| [dcache-1way](results/dcache-1way/synth/timing.rpt) | 15,001.508 | 7,298.748 | 11,800.982 | -0.367% | 1.994141 | `_417823_/QN` |
| [dcache-2way](results/dcache-2way/synth/timing.rpt) | 14,958.861 | 7,317.994 | 11,806.357 | -0.420% | 1.973633 | `memory.instruction_cache.per_line_tags.tag_array.lane_0/rd_out[1]` |
| [dcache-line-64](results/dcache-line-64/synth/timing.rpt) | 15,383.256 | 7,597.638 | 12,118.094 | +2.548% | 2.088867 | `_432374_/QN` |
| [dcache-line-512](results/dcache-line-512/synth/timing.rpt) | 14,941.526 | 7,272.796 | 11,760.671 | -0.736% | 2.052734 | `_397903_/QN` |
| [write-through](results/write-through/synth/timing.rpt) | 15,583.950 | 7,799.717 | 11,709.611 | +2.531% | 2.051758 | `memory.instruction_cache.per_line_tags.tag_array.lane_0/rd_out[14]` |
| [fast-hit-off](results/fast-hit-off/synth/timing.rpt) | 15,008.171 | 7,318.868 | 11,811.732 | -0.257% | 2.001953 | `_420443_/QN` |
| [pipelined-store-off](results/pipelined-store-off/synth/timing.rpt) | 15,103.918 | 7,318.868 | 11,811.732 | +0.022% | 2.038086 | `_399544_/QN` |
| [fast-instr-off](results/fast-instr-off/synth/timing.rpt) | 15,084.555 | 7,318.868 | 11,811.732 | -0.034% | 1.953125 | `_401677_/QN` |
| [rob16-prf48](results/rob16-prf48/synth/timing.rpt) | 12,101.823 | 6,261.235 | 11,811.732 | -11.839% | 1.898438 | `_342551_/QN` |
| [rob16-prf96](results/rob16-prf96/synth/timing.rpt) | 13,395.346 | 6,851.434 | 11,811.732 | -6.335% | 2.154297 | `memory.write_back.data_cache.arrays[0].tags.lane_0/rd_out[13]` |
| [rob64-prf48](results/rob64-prf48/synth/timing.rpt) | 19,336.827 | 8,941.039 | 11,811.732 | +17.129% | 2.656250 | `_511273_/QN` |
| [rob64-prf96](results/rob64-prf96/synth/timing.rpt) | 21,436.230 | 9,573.228 | 11,811.732 | +25.110% | 2.675781 | `_563576_/QN` |
