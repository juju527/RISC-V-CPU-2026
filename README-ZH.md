# RISC-V CPU 2026 · V10

[English](README-EN.md) | 简体中文

本项目实现了一颗 RV32IM 乱序 CPU：双取指、双重命名、双选择/发射、双提交，使用物理寄存器重命名、选择性分支恢复和 AXI4-Lite 访存接口。当前 V10 采用两拍 Booth/CSA 乘法、除法前导零跳过与商余复用。

## 从哪里开始

| 想做什么 | 入口 |
| --- | --- |
| 学习整个 CPU 的结构与数据流 | [架构说明](docs/arch.md) |
| 从顶层逐步阅读代码 | [student_top.sv](verilog/student_top.sv) → [cpu_core.sv](verilog/cpu_core.sv) → [后端源码依赖](verilog/core/README.md) |
| 安装工具、选择 Mac 或 Linux 路径 | [本地开发环境](docs/local-environment.md) |
| 运行测试、定位失败、完成验收 | [验证入口](verification/README.md) |
| 查版本演进和历史测量 | [文档索引](docs/README.md) |
| 查课程接口、评分、OJ 提交规范 | [课程框架参考](docs/course/framework-ZH.md) |

## 默认硬件配置

参数以 [student_top.sv](verilog/student_top.sv) 为准；单独实例化 `cpu_core` 时，其保守默认值与整机配置不同。

| 部分 | 默认配置 |
| --- | --- |
| 后端窗口 | ROB 32 项、物理寄存器 64 个、IQ 12 项 |
| 访存与恢复 | LSQ 上限 16、MQ 16 项、分支检查点 8 项 |
| 前端 | 16 项取指队列、4 个在途请求、64 项 BTB、1 位局部历史，RAS 关闭 |
| I Cache | 2 KiB、直接映射、128 B 行 |
| D Cache | 32 KiB、4 路、256 B 行，写回与写分配 |

[V10 验收](docs/experiments/v10.md)记录：六项官方性能程序的 IPC 几何平均为 **1.1002013686**，课程 Yosys/ASAP7/OpenSTA 流程的估算最高频率为 **506.429278 MHz**，总面积为 **34,170.190724 μm²**。这是指定工具与约束下的综合/STA 结果；具体口径和源码摘要见[结果 JSON](docs/experiments/v10-results.json)。

## 日常使用

以下命令在仓库根目录执行。首次使用先按[环境说明](docs/local-environment.md)安装工具并初始化测试子模块。

```sh
# Mac：构建一次，复用同一仿真器运行官方测试
tools/dev mac build
tools/dev mac test SIM=build/macos/sim
tools/dev mac perf SIM=build/macos/sim LATENCY=10

# Linux：先启动已配置的课程环境，再运行综合
tools/dev start
tools/dev linux synth MODE=opt
```

修改 RTL、包含文件或参数后重新构建，才能复用新仿真器。`SIM=...` 不会自动检查源码变化。完整验证入口为：

```sh
tools/dev verify --jobs 3
```

它在课程 Linux 容器中执行官方测试、定向/随机测试、兼容参数、故障注入、单元测试、形式检查和综合，并应用 500 MHz 验收门槛。首次需先构建镜像，详见[验证入口](verification/README.md)。

## 目录职责

| 路径 | 内容 |
| --- | --- |
| `verilog/` | 可综合 RTL；`filelist.f` 列独立编译单元 |
| `verilog/core/` | `cpu_core.sv` 的 16 个文本包含片段，共享同一模块作用域 |
| `scripts/` | 基于课程框架的构建、仿真、综合、SRAM 与时序分析工具 |
| `verification/` | 项目补充测试、参考模型、检查器和验收入口 |
| `testcases/` | 官方测试子模块 |
| `tools/`、`config*.mk` | 本地平台入口与构建配置 |
| `docs/` | 当前架构、历史实验与课程参考 |
| `build/` | 本地生成的日志、仿真器和报告，不纳入版本控制 |

源码拆分保留了原模块、流水边界和语句顺序。`.svh` 不单独编译；包含路径及综合 `line` 映射的维护规则见[源码依赖说明](verilog/core/README.md)。
