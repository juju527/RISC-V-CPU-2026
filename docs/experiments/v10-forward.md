# V10 实验 · 四个字节都能转发时，LW 能否跳过 D-Cache？

**完整旁路版 all 达到 104 分门槛，固定 500 MHz 时六项 IPC 几何平均提高 0.231%。** 面积增加 107.03 μm²，时序裕量从 26.14 ps 缩小到 12.55 ps。若两版各按估算最高频率运行，all 的几何平均吞吐量下降 0.458%。考虑到两版得分相同、原版时序余量更大，默认保留原版 V10，另附已验证的补丁。

## 课程指标

[课程规则](../course/framework-ZH.md)要求正确性全部通过、六项 IPC 的几何平均至少为 1.0985、总面积不超过 36,000 μm²，频率达到 500 MHz 可拿满 4 分加分。表中分数按本地课程流程估算，最终成绩以 OJ 为准。所有版本均通过 19 项官方正确性测试和 6 项性能测试。

| 版本 | 允许跳过 D-Cache 的条件 | IPC 几何平均 | 面积 μm² | Fmax MHz | 2 ns 裕量 ps | IPC × Fmax 相对变化 | 估分 |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 原版 | 照常发出请求 | 1.1002014 | 34,170.19 | 506.43 | +26.14 | 基线 | 104 |
| backlog | 未发送请求 ≥ 2 | 1.1024242 | 33,981.06 | 484.85 | -62.40 | -4.068% | 102 |
| queued | 未发送请求 ≥ 1 | 1.1027344 | 34,151.08 | 486.23 | -56.54 | -3.768% | 102 |
| all | 不限制未发送请求数 | 1.1027400 | 34,277.22 | 502.95 | +12.55 | -0.458% | 104 |

三版都只处理在选择阶段已确认可提前执行的普通 RAM 对齐 `LW`。表中的未发送请求数为 `mq_unsent`，已经发送且等待响应的请求不计入这个数。采用 `queued` 或 `backlog` 时，原先能直接送到 D-Cache 的 Load 保留原路径。这样能减少新逻辑对当前拍请求握手的影响。

## 收益来自哪里

| 性能程序 | 原版周期 | backlog | queued | all | 原版已提交且完全转发的 Load |
| --- | ---: | ---: | ---: | ---: | ---: |
| median | 8,624 | 8,624 | 8,624 | 8,624 | 0 |
| multiply | 16,694 | 16,694 | 16,694 | 16,694 | 0 |
| qsort | 132,395 | 132,395 | 132,222 | 132,218 | 196 |
| rsort | 121,282 | 121,282 | 121,282 | 121,282 | 93 |
| towers | 5,317 | 5,253 | 5,251 | 5,251 | 65 |
| vvadd | 4,535 | 4,535 | 4,535 | 4,535 | 0 |
| 合计 | 288,847 | 288,783 | 288,608 | 288,604 | 354 |

原版提交的 74,085 条 Load 中，只有 354 条的转发掩码是 `1111`，约占 0.478%。这 354 条全是 `LW`，其中 101 条原本就在下一拍完成。其余指令即使提前拿到了结果，也可能被更老的指令、其他数据依赖或最后的脏行写回挡住。比如 rsort 有 93 条这样的 Load，三种改法都没有缩短整段程序。

`all` 在相同频率下把 IPC 几何平均提高了 0.231%。按六个程序各跑一遍计算，合计节省 243 拍，即 0.084%。两者的权重不同。前者让每个程序有相同权重，短程序 towers 的 66 拍收益影响很大。按课程测得的原版 506.43 MHz 算，`all` 需要超过 **505.26 MHz** 才能在各自最高频率下提高六项的几何平均吞吐量。

`all` 在性能程序中本地完成了 384 条 Load，其中 320 条最终提交。按动态指令 ID 核对，这些 Load 均未向 D-Cache 发读请求。计入推测执行的访存后，D-Cache 接受的读请求从 81,762 次变为 81,237 次。由于时序变化会改变错误路径上的工作量，这个差值不等于本地完成数。

## 数据通路和边界

原版已有逐字节转发。每个字节取自程序顺序上最近的、更老的匹配 Store，掩码和数据存到 MQ，收到 D-Cache 响应后再合并。实验保留逐字节选择器，改变完全覆盖时的完成方式。

1. 复用 `early_load` 的地址、冲突和异常检查。只有 `forward_mask == 4'hf` 且启用了独立的 A 通路写回端口时才可本地完成。部分覆盖、窄 Load、非对齐、MMIO、已进入 EX 的 Load 和单完成口配置沿用原流程。
2. 满足条件时，Load 释放 IQ 项，跳过 MQ 和缓存读。将结果锁存到下一拍，沿用已锁存的 ROB 编号和物理目的寄存器，通过提前发射 Load 留空的 A 通路完成写回及唤醒。没有增加 PRF 写端口。
3. 若同拍有 Store 入队，仅为 Store 保留 MQ 项。已有 Cache 请求的顺序和身份不变。分支恢复禁止当拍写回，被取消的结果失效，仍存活的旧指令保留结果。普通 Store 的提交授权规则不变。
4. 跳过缓存请求的前提是课程定义的普通 RAM 区间。若以后增加独立读权限检查、设备副作用或逐次读故障模型，需要先保证访问检查仍执行。

`forward_multi` 用 `SW 0x12345678`、偏移 2 的 `SH 0xABCD` 和偏移 1 的 `SB 0xEF` 拼出 `0xABCDEF78`。在 `LATENCY=10` 且存在更早的冷缺失时，跟踪得到下表。

| 版本 | Load 获准 | Cache 接受读请求 | Load 完成 | Load 提交 | 程序总周期 |
| --- | ---: | ---: | ---: | ---: | ---: |
| 原版 | 68 | 179 | 261 | 262 | 479 |
| all | 68 | 无 | 69 | 96 | 474 |

## 时序和验证

用综合后的触发器及其 D、QN 连线对照 STA 路径与 Yosys 源位置，得到以下最差路径的起点和终点。

| 版本 | 起点 | 终点 |
| --- | --- | --- |
| 原版 | I-Cache 标签 SRAM | IQ 项 |
| backlog | D-Cache 时序逻辑 | MQ 指针和计数器 |
| queued | A 通路执行寄存器 | MQ 指针和计数器 |
| all | D-Cache 时序逻辑 | MQ 指针和计数器 |

在候选中，能否跳过请求决定了当拍的 MQ 入队数量、尾指针和计数更新。若继续探索，可先并行预计算不同入队数量对应的下一状态，让转发判断只负责最后选择。综合会重映射整颗 CPU，上表只能定位路径两端，不能把全部时序变化归因于一个比较器。

- 用 macOS Verilator 5.052 重新构建原版和三个候选，按官方 `LATENCY=10` 运行。每版另用 TRACE 与 RV32 参考模型逐条核对 374,104 条性能程序提交。课程约束沿用 `MODE=opt`、ASAP7 RVT TT、2 ns、ABC BUFx2 / 1 fF 和 STA 5 fF。频率来自 Linux ARM64 课程环境的 Yosys 0.63 与 OpenSTA 3.1.0，采用理想时钟且无互连寄生。
- 原版复用已有综合报告，逐项核对 32 个综合输入的 SHA-256 与本次仿真源码。三个候选分别重新综合，并核对相同的库、工具和约束。所有面积均包含 SRAM。详见[测量值和摘要](v10-forward-results.json)。
- 原始定向回归在延迟 1、10、31 下，原版和 `backlog` 各通过 189/189，`queued` 和 `all` 各通过 186/189。四版各 107,499 条提交都与参考模型一致。未通过的三项均为 `selective_response_collision`，同地址转发绕开了原本要制造的缓存响应，除法返回也错开了恢复拍。
- 保留原激励，在[测试副本](v10-forward/extend-collision.patch)中追加一轮向同一缓存行相邻字写入的激励，再要求 Load 和除法响应在恢复当拍保持并在之后各完成一次。两个版本在这个扩展套件中均通过 189/189，检查器保持原样。独立附加用例也覆盖了相邻字场景。
- 四版各通过 24/24 个补充定向测试、36/36 个固定种子混合访存测试、27/27 个异常测试。三个候选还各通过 12/12 个写回故障测试。每个候选在五种兼容配置下分别跑 189 项通用回归，每个候选合计 945/945，兼容配置不要求默认双发射和推测覆盖。设 `FORWARD_LOAD=0` 后，三个候选的 189 份原始定向轨迹和 6 份性能轨迹分别与原版逐字节相同。

## 隔离复现

从实验基线的仓库根目录运行。补丁针对已拆分出 `verilog/core/*.svh` 的 V10 源码。默认复现 [all](v10-forward/all.patch)。若要测试 queued，在构建前继续应用 [all-to-queued](v10-forward/all-to-queued.patch)。若要测试 backlog，再接着应用 [queued-to-backlog](v10-forward/queued-to-backlog.patch)。每个版本单独创建工作目录，原版跳过所有补丁。

```sh
set -eu
mkdir -p build
d=$(mktemp -d build/forward.XXXXXX)
cp -R verilog "$d/verilog"
exp="$PWD/docs/experiments/v10-forward"
(cd "$d" && patch -s -p1 < "$exp/all.patch")
# (cd "$d" && patch -s -p1 < "$exp/all-to-queued.patch")
# (cd "$d" && patch -s -p1 < "$exp/queued-to-backlog.patch")
fl="$d/verilog/filelist.f"
tools/dev mac build FILELIST="$fl" BUILD="$d/official"
tools/dev mac perf test SIM="$d/official/sim" BUILD="$d/official" LATENCY=10
python3 "$exp/cases.py" --out "$d/cases"
python3 verification/runners/build_trace.py --filelist "$fl" --out "$d/trace" --jobs 3
python3 verification/runners/run_cpu.py --sim "$d/trace/sim" --cases "$d/cases" \
    --latencies 1,10,31 --out "$d/run"
tools/dev linux synth MODE=opt FILELIST="$fl" SYNTH_OUT="$d/synth"
```

[附加测试生成器](v10-forward/cases.py)包含 8 个定向程序和 12 个固定种子程序。打开 `forward_multi` 的 `sim.log`，可按同一条指令的 ID 关联 `LOAD_QUEUE`、`MEM_REQUEST`、`COMPLETE` 和 `COMMIT`。实验日志中的 `LOAD_QUEUE local=1` 表示 Load 在选择级被直接接受，没有实际分配 MQ 项。
