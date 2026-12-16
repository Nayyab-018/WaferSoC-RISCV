#include <stdint.h>

#define NPU_CTRL    (*(volatile uint32_t*)0x10000000)
#define NPU_PIXELS  (*(volatile uint32_t*)0x10000004)
#define NPU_WEIGHTS (*(volatile uint32_t*)0x10000008)
#define NPU_PW_BIAS (*(volatile uint32_t*)0x1000000C)
#define NPU_RESULT  (*(volatile uint32_t*)0x10000010)
#define NPU_TEMP    (*(volatile uint32_t*)0x10000014)
#define IO_PRINT    (*(volatile uint32_t*)0x20000000)

// Volatile wafer buffer prevents GCC from constant-folding the SW loop
volatile uint32_t wafer_windows[64];

static inline uint32_t read_cycles(void) {
    uint32_t cycles;
    asm volatile ("rdcycle %0" : "=r"(cycles));
    return cycles;
}

__attribute__((noinline))
int32_t sw_conv_block(uint32_t packed_p, int8_t w0, int8_t w1, int8_t w2, int8_t w3,
                      int16_t pw, int16_t bias) {
    int8_t p0 = (int8_t)(packed_p & 0xFF);
    int8_t p1 = (int8_t)((packed_p >> 8) & 0xFF);
    int8_t p2 = (int8_t)((packed_p >> 16) & 0xFF);
    int8_t p3 = (int8_t)((packed_p >> 24) & 0xFF);
    int32_t dw = (p0 * w0) + (p1 * w1) + (p2 * w2) + (p3 * w3);
    if (dw < 0) dw = 0;
    int32_t out = (dw * pw) + bias;
    return (out < 0) ? 0 : out;
}

int main(void) {
    // Populate 64 wafer windows (including a scratch defect pattern)
    for (int i = 0; i < 64; i++) {
        wafer_windows[i] = (2 << 24) | ((10 + (i & 3)) << 16) | (12 << 8) | 10;
    }

    uint32_t packed_w = ((uint8_t)(-1) << 24) | ((uint8_t)3 << 16) | ((uint8_t)3 << 8) | (uint8_t)(-1);
    NPU_WEIGHTS = packed_w;
    NPU_PW_BIAS = (2 << 16) | 2;

    int32_t sw_acc = 0, hw_acc = 0;

    // 1. Pure RISC-V Software Baseline (genuine runtime execution)
    uint32_t t0 = read_cycles();
    for (int i = 0; i < 64; i++) {
        sw_acc += sw_conv_block(wafer_windows[i], -1, 3, 3, -1, 2, 2);
    }
    uint32_t sw_cycles = read_cycles() - t0;

    // 2. Hardware WaferNet-RTL NPU Acceleration
    uint32_t t1 = read_cycles();
    for (int i = 0; i < 64; i++) {
        NPU_PIXELS = wafer_windows[i];
        NPU_CTRL   = 1;
        hw_acc    += (int32_t)NPU_RESULT;
    }
    uint32_t hw_cycles = read_cycles() - t1;

    // 3. EdgeThermal-SoC DVFS Verification
    NPU_TEMP = 65;
    uint32_t status_normal = (NPU_TEMP >> 8) & 1;
    NPU_TEMP = 92;
    uint32_t status_hot = (NPU_TEMP >> 8) & 1;

    IO_PRINT = sw_acc;
    IO_PRINT = hw_acc;
    IO_PRINT = sw_cycles;
    IO_PRINT = hw_cycles;
    IO_PRINT = status_normal;
    IO_PRINT = status_hot;

    return 0;
}
