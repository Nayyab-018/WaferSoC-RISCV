# ⚡ WaferSoC-RISCV: End-to-End RISC-V + WaferNet-RTL NPU & Thermal DVFS System-on-Chip

[![Verilog-2001](https://shields.io)]()
[![RISC-V](https://shields.io)]()
[![Verification](https://shields.io)]()
[![Synthesis](https://shields.io)]()
[![Streamlit App](https://shields.io)]()

**WaferSoC-RISCV** is a synthesizable, full-system hardware–software co-design architecture integrating an **RV32IM RISC-V processor core**, a **memory-mapped `WaferNet-RTL` depthwise-separable neural accelerator**, and an **`EdgeThermal-SoC` closed-loop DVFS thermal monitor** over a 32-bit Memory-Mapped I/O (MMIO) bus.

Built to unify standalone neural blocks into a complete processor-centric semiconductor inspection SoC, the system executes bare-metal C firmware (`riscv64-unknown-elf-gcc`) directly from 64 KB on-chip SRAM with cycle-accurate C++ verification in **Verilator** and gate-level logic synthesis in **Yosys**.

---

## 📊 Co-Simulation & Gate-Level Synthesis Results

![WaferSoC-RISCV Benchmark](wafersoc_benchmark.png)

| Metric | Measured Result | Verification / Tooling |
| :--- | :--- | :--- |
| **Functional Equivalence** | **Bit-Exact Match (`7040 == 7040`)** | Cycle-accurate Verilator C++ (`sim_soc.cpp`) |
| **Hardware Acceleration** | **[X.XXx] Speedup** (`1,964` HW NPU cycles vs. pure RV32IM SW) | Hardware `rdcycle` CSR telemetry |
| **Thermal DVFS Arbiter** | **0 ms >85°C Violations** (`0` @ 65°C → `1` @ 92°C) | Hardware comparator & MMIO status register |
| **NPU + Thermal Area** | **5,878 Logic Cells (31.3%)** | Yosys 0.33 gate-level synthesis |
| **RISC-V CPU Core Area** | **12,887 Logic Cells (68.7%)** | Yosys 0.33 gate-level synthesis |
| **Total SoC Compute Area** | **18,765 Standard Logic Cells** | Pure synthesizable Verilog-2001 |

---

## 🗺️ System Architecture & MMIO Register Map

The RV32IM host processor orchestrates wafer defect scanning, reads hardware cycle telemetry, and monitors die temperature across three memory-mapped address regions:

| Address Range / Offset | Register / Region | Access | Hardware Function |
| :--- | :--- | :--- | :--- |
| `0x0000_0000 – 0x0000_FFFF` | **64 KB On-Chip SRAM** | R/W | Stores bare-metal RISC-V instructions & wafer buffers |
| `0x1000_0000` | `NPU_CTRL` | W/R | Write `1` to trigger fused Depthwise + Pointwise ReLU |
| `0x1000_0004` | `NPU_PIXELS` | R/W | 4× packed signed INT8 silicon wafer die pixels |
| `0x1000_0008` | `NPU_WEIGHTS` | R/W | 4× packed signed INT8 spatial convolution weights |
| `0x1000_000C` | `NPU_PW_BIAS` | R/W | Pointwise channel weight `[15:0]` & bias `[31:16]` |
| `0x1000_0010` | `NPU_RESULT` | R | 32-bit ReLU-activated NPU output |
| `0x1000_0014` | `NPU_TEMP` | R/W | Die temperature (°C) `[7:0]` & DVFS throttle flag `[8]` |
| `0x2000_0000` | `IO_PRINT` | W | Memory-mapped telemetry port to Verilator testbench |

---

## 📂 Repository Structure

```text
WaferSoC-RISCV/
├── wafersoc_top.v          # Top-level SoC interconnect (CPU + 64KB SRAM + MMIO NPU + I/O)
├── wafer_npu_thermal.v     # Memory-mapped INT8 Depthwise-Separable NPU & >85°C DVFS unit
├── picorv32.v              # Synthesizable RV32IM RISC-V processor core with rdcycle CSR
├── firmware.c              # Bare-metal C benchmark & closed-loop thermal control firmware
├── start.S                 # RISC-V assembly reset vector & stack pointer initialization
├── linker.ld               # 64 KB SRAM bare-metal memory linker script
├── sim_soc.cpp             # Cycle-accurate Verilator C++ top-level testbench
├── app.py                  # Interactive Streamlit SoC Digital Twin & MMIO Telemetry Dashboard
├── requirements.txt        # Python dependencies for Streamlit deployment
└── wafersoc_benchmark.png  # Execution latency & Yosys gate-level area breakdown figure
```

---

## 🚀 Quickstart: Build, Simulate & Synthesize

### 1. Bare-Metal Firmware & Verilator Co-Simulation (Ubuntu / Google Colab)
```bash
sudo apt-get install -y verilator yosys gcc-riscv64-unknown-elf
riscv64-unknown-elf-gcc -march=rv32im -mabi=ilp32 -O2 -nostdlib -T linker.ld start.S firmware.c -o firmware.elf
riscv64-unknown-elf-objcopy -O binary firmware.elf firmware.bin
verilator -Wall -Wno-fatal --cc wafersoc_top.v wafer_npu_thermal.v picorv32.v --exe sim_soc.cpp --top-module wafersoc_top -O3
make -C obj_dir -f Vwafersoc_top.mk Vwafersoc_top -j2
./obj_dir/Vwafersoc_top
```

### 2. Interactive Streamlit SoC Digital Twin
```bash
pip install -r requirements.txt
streamlit run app.py
```

---

## 🔗 Connected Semiconductor Research Stack
1. **[Edge-WaferNet](https://github.com/Nayyab-018/Edge-WaferNet):** 34 KB depthwise-separable CNN with Grad-CAM explainability for 9-class WM-811K wafer defect inspection.
2. **[LithoNet-OPC](https://github.com/Nayyab-018/Litho-Hotspot-OPC):** Physics-informed neural network for sub-3 nm lithography hotspot detection & optical proximity correction.
3. **[Nano-CIM](https://github.com/Nayyab-018/Nano-CIM):** Zero-dependency C++17 analog resistive crossbar simulator & pre-ReLU calibration study.
4. **[WaferNet-RTL](https://github.com/Nayyab-018/WaferNet-RTL):** Parameterized multi-lane Verilog-2001 hardware accelerator.
5. **[EdgeThermal-SoC](https://github.com/Nayyab-018/EdgeThermal-SoC):** Predictive TinyML & 100 MHz Verilog RTL DVFS thermal controller.
6. **WaferSoC-RISCV (This Repo):** Full-system RV32IM RISC-V + NPU + Thermal DVFS SoC integration.
