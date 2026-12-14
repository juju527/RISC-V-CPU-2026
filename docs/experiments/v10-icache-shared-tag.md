# V10 实验 · I Cache 共享 Tag

**共享 Tag 改善了时序，固定 500 MHz 时官方六项性能测试没有加速。** 课程 STA 估算的最高频率由 506.43 MHz 提高到 519.27 MHz，总面积减少 78.84 μm²。一个仅含两条指令、横跨 2 KiB 边界的循环却从 319 拍增加到 6,204 拍。因此保留逐行 Tag 作为默认配置，`ICACHE_SHARED_TAG=1` 供对照实验使用。

[逐项数据与源码摘要](v10-icache-shared-tag-results.json) · [V10 架构](../arch.md) · [原版验收](v10.md)

## 哪些程序适合共享 Tag

V10 的 I Cache 容量为 2 KiB，直接映射，共 16 行，每行 128 B。32 位取指地址中，`PC[31:11]` 是 Tag，`PC[10:7]` 选择行，`PC[6:0]` 是行内偏移。处于同一个 **2 KiB 对齐区域** 的指令拥有相同的 Tag。

逐项核对 [官方测试集](../../testcases) 的 `program.S` 和 `program.data`，19 项正确性程序和 6 项性能程序的指令都从地址 0 连续排列。最大的 `correctness_bulgarian` 有 369 条静态指令，占 1,476 B，覆盖 `0x0000–0x05C3`，只需 12 行。这里统计代码字节，排除了数据段。循环反复执行会增加动态指令数，所需的缓存行数可以保持不变。

这些程序的指令都能放进 `0x0000–0x07FF`。因此可以只保存一份区域 Tag，同时让每行独立填充。**冷启动仍按需读入 128 B**，首次访问一行需要 32 次 32 位读请求。没有预先加载整个程序，也没有把区域固定在地址 0。

## 实现与正确性

[student_top.sv](../../verilog/student_top.sv) 的 `ICACHE_SHARED_TAG` 经 [memory_system.sv](../../verilog/memory/memory_system.sv) 传给 [icache_pipeline.sv](../../verilog/memory/icache_pipeline.sv) 的 `SHARED_TAG`。两版保留相同的 16 个有效位、64 位数据读口、响应 FIFO 和缺失处理流程。

| 项目 | 逐行 Tag（默认 0） | 共享 Tag（1） |
| --- | --- | --- |
| Tag 存储 | 16 × 21 位同步 SRAM | 21 位 `region_tag` 寄存器，另有 1 位 `hit_q` |
| 接收请求的周期 | 并行读 Tag 和数据 SRAM | 比较区域 Tag、检查行有效位，同步读数据 SRAM |
| 下一周期 | 比较读出的 Tag，决定是否返回数据 | 使用寄存的 `hit_q` 和对应数据 |
| 不同区域的行能否共存 | 可以，前提是索引不同 | 不能，成功切换区域后只保留新填入的行 |

共享版把比较移到数据 SRAM 采样地址的同一拍。在时钟沿保存 `hit_q <= valid_bits[input_set] && req_addr[31:CACHE_OFFSET] == region_tag`，下一拍用 `lookup_valid` 限定结果，避免把空闲预读当作有效请求。开启 `FAST_INSTRUCTION_RESPONSE=1`、响应 FIFO 为空且下游就绪时，两版命中延迟均为一拍，连续命中时每拍可接收一次双字取指请求。

**只有整行成功填充，才能切换区域。** 可缓存请求缺失时先清除目标行的有效位，避免部分覆盖的旧行再次命中。最后一个响应返回时，`tag_write = miss_complete && miss_cacheable && !final_error` 决定是否安装。

| 填充结果 | 共享 Tag 和有效位如何变化 |
| --- | --- |
| 同区域成功 | 置位目标行，其余行保持原状 |
| 跨区域成功 | 更新 `region_tag`，有效位向量仅保留 `miss_set` 对应的一位 |
| 任一读响应报错，包括最后一个字 | 保留旧区域 Tag 和其他行，目标行维持无效 |

例如旧区域已有 `0x0000` 和 `0x0400` 两行。填入 `0x0800` 会覆盖 `0x0000` 所在的第 0 行。若最后一字报错，`0x0400` 仍应命中。若填充成功，原来的 `0x0400` 必须失效，否则查找 `0x0C00` 时会把旧数据当作新区域的指令。非缓存访问和未对齐错误都不切换区域。

## 官方测试结果

两版均通过 19/19 项正确性测试，`LATENCY=10` 下每项周期数相同。下表为该延迟下的六项性能测试。静态大小来自反汇编，执行过的行数按 [RV32 参考模型](../../verification/runners/rv32_reference.py) 的提交 PC 去重。缺失数来自 RTL，包含推测取指。两版的缺失数逐项相同。

| 程序 | 静态代码 B | 动态指令 | 执行过的行 | RTL 缺失 | 逐行 Tag 周期 | 共享 Tag 周期 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| median | 300 | 6,961 | 3 | 3 | 8,624 | 8,624 |
| multiply | 312 | 21,722 | 3 | 3 | 16,694 | 16,694 |
| qsort | 584 | 139,900 | 5 | 5 | 132,395 | 132,395 |
| rsort | 956 | 195,719 | 8 | 8 | 121,282 | 121,282 |
| towers | 1,292 | 5,278 | 10 | 11 | 5,317 | 5,317 |
| vvadd | 256 | 4,524 | 2 | 3 | 4,535 | 4,535 |
| 合计 | 3,700 | 374,104 | 31 | 33 | 288,847 | 288,847 |

六项各自从复位开始，两版均有 254,354 次有效查询、33 次缺失和 1,056 次 I Cache 读请求握手。`towers` 和 `vvadd` 的 RTL 缺失各比实际执行的行数多 1 次。前端可以在确定分支结果前就发出取指，因此仅凭提交轨迹无法精确计算填充次数。

| 外存延迟（拍） | 逐行 Tag 总周期 | 共享 Tag 总周期 | 两版 IPC 几何平均 |
| ---: | ---: | ---: | ---: |
| 1 | 285,572 | 285,572 | 1.1261884536 |
| 10 | 288,847 | 288,847 | 1.1002013686 |
| 31 | 315,693 | 315,693 | 0.9374438362 |

三个延迟下，每个程序的两版周期数都相等。IPC 按每项的动态指令数除以周期数计算，再对六项取等权几何平均。

## 时序与面积

课程 `MODE=opt` 使用 Yosys 0.63、OpenSTA 3.1.0 和 ASAP7 RVT TT。两版使用相同的 ABC 驱动与负载约束，STA 采用 2 ns 时钟、5 fF 输出负载、理想时钟和无互连寄生模型。下表的频率是综合后估算值，未做布局布线或板级测量。

| 指标 | 逐行 Tag | 共享 Tag | 变化 |
| --- | ---: | ---: | ---: |
| 估算最高频率（MHz） | 506.429 | 519.270 | +2.54% |
| 2 ns 最差建立时间裕量（ps） | 26.140 | 74.903 | +48.763 |
| 全芯片 SRAM 实例数 | 23 | 22 | −1 |
| SRAM 面积（μm²） | 11,811.73 | 11,797.62 | −14.11 |
| 组合逻辑面积（μm²） | 15,039.59 | 14,968.44 | −71.15 |
| 时序逻辑面积（μm²） | 7,318.87 | 7,325.28 | +6.42 |
| 总面积（μm²） | 34,170.19 | 34,091.35 | −78.84（−0.23%） |

原版最差路径从 I Cache 的 `tag_array.lane_0/rd_out[15]` 出发，终点在发射队列。共享版去掉了这个 SRAM 读出后的 Tag 比较，最差路径移到[第二执行通路](../../verilog/core/execute.svh)的 `second_payload[112]` 至[发射队列](../../verilog/core/iq_entries.svh)。去掉 16 × 21 位 SRAM 直接节省约 14.11 μm²，其余面积差来自整个设计重新映射后的逻辑变化。

固定频率下，周期数相同意味着运行时间相同。若两版能分别按各自的估算最高频率运行，且外存延迟的拍数不变，六项吞吐量预计提高 2.54%。

## 跨 2 KiB 边界的两条指令循环

把同一个 64 次倒计时循环放在三个不同的地址。循环体依次为 `addi x1, x1, -1` 和 `bne x1, x0, loop`，含初始化和退出共提交 138 条指令。三个布局都跨 128 B 行边界，只有中间一个跨 2 KiB 区域。下表在 `LATENCY=10` 下按“逐行 → 共享”列出结果。

| 循环体两个 PC | 跨区域 | I Cache 缺失 | 32 位读请求 | 整个程序周期 |
| --- | --- | ---: | ---: | ---: |
| `0x03FC / 0x0400` | 否 | 3 → 3 | 96 → 96 | 319 → 319 |
| `0x07FC / 0x0800` | 是 | **3 → 131** | **96 → 4,192** | **319 → 6,204** |
| `0x087C / 0x0880` | 否 | 3 → 3 | 96 → 96 | 319 → 319 |

`0x07FC` 对应 Tag 0、索引 15，`0x0800` 对应 Tag 1、索引 0。逐行版允许这两行同时驻留。共享版每次切换区域都会使另一行失效，循环反复跳回时必须重新填充。相同频率下，该程序耗时达到原来的 **19.45 倍**。

选用该配置时，应检查热点代码能否驻留在同一个对齐区域。单看指令条数或代码总字节数，无法排除上述退化。

## 验证范围与复现

2026-12-14 的测量使用 V10 基线 `98a85552` 和测试集 `29f98072`。两版综合报告各有 32 个输入文件，已逐个核对 SHA-256。共享版综合快照仅改动顶层、存储系统和 I Cache 三个文件。最终回归另将 [D Cache](../../verilog/memory/dcache_writeback.sv) 仿真断言中的拼接表达式提取为具名信号，以规避 Icarus 13 的 `$onehot` 误报。该处位于仿真专用代码中，不影响综合。

| 验证项目 | 结果 | 范围 |
| --- | ---: | --- |
| 共享版定向和随机测试 | 189/189 | 63 个程序 × 3 种延迟 |
| 共享版异常与总线错误 | 27/27 | 9 个场景 × 3 种延迟 |
| 共享版写回错误 | 12/12 | 4 个场景 × 3 种延迟 |
| 共享版逐条提交比对 | 6/6 + 9/9 | 官方性能程序共 374,104 条指令，另有 3 个边界布局 × 3 种延迟 |
| 宽取指与存储系统单元测试 | 7/7 + 8/8 | 后 8 组覆盖两种 Tag、两种快速响应配置及 8 B / 128 B 行长 |

[存储系统测试台](../../verification/unit/writeback_memory_tb.sv) 特别检查了切换区域、旧行误命中和末字报错。另通过 4 组 I Cache 预读、30 组写回存储配置及参数合法性检查。完整回归入口见[验证说明](../../verification/README.md)。

### 周期与功能对照

在仓库根目录按[本地环境说明](../local-environment.md)准备工具。以下命令使用当前 RTL 的参数开关，仿真器分别放入独立目录。关闭开关后已复核六项默认延迟下的周期数，与原版一致。

```sh
mkdir -p build
out=$(mktemp -d build/shared-tag-XXXXXX)
for tag in 0 1; do
    python3 -B verification/runners/build_trace.py --out "$out/$tag" \
        --param TRACE=0 --param ICACHE_SHARED_TAG="$tag"
    tools/dev mac test BUILD="$out/$tag" SIM="$out/$tag/sim" LATENCY=10
    for latency in 1 10 31; do
        tools/dev mac perf BUILD="$out/$tag" SIM="$out/$tag/sim" LATENCY="$latency"
    done
done
CPU2026_WIDE_UNIT_BUILD="$out/wide" sh verification/unit/run_wide_fetch.sh
```

### 边界循环

沿用上面的 `out` 和两份仿真器。用[项目生成器](../../verification/directed/generate.py)补齐到指定 PC，初始化后直接跳入循环，因此填充指令不计入动态指令数。

```sh
python3 -B - "$out/boundary" <<'PY'
from pathlib import Path
import sys
sys.path.insert(0, "verification/directed")
from generate import Program, save

for pc in (0x03fc, 0x07fc, 0x087c):
    p = Program(f"loop_{pc:04x}", "Two-instruction countdown, 64 iterations")
    p.i("addi", 1, 0, 64)
    p.jal(0, "loop")
    while p.pc < pc:
        p.i("addi", 0, 0, 0)
    p.label("loop")
    p.i("addi", 1, 1, -1)
    p.branch("bne", 1, 0, "loop")
    p.i("addi", 28, 1, 42)
    p.finish()
    save(p, Path(sys.argv[1]))
PY
for image in "$out"/boundary/*/program.data; do
    for tag in 0 1; do
        echo "$image ICACHE_SHARED_TAG=$tag"
        "$out/$tag/sim" "$image" 42 100000 10
    done
done
```

以上命令直接输出周期数。表中的内部计数来自独立仿真构建，通过 `bind icache_pipeline` 在非复位上升沿统计 `lookup_valid`、`lookup_miss`、`miss_active`、`mem_rd_valid && mem_rd_ready` 和 `tag_write`，分别对应查询、缺失、缺失处理拍数、读请求和安装次数。缺失处理拍数可能与后端执行重叠。

<details>
<summary>复现 I Cache 内部计数（可选）</summary>

在单独的仿真副本中加入本次实验的计数器。它会额外输出 `ICSTAT`，因此下面直接运行仿真器，官方输出比对和综合仍使用未插入计数器的版本。

```sh
obs=$(mktemp -d "$out/observer-XXXXXX")
cp -R verilog "$obs/rtl"
cat > "$obs/rtl/count.sv" <<'SV'
module icache_observer(input wire clock,reset,lookup_valid,lookup_miss,miss_active,mem_rd_valid,mem_rd_ready,tag_write);
    integer lookups=0, misses=0, busy=0, reads=0, installs=0;
    always @(posedge clock) if(!reset) begin
        if (lookup_valid) lookups <= lookups + 1;
        if (lookup_miss) misses <= misses + 1;
        if (miss_active) busy <= busy + 1;
        if (mem_rd_valid && mem_rd_ready) reads <= reads + 1;
        if (tag_write) installs <= installs + 1;
    end
    final $display("ICSTAT lookups=%0d misses=%0d busy=%0d reads=%0d installs=%0d",lookups,misses,busy,reads,installs);
endmodule
bind icache_pipeline icache_observer measure(.*);
SV
printf '\ncount.sv\n' >> "$obs/rtl/filelist.f"
for tag in 0 1; do
    python3 -B verification/runners/build_trace.py --out "$obs/$tag" \
        --filelist "$obs/rtl/filelist.f" --param TRACE=0 --param ICACHE_SHARED_TAG="$tag"
    for case_dir in testcases/perf_* "$out"/boundary/loop_*; do
        echo "$case_dir ICACHE_SHARED_TAG=$tag"
        "$obs/$tag/sim" "$case_dir/program.data" "$(cat "$case_dir/expected.txt")" 100000000 10
    done
done
```

</details>

### 综合与 STA

为匹配归档基线，从原提交导出逐行版 RTL。共享版通过 [synth_source](../../verification/runners/run_ablation.py) 在副本中改顶层默认参数。两版都只在 `out` 下生成文件，保留工作树中的默认设置。

```sh
mkdir -p "$out/base"
git archive 98a85552 verilog | tar -x -C "$out/base"
python3 -B - "$out/shared" <<'PY'
import sys
from verification.runners.run_ablation import synth_source
synth_source(sys.argv[1], {"ICACHE_SHARED_TAG": 1})
PY
for variant in base shared; do
    src="$out/$variant"
    if [ "$variant" = shared ]; then src="$src/synth-src"; fi
    tools/dev linux synth MODE=opt FILELIST="$src/verilog/filelist.f" \
        SYNTH_OUT="$out/$variant/synth"
done
```

对照两份 `synth/opt/report.json` 的 `timing` 和 `area`。若使用当前工作树复测，仿真断言改动会改变 D Cache 源文件摘要。归档 JSON 保存了当时的输入摘要、库、约束和精确测量值。
