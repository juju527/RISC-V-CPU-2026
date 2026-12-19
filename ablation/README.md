# RV32IM 消融实验

**[查看完整结果](results.md)** · [架构报告](../docs/rv32im-architecture-report.md) · [参数矩阵](matrix.json) · [运行清单](run.json) · [分支预测实验](predictor/README.md)

2026 年 12 月 19 日在本地重跑 **57 组配置**。其中 53 组来自原始矩阵，另 4 组是 ROB × PRF 交叉点。全部完成综合和静态时序分析，342 项性能输出正确，每个周期数都与此前本地实测一致。

| 配置 | G | 面积 / μm² | MHz | 2 ns 裕量 / ps | G × MHz |
| --- | ---: | ---: | ---: | ---: | ---: |
| [baseline](results/baseline/synth/report.json) | 1.100201 | 34,226.892 | 513.798 | +53.848 | 565.282 |
| [issue-width-1](results/issue-width-1/synth/report.json) | 0.795185 | 32,585.651 | 494.925 | -19.536 | 393.557 |
| [width-scalar](results/width-scalar/synth/report.json) | 0.792552 | 31,451.458 | 507.685 | +30.433 | 402.366 |
| [train-execute](results/train-execute/synth/report.json) | 1.102880 | 32,728.331 | 475.174 | -104.118 | 524.060 |
| [no-select-load](results/no-select-load/synth/report.json) | 1.080672 | 31,323.271 | 554.113 | +195.707 | 598.814 |

G 是六个程序 IPC 的几何平均。外存延迟固定为 10 拍时，用 G × MHz 估算每秒执行的百万条指令数。同频下，执行训练的 G 最高。按各自估频比较，关闭 `SELECT_LOAD` 的吞吐量最高，但 G 低于第三阶段门槛。达标配置中，`baseline` 和 `no-early-fetch` 并列第一，两者的映射网表完全相同。

按[课程要求](../docs/course/framework-ZH.md)，21 组达到 G ≥ 1.0985，均通过 19 项官方正确性测试（399 / 399）。其中 **17 组**同时满足面积 ≤ 36,000 μm² 与估频 ≥ 300 MHz，**7 组**还达到 500 MHz。其余 36 组本次仅核验六个性能程序的输出。分档按未舍入值计算。

## 数据索引

| 位置 | 内容 |
| --- | --- |
| [results.md](results.md) · [results.json](results.json) | 57 组的参数变化、周期、IPC、面积、频率、吞吐量、门槛和正确性覆盖 |
| [summary.md](summary.md) · [summary.json](summary.json) | 按运行器格式汇总的 57 组结果 |
| [rv32im-ablation-results.json](rv32im-ablation-results.json) | 架构报告的数据源，含 53 组主实验、4 组交叉点、正确性周期、原始采样和补充实验 |
| [results/](results/) | 每组的 `result.json`、构建和性能日志、已测的 `correctness.log`，以及 `synth/` 下的综合与时序报告 |
| [run.json](run.json) · [course.log](course.log) | 源码、程序及工具版本，运行参数、脚本与二进制文件摘要 |
| [共享 Tag 对照](icache-shared-tag/result.json) | 在当前 RTL 上仅设置 `ICACHE_SHARED_TAG=1`，与 `baseline` 比较 |
| [预测器对照](predictor/README.md) | `98a8555` 的 34 组历史仿真、补丁和验证日志，其中原版与四个候选另有本轮综合结果 |

两个补充实验都在 57 组矩阵以外。共享 Tag 复用当前基线，预测器实验使用旧版自己的基线。合计本轮 **63 组综合、378 项性能校验**。12 月 14 日的 37 条内部计数采样保留在 `probes` 中，已核对对应源码、参数和周期。本次未重采内部信号。

## 测量条件

- RTL 取自 `cc9bc6d`，与前次 `b3e27f5` 的 RTL 一致。测试子模块为 `29f9807`。原生仿真使用 macOS arm64、Verilator 5.052、Clang++ 和 GNU Make，`TRACE=0`，单线程，外存延迟 10 拍，单程序上限 100,000,000 拍。解除复位后计数，包含冷缓存填充及退出清脏。
- 课程 Linux ARM64 镜像使用 [Dockerfile](../Dockerfile) 固定的 Yosys 0.63（`70a11c6`）及其 ABC 子模块 `8e401543d3ecf65e3a3631c7a271793a4d356cb0`。每次综合显式选择 `/opt/yosys/bin/yosys-abc`，并核验二进制文件的 SHA-256。不同架构或构建环境的二进制摘要可能不同。
- 每组复制 RTL，只在副本中替换 `student_top.sv` 的对应参数默认值。使用 [scripts/synth.py](../scripts/synth.py) 的 `opt` 模式，目标 2 ns，ABC 驱动 `BUFx2_ASAP7_75t_R`、负载 1 fF。OpenSTA 3.1.0 输出负载 5 fF，理想时钟，无布线寄生。总面积包含 ASAP7 RVT TT 标准单元和 FakeRAM。不同缓存组织会生成不同的 SRAM 模型。
- `synth/report.json` 保留输入摘要、面积分解和前五条最差路径，`timing.rpt` 为静态时序报告。`synth.log` 记录容器中执行的版本检查与综合输出。`synth.ys` 是当次映射脚本，使用临时工作目录下的预处理网表。归档省略可重新生成的仿真器和网表。原生构建日志的本地目录已简写。`timing.rpt` 只去掉了文件末尾的两个空行，校验时自动补回并核对原始文件摘要。

## 复核现有结果

在项目根目录执行。第一条只需 Python 3.10 或更高版本。第二条用运行器检查配置是否合法。

```bash
python3 ablation/verify.py
python3 verification/runners/run_ablation.py --matrix ablation/matrix.json --validate-only
```

## 重跑 57 组

以下为与本轮设置等价的串行复跑方式。先按[本地环境说明](../docs/local-environment.md)准备工具和课程镜像。使用同一 Bash 会话，选择全新的输出目录。显式传入 `--matrix`，因为[运行器](../verification/runners/run_ablation.py)内置的 53 组不含交叉点。

```bash
mkdir -p build
out=$(mktemp -d build/ablation.XXXXXXXX)
runner=verification/runners/run_ablation.py
opts=(--matrix ablation/matrix.json --out "$out" --appimage ''
      --latency 10 --max-cycles 100000000 --sim-threads 1 --jobs 3)
python3 "$runner" "${opts[@]}" --synth none --cxx clang++ --make gmake

tools/dev start
docker --context colima-cpu2026 run --rm --platform linux/arm64 --network=none \
  --mount "type=bind,source=$PWD,target=/work" --workdir /work cpu2026:arm64 \
  python3 "$runner" "${opts[@]}" --resume --synth all \
  --yosys /opt/yosys/bin/yosys --abc /opt/yosys/bin/yosys-abc \
  --sta /opt/opensta/bin/sta --asap7-lib /opt/asap7/lib \
  --clock-period 2 --abc-driving-cell BUFx2_ASAP7_75t_R --abc-load-ff 1
```

第二步的 `--resume` 沿用刚完成的仿真，为缺少综合结果的行补做综合。切换 RTL 或 ABC 版本时另建目录，避免沿用旧综合。只跑子集时，可在 `opts` 中添加 `--only baseline,train-execute`。运行器会自动补入基线。

### 补跑官方正确性

复用第一步生成的原生模型。对本轮达到 IPC 门槛的配置逐一执行 19 个测试。单独使用运行器的 `--correctness` 只跑默认小集合。

```bash
python3 - "$out" <<'PY'
import json
import pathlib
import subprocess
import sys

out = pathlib.Path(sys.argv[1])
for row in json.loads((out / "summary.json").read_text())["experiments"]:
    if row["status"] != "ok" or row["ipc_geomean"] < 1.0985:
        continue
    directory = out / row["name"]
    with (directory / "correctness.log").open("w") as log:
        subprocess.run(["tools/dev", "mac", "test", f"SIM={directory}/sim/sim",
                        "LATENCY=10", "MAX_CYCLES=100000000"], stdout=log, check=True)
PY
```

### 共享 Tag 补充实验

对单独的两行矩阵重复上文的仿真和综合步骤即可。其余命令不变，将 `opts` 中矩阵路径改为 `"$matrix"` 并使用新输出目录。

```bash
matrix=$(mktemp build/icache-tag.XXXXXXXX)
cat > "$matrix" <<'JSON'
[
  {"name":"baseline","params":{}},
  {"name":"icache-shared-tag","params":{"ICACHE_SHARED_TAG":1}}
]
JSON
```

预测器旧版的源码和补丁使用[独立复跑步骤](predictor/README.md)。
