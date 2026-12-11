# CPU 消融实验

本目录保存消融脚本的说明、实验矩阵和本轮实测结果。脚本本身位于
[`verification/runners/run_ablation.py`](../verification/runners/run_ablation.py)，
不修改官方 `scripts/`、`verilog/` 或 `testcases/`。

## 目录内容

| 文件 | 内容 |
| --- | --- |
| `README.md` | 脚本用法、实验设计和结果摘要 |
| `results.md` | 16 个代表性配置的完整性能表与各基准周期 |
| `results.json` | 上述结果的机器可读版本 |
| `matrix.json` | 脚本内置的完整 53 项实验矩阵 |
| `summary.md` | 本轮运行器生成的原始 Markdown 汇总 |
| `summary.json` | 本轮运行器生成的原始聚合 JSON |
| `run.json` | 本轮运行参数、工具版本和选中的实验 |
| `results/<name>/result.json` | 每个已测配置的构建、perf 与错误记录 |

## 脚本功能

`run_ablation.py` 对每个配置：

1. 用 `verification/runners/build_trace.py --param NAME=VALUE` 构建独立 Verilator 模型；
2. 按官方 OJ 协议运行全部 `perf_*`，校验输出并读取周期数；
3. 计算六项 IPC 的几何平均、总周期和相对 baseline 的增量；
4. 对标记配置调用未修改的 `scripts/synth.py`，收集面积与 OpenSTA 估算频率；
5. 写出每个配置的 `result.json`、聚合 `summary.json` 和 `summary.md`。

过滤运行时会自动补上 `baseline`，以免用错误基准计算增量。可用 `--baseline NAME` 指定其他基准。

## 常用命令

```sh
# 查看完整实验矩阵
python3 verification/runners/run_ablation.py --list

# 只校验参数组合是否合法
python3 verification/runners/run_ablation.py --validate-only

# 只打印构建/综合命令
python3 verification/runners/run_ablation.py --dry-run --only rob-16,no-select-load

# 跑代表性子集，不综合
python3 verification/runners/run_ablation.py \
  --out build/ablation/smoke --synth none --keep-going \
  --only baseline,width-scalar,no-select-load,no-early-recovery,rob-16,rob-64

# 跑全部 53 项，并对矩阵中标记的代表性配置做综合
python3 verification/runners/run_ablation.py --out build/ablation/full --synth marked

# 对全部配置做综合，耗时很长
python3 verification/runners/run_ablation.py --out build/ablation/full --synth all

# 中断后继续，已成功的配置会跳过
python3 verification/runners/run_ablation.py --out build/ablation/full --resume
```

综合需要 Yosys、OpenSTA 和 ASAP7 库；推荐在课程 Linux 容器或
`cpu2026-tools-x86_64.AppImage` 下运行。脚本也支持 `--appimage`、
`--verilator`、`--yosys`、`--abc`、`--sta`、`--asap7-lib` 显式指定工具路径。

## 实验矩阵

完整矩阵共 53 项，分为：

- `width`：取指/重命名/发射/提交宽度 2→1；
- `frontend`：BTB、局部历史、索引折叠、取指重叠、响应旁路、FIFO 与在途请求；
- `capacity`：ROB、PRF、IQ、LSQ、持久访存队列、分支检查点；
- `feature`：提前 Load、执行拍重定向、提前恢复、提前取指、Load 请求旁路、并行 Store 入队、并行完成、执行期训练；
- `cache`：I/D Cache 容量、路数、行大小、写回/写穿、命中旁路、连续 Store 重叠。

## 本轮结果摘要

本轮实际测量 16 个配置（baseline + 15 个代表点），六项 perf 全部通过；本机缺少
Yosys/OpenSTA，因此未测面积和频率。baseline 为 IPC 1.100201、总周期 288,847，
与仓库既有记录一致。

| 观察 | 结果 |
| --- | --- |
| 双宽流水贡献最大 | 四宽度全 1 时 IPC -27.96%，周期 +51.52% |
| 发射宽度最关键 | `ISSUE_WIDTH=1` 时 IPC -27.72% |
| 提前恢复/提前 Load | `EARLY_RECOVERY=0` 时 -5.43%；`SELECT_LOAD=0` 时 -1.78% |
| 共享完成口 | `PARALLEL_COMPLETION=0` 时 -0.60% |
| 写穿 Cache | IPC -65.19%，周期 +301.11% |
| 大窗口当前无收益 | `ROB=64`、`LSQ=32` 与 baseline 基本相同 |
| 物理寄存器更紧 | `PRF=48` 时 IPC -2.09% |
| 额外检查点 | `BRANCH_CHECKPOINTS=16` 时 +0.11% |
| 执行期训练 | `TRAIN_EXECUTE=1` 时 +0.24%，但未进入生产默认 |

完整数字、参数覆盖和各基准周期见 [`results.md`](results.md)。

## 解释边界

- 本轮只测 16 个配置，不代表完整 53 项矩阵的最终结论。
- 性能数字使用官方六项 `perf_*`，`LATENCY=10`，周期上限 100,000,000。
- 面积/频率为空是因为本机没有 Yosys/OpenSTA；不能据此判断 500 MHz 或面积门槛。
- 功能开关配置只验证了 perf 输出，未额外运行完整 correctness 回归；需要时加 `--correctness`。
- `rob-64`、`lsq-32` 等大容量配置没有收益，说明当前基准的工作集未触及这些容量上限，不能推断所有程序都如此。
