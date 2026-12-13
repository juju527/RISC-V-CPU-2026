# cpu_core 源码依赖与阅读顺序

入口是 [cpu_core.sv](../cpu_core.sv)，整机配置和 Cache 接线从 [student_top.sv](../student_top.sv) 开始看。完整结构见[架构文档](../../docs/arch.md)。本目录的 16 个 `.svh` 共享同一个 `cpu_core` 模块作用域，硬件层次没有新增 16 个子模块。

## 文件关系不等于流水级

| 关系 | 含义 |
| --- | --- |
| 文本包含 | `cpu_core.sv` 按固定顺序展开 `.svh`，共享参数、信号和寄存器 |
| 模块实例 | `fetch_frontend`、`decoder`、`alu`、`muldiv_unit` 等有独立端口 |
| 信号依赖 | 片段之间直接读写模块内信号；跨拍关系由 `always_ff` 和握手条件决定 |

文件先后顺序不是执行顺序；多个 `always_comb` 描述并行逻辑。下图表示主要数据和控制依赖，每个框不代表一拍。

```mermaid
flowchart LR
    F[frontend + decode] --> D[dispatch_commit]
    D --> S[rename_registers / rob_entries / iq_entries]
    S --> I[issue_select + operand_prepare]
    I --> E[execute]
    E --> C[completion]
    C --> S
    S --> D
    E --> R[branch_recovery + retire_control]
    R --> F
    R --> S
    I --> M[store_forward + memory_queue + memory_interface]
    D --> M
    M --> C
```

## 各片段的主要依赖

多数共享声明在 [state_and_decode.svh](state_and_decode.svh)，少量就地声明保留在使用它们的片段中。下表的 `*` 表示信号前缀，不是实际 SV 语法；表中只列主要依赖。

| 文件 | 主要读取 | 主要输出或维护的状态 |
| --- | --- | --- |
| [state_and_decode](state_and_decode.svh) | 取指指令、ROB 状态、IQ 年龄信息 | 共享声明；`dec_*`/`dec2_*`；`head_*`/`head2_*`；年龄判定树 |
| [frontend](frontend.svh) | `dispatch/dispatch2`、恢复目标、提交控制流信息、`i_rsp_*` | 前端实例；`fetch_*`；`i_req_*`；预测器训练和重定向接线 |
| [branch_recovery](branch_recovery.svh) | 分支结果、ROB、RAT、空闲位图、分配/提交事件 | `checkpoint_*` 寄存器；`recovery_kill/map/free`；`flush`、`early_detect` |
| [operand_prepare](operand_prepare.svh) | MQ 队首、IQ、PRF/完成旁路、选择结果、资源容量 | `mem_*` 响应身份；操作数、Load 地址、`early_load`、`load_enqueue`、入队数量 |
| [dispatch_commit](dispatch_commit.svh) | 译码、RAT、ROB 队首、空闲资源、LSQ/MQ/检查点容量 | `dispatch/dispatch2`、物理号/分配槽位；`commit_fire/commit2`；`store_start` |
| [memory_interface](memory_interface.svh) | MQ 描述符、提前 Load、D Cache 握手、转发字节 | `d_req_*`、`d_rsp_ready`、`mem_response`、扩展后的 `load_value` |
| [issue_select](issue_select.svh) | IQ、就绪位、年龄关系、完成广播、执行资源 | 唤醒匹配、`primary_grant`、选择掩码和主通路候选载荷 |
| [execute](execute.svh) | 选择结果、旁路操作数、Store 冲突/资源信号 | A/B 执行寄存器；ALU/分支/地址结果；`issue_*`、`second_*`、MDU 请求 |
| [store_forward](store_forward.svh) | Load 地址和旧 Store 集合、ROB Store 地址/数据/就绪位 | 冲突判定；逐字节最年轻旧 Store 的转发掩码和数据 |
| [completion](completion.svh) | Load、MDU、主执行通路结果、恢复/停止状态 | MDU 实例；共享 `wb_*`、主整数 `ex_wb_*` 完成口；B 通路完成由 `execute` 产生 |
| [rename_registers](rename_registers.svh) | 分配、提交、三路完成、恢复映射 | RAT/RRAT、PRF 数据/就绪位、空闲与已提交物理寄存器位图 |
| [rob_entries](rob_entries.svh) | 分配、执行、完成、Store 晚到数据、提交、MQ 响应、取消 | 每项 ROB 元数据、完成位、Store 地址/数据/授权状态 |
| [iq_entries](iq_entries.svh) | 分配、选择/重试、唤醒、Load 地址、Store 退休、取消 | IQ 载荷、源就绪位、年龄关系、Load 地址和旧 Store 集合 |
| [retire_control](retire_control.svh) | 分配/提交数量、恢复、故障、MDU 请求身份 | ROB 首尾/计数、LSQ 计数、`halted`、恢复寄存器、MDU 的 ROB/目的寄存器身份 |
| [memory_queue](memory_queue.svh) | Load/Store 入队、D Cache 请求/响应握手、取消 | MQ 描述符、首尾/发送指针、占用/未发送计数、取消/已提交标记 |
| [trace_assertions](trace_assertions.svh) | 分配、选择、执行、完成、提交、访存和恢复事件 | 仿真轨迹与一致性断言，不综合为硬件 |

查寄存器“谁修改它”时，优先找状态维护文件。声明在 `state_and_decode` 不表示更新逻辑也在那里。

## 沿三条路径阅读

1. **整数指令**：`frontend` 取指，`state_and_decode` 译码，`dispatch_commit` 决定分配；`rename_registers/rob_entries/iq_entries` 保存状态；`issue_select/operand_prepare` 选指令、取操作数，`execute` 运算；完成结果写入 PRF/ROB、唤醒依赖指令，最终按 ROB 顺序提交。
2. **Load/Store**：`operand_prepare` 准备 Load 地址，`store_forward` 检查旧 Store 和转发字节；Load 与获准提交的 Store 由 `memory_queue` 保存持久身份，`memory_interface` 与 D Cache 握手，响应按 MQ 队首归属后回写。Store 地址和晚到数据保存在 `rob_entries`。
3. **分支错误**：`execute` 给出实际目标，`branch_recovery` 判断恢复和取消集合，`retire_control` 保存恢复过程状态；恢复 RAT、释放年轻资源、保留更老指令，由 `frontend` 接收取指重定向。

## 包含路径与依赖记录

[filelist.f](../filelist.f) 只列 `.sv/.v` 编译单元，路径相对清单所在目录；`.svh` 不单独列入。`cpu_core.sv` 使用 `core/xxx.svh`，包含名相对其所在的 `verilog/`。

正式仿真、trace 构建、综合和发布组合环路检查从**所选源文件**配置包含目录，在临时空目录运行编译器，避免调用目录中的同名文件覆盖源码副本。直接调用编译器时也需设置正确包含目录和干净工作目录，优先使用项目入口。

[source_deps.py](../../scripts/source_deps.py) 解析编译器实际产生的依赖清单：

- 综合 `opt/report.json` 的 `inputs` 记录实际打开的 RTL 和包含文件的物理路径及 SHA-256；`elaborate.d` 保留原始依赖。综合期间源码改变会阻止生成成功报告。
- Trace 的 `build.json` 记录实际依赖、仿真 harness 和编译器报告的支持文件摘要；`rtl_sources` 单独列直接 RTL 单元，供后续 Yosys 检查使用。
- 外部源码副本保留绝对路径，不扫描当前仓库的全部头文件。综合逻辑行号不会替代实际依赖路径。

复制完整的 `verilog/` 后，可直接选择副本清单：

```sh
tools/dev mac build FILELIST=build/snapshot/verilog/filelist.f BUILD=build/snapshot-sim
python3 verification/runners/build_trace.py \
  --filelist build/snapshot/verilog/filelist.f --out build/snapshot-trace
tools/dev linux synth FILELIST=build/snapshot/verilog/filelist.f SYNTH_OUT=build/snapshot-synth
```

Linux 副本须位于挂载到容器的项目目录内。清单只选择 RTL；SRAM 模型与仿真 harness 仍由调用方框架提供，并记录其摘要。复现历史结果还需匹配框架、工具和综合配置。

## 保持功能与综合结果

片段保留原语句、声明、`generate` 顺序和寄存器边界。`rename_registers`、`rob_entries`、`iq_entries` 位于入口文件同一个 `generate` 内，不要额外包装模块或 `generate`。

头部 `ifdef SYNTHESIS` / `line` 把综合逻辑位置映射回拆分前的 `cpu_core.sv`。源码位置会参与 Yosys 内部命名和优化顺序，调整行号可能改变映射网表。普通仿真诊断指向实际片段；综合诊断按片段注释的原始行号范围定位。只加说明时放在映射指令**之前**，不要插入映射指令与原代码之间。

组织调整后按[验证入口](../../verification/README.md)回归。要求性能完全不变时，还要比较预处理代码、完整执行轨迹/周期，以及同一工具和约束下的 `mapped.v`、面积与时序。
