# 分支预测器的补充综合

本组使用 `98a8555` 的 RTL 和该版本的原始补丁。四个候选各自从同一份源码独立生成。H 表示局部历史位数，B、L、C 表示双模、局部和选择器的计数器位数。

2026 年 12 月 13 日的[原始记录](measurements.json)保留了 34 组的性能、误预测和提交序列校验。下表 5 组重新运行了六个性能程序并使用[课程锁定的 ABC](../course.log)综合。周期与原始记录一致。另 29 组沿用仿真实测，不以临界频率代替综合值。

| 版本 | G | 面积 / μm² | MHz | 2 ns 裕量 / ps | 持平所需 MHz | G × MHz | 相对变化 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| [h1-b2-l2-c2](h1-b2-l2-c2/result.json) | 1.100201 | 34,170.191 | [506.429](h1-b2-l2-c2/synth/report.json) | +26.140 | 506.429 | 557.174 | 0.000% |
| [h1-b3-l3-c2](h1-b3-l3-c2/result.json) | 1.106042 | 34,391.296 | [528.380](h1-b3-l3-c2/synth/report.json) | +107.499 | 503.755 | 584.410 | +4.888% |
| [h2-b3-l3-c2](h2-b3-l3-c2/result.json) | 1.106735 | 34,799.697 | [498.539](h2-b3-l3-c2/synth/report.json) | -5.192 | 503.439 | 551.751 | -0.973% |
| [h3-b3-l3-c2](h3-b3-l3-c2/result.json) | 1.108486 | 35,216.874 | [486.692](h3-b3-l3-c2/synth/report.json) | -53.938 | 502.644 | 539.491 | -3.174% |
| [h4-b3-l3-c2](h4-b3-l3-c2/result.json) | 1.107488 | 36,571.371 | [488.317](h4-b3-l3-c2/synth/report.json) | -46.977 | 503.097 | 540.805 | -2.938% |

持平所需频率等于本组基线的 G × MHz 除以候选 G。频率列给出 OpenSTA 的估计值。相对变化以 `h1-b2-l2-c2` 为分母，与 57 组主实验的默认 RTL 分开计算。

四个候选中，只有 `h1-b3-l3-c2` 在自身估频下的吞吐量超过原型，提高了 4.888%。同频时 G 最高的 `h3-b3-l3-c2` 需要达到 502.644 MHz 才能追平原型，估计频率为 486.692 MHz。

## 归档内容

12 月 13 日的[性能表](branch-results.csv)、[逐程序数据](measurements.json)、[33 份补丁](patches/)与[当时的验证日志](verification/)均按原样保存，文件摘要见[归档清单](archive.json)。历史表中的频率为吞吐量持平的门槛，原始 JSON 的 `synthesis_performed` 只描述当时的实验。本次五组的综合值和重新测得的门槛见 [results.json](results.json)。

## 在项目根目录复跑单个候选

先启动课程环境。将下方配置名换成其他候选即可复跑，复跑原版时略过补丁。每组使用单独的空目录。

```bash
name=h3-b3-l3-c2
mkdir -p build
work=$(mktemp -d build/predictor.XXXXXXXX)
git archive 98a8555 verilog | tar -x -C "$work"
if [ "$name" != h1-b2-l2-c2 ]; then
  patch -d "$work" -p1 < "ablation/predictor/patches/$name.patch"
fi
tools/dev mac perf BUILD="$work/sim" FILELIST="$work/verilog/filelist.f" LATENCY=10 MAX_CYCLES=100000000
tools/dev linux synth FILELIST="$work/verilog/filelist.f" SYNTH_OUT="$work/synth" MODE=opt ABC=/opt/yosys/bin/yosys-abc CLOCK_PERIOD_NS=2 ABC_DRIVING_CELL=BUFx2_ASAP7_75t_R ABC_LOAD_FF=1
```

[机器可读结果](results.json) · [主实验](../README.md)
