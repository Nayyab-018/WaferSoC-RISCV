#include "Vwafersoc_top.h"
#include "verilated.h"
#include <iostream>
#include <vector>

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    Vwafersoc_top* top = new Vwafersoc_top;

    top->clk = 0;
    top->resetn = 0;
    for (int i = 0; i < 20; i++) {
        top->clk = !top->clk;
        top->eval();
    }
    top->resetn = 1;

    std::vector<uint32_t> logs;
    uint64_t ticks = 0;
    while (!top->trap && ticks < 200000) {
        top->clk = !top->clk;
        top->eval();
        if (top->clk && top->print_valid) {
            logs.push_back(top->print_data);
        }
        ticks++;
    }

    if (logs.size() >= 6) {
        std::cout << "=== WaferSoC-RISCV Co-Simulation Results ===\n";
        std::cout << "SW Convolution Checksum   : " << logs[0] << "\n";
        std::cout << "HW WaferNet-RTL Checksum  : " << logs[1]
                  << (logs[0] == logs[1] ? " [BIT-EXACT MATCH]\n" : " [MISMATCH]\n");
        std::cout << "Pure RISC-V SW Cycles     : " << logs[2] << " cycles\n";
        std::cout << "Hardware NPU Cycles       : " << logs[3] << " cycles\n";
        std::cout << "Hardware Acceleration     : "
                  << (double)logs[2] / (double)logs[3] << "x speedup\n";
        std::cout << "DVFS Throttle @ 65C       : " << logs[4] << " (Expected: 0)\n";
        std::cout << "DVFS Throttle @ 92C       : " << logs[5] << " (Expected: 1)\n";
    }
    delete top;
    return 0;
}
