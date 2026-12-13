# 验证入口

当前 CPU 为 **V10**。`run_v7_linux.py`、`--recovery-mode v7`、`--target v7-500` 是沿用的工具接口，适用于当前实现，不要求切换回历史 V7。架构和历史结果见[文档索引](../docs/README.md)。

下列命令在仓库根目录执行，产物放在 `build/`。工具安装、测试子模块、Mac/Linux 配置见[本地环境](../docs/local-environment.md)。

## 选择验证范围

| 目的 | 入口 | 范围 |
| --- | --- | --- |
| 确认工具安装 | `tools/dev smoke mac` / `tools/dev smoke linux` | 独立顶层的 SRAM/AXI 往返，不执行 CPU 指令 |
| 日常正确性和性能 | `tools/dev mac build/test/perf` | 19 项官方正确性、6 项性能程序 |
| 查乱序、恢复、访存错误 | `build_trace.py`、`generate.py`、`run_cpu.py` | 参考提交、内部事件、不变量和覆盖 |
| 检查验证工具 | Python unittest | 检查器、包含路径隔离和依赖摘要；集成项需相应编译器 |
| 定位模块错误 | `unit/`、`run_linux_units.sh`、`run_linux_memory.py` | 执行、前端、Cache、总线和内存系统 |
| 发布前验收 | `tools/dev verify` | 全矩阵、源码冻结、综合和 500 MHz 门槛 |

## 1. 日常官方测试

```sh
tools/dev mac build
tools/dev mac test SIM=build/macos/sim Case=correctness_add_to_100
tools/dev mac test SIM=build/macos/sim
tools/dev mac perf SIM=build/macos/sim LATENCY=10
```

Linux 使用 `tools/dev linux ...` 和 `SIM=build/linux/sim`。本地周期上限为 100,000,000。改动 RTL、包含文件或参数后先重建；`SIM` 直接复用二进制，不检查源码是否过期。性能对照固定延迟、参数和工具，比较周期与提交数，不能以主机耗时替代 CPU 周期。

## 2. 定向/随机回归

在 Mac 原生环境或课程 Linux 容器中运行：

```sh
python3 -m unittest discover -s verification/runners -p 'test_*.py'
python3 verification/runners/build_trace.py --out build/verification/trace --jobs 6
python3 verification/directed/generate.py --out build/verification/cases --recovery-mode v7
python3 verification/runners/run_cpu.py \
  --sim build/verification/trace/sim --cases build/verification/cases \
  --latencies 1,10,31 --out build/verification/directed
python3 verification/runners/run_cpu.py \
  --sim build/verification/trace/sim --cases testcases --case 'perf_*' \
  --latencies 10 --out build/verification/perf
```

默认 63 个程序（55 组定向、8 个固定随机种子），三种内存延迟共 189 次。`build_trace.py` 默认 `TRACE=1`，供事件检查器使用；长程序普通正确性测试宜使用官方默认 `TRACE=0` 的仿真器。覆盖说明见[定向测试](directed/README.md)。

`run_cpu.py` 在输出目录下创建运行子目录，保存 `summary.json` 和各用例 `sim.log`。失败时先读汇总，再查对应日志与保存的输入镜像。`build.json` 记录构建参数、直接 RTL 单元与实际依赖摘要；记录源码身份不等于自动重建。

## 3. 完整 Linux 验收

```sh
tools/dev start
tools/dev build-image  # 镜像已存在且工具未变时可省略
tools/dev verify --jobs 3
```

默认创建 `build/v7/release-<时间戳>/`，应用 500 MHz 门槛。也可指定新的、尚不存在的输出目录：

```sh
tools/dev verify --jobs 3 --out build/qualification/v10-current
```

已在课程 Linux 容器 `/work` 中时，等价命令为：

```sh
python3 verification/runners/run_v7_linux.py --target v7-500 --jobs 3
```

流程包括官方测试、默认和五组兼容参数的定向回归、性能轨迹、故障/写回故障注入、Python 检查、机器码审计、执行/前端/内存单元测试、局部形式等价、单完成口配置组合环路检查、综合与 STA。任一步失败立即退出，运行前后核对源码冻结摘要，最后由 `collect_v7_results.py` 生成 `results.json`。完整流程比日常回归耗时更长。

| 产物 | 用途 |
| --- | --- |
| `source-sha256.json`、`tool-versions.json` | 本轮源码与工具身份 |
| `steps.json`、各步骤 `.log` | 命令、退出状态、失败位置 |
| `trace/build.json`、各参数目录 `build.json` | 实际编译依赖和参数 |
| 各运行子目录 `summary.json` | 逐例结果和覆盖 |
| `synth/opt/elaborate.d`、`report.json` | 实际综合依赖、SHA-256、面积和时序 |
| `synth/opt/mapped.v` | 最终映射网表，供组织调整前后比较 |
| `results.json` | 全部检查通过后产生的验收汇总 |

验收期间不要修改源码或生成器。Mac 与 Linux 二进制不能互用；报告绝对路径属于构建环境，搬移历史产物后须结合原源码副本和摘要查证。

## 4. 局部验证与目录边界

- [environment/](environment/README.md)：独立环境自检，有自己的顶层与清单。
- [directed/](directed/README.md)：机器码生成器、定向场景、固定种子随机程序。
- `runners/`：参考模型、构建/运行/分析/验收脚本以及 Python 测试。
- [unit/EXECUTE.md](unit/EXECUTE.md)：执行单元说明；`unit/` 也包含前端和内存平台。
- `formal/`：局部等价、选择和转发性质检查，不代表全 CPU 形式证明。

课程 Linux 中可单独运行：

```sh
sh verification/runners/run_linux_units.sh
python3 verification/runners/run_linux_memory.py --out build/verification/memory-units --jobs 3
```

仅整理文件时，除功能回归外，比较两种模式的预处理代码、完整轨迹和周期，再在同一配置下比较网表与面积/时序。包含路径、共享状态和综合行号的维护规则见[源码依赖说明](../verilog/core/README.md)。
