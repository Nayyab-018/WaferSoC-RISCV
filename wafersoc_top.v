`timescale 1ns / 1ps

module wafersoc_top (
    input  wire        clk,
    input  wire        resetn,
    output reg         trap,
    output reg         print_valid,
    output reg  [31:0] print_data,
    output wire        thermal_throttle
);

    wire        mem_valid;
    wire        mem_instr;
    wire        mem_ready;
    wire [31:0] mem_addr;
    wire [31:0] mem_wdata;
    wire [3:0]  mem_wstrb;
    wire [31:0] mem_rdata;

    // 16K words = 64 KB On-Chip SRAM
    reg [31:0] sram [0:16383];
    reg        sram_ready;
    reg [31:0] sram_rdata;

    initial begin
        $readmemh("firmware.hex", sram);
    end

    wire is_sram = (mem_addr[31:28] == 4'h0);
    wire is_npu  = (mem_addr[31:28] == 4'h1);
    wire is_io   = (mem_addr[31:28] == 4'h2);

    wire        npu_ready;
    wire [31:0] npu_rdata;
    reg         io_ready;

    // Instantiate Open-Source PicoRV32 RISC-V Core (RV32IM)
    picorv32 #(
        .ENABLE_MUL(1),
        .ENABLE_DIV(0),
        .ENABLE_IRQ(0),
        .PROGADDR_RESET(32'h0000_0000),
        .STACKADDR(32'h0000_FFF0)
    ) cpu (
        .clk       (clk),
        .resetn    (resetn),
        .trap      (trap),
        .mem_valid (mem_valid),
        .mem_instr (mem_instr),
        .mem_ready (mem_ready),
        .mem_addr  (mem_addr),
        .mem_wdata (mem_wdata),
        .mem_wstrb (mem_wstrb),
        .mem_rdata (mem_rdata)
    );

    // Instantiate Custom WaferNet-RTL + EdgeThermal Peripheral
    wafer_npu_thermal npu_unit (
        .clk              (clk),
        .resetn           (resetn),
        .mem_valid        (mem_valid && is_npu),
        .mem_addr         (mem_addr),
        .mem_wdata        (mem_wdata),
        .mem_wstrb        (mem_wstrb),
        .mem_ready        (npu_ready),
        .mem_rdata        (npu_rdata),
        .thermal_throttle (thermal_throttle)
    );

    // SRAM & Console Print I/O Controller
    always @(posedge clk) begin
        sram_ready  <= 1'b0;
        io_ready    <= 1'b0;
        print_valid <= 1'b0;

        if (resetn && mem_valid) begin
            if (is_sram && !sram_ready) begin
                sram_ready <= 1'b1;
                sram_rdata <= sram[mem_addr[15:2]];
                if (mem_wstrb[0]) sram[mem_addr[15:2]][7:0]   <= mem_wdata[7:0];
                if (mem_wstrb[1]) sram[mem_addr[15:2]][15:8]  <= mem_wdata[15:8];
                if (mem_wstrb[2]) sram[mem_addr[15:2]][23:16] <= mem_wdata[23:16];
                if (mem_wstrb[3]) sram[mem_addr[15:2]][31:24] <= mem_wdata[31:24];
            end else if (is_io && !io_ready) begin
                io_ready <= 1'b1;
                if (|mem_wstrb) begin
                    print_valid <= 1'b1;
                    print_data  <= mem_wdata;
                end
            end
        end
    end

    assign mem_ready = is_sram ? sram_ready :
                       is_npu  ? npu_ready  :
                       is_io   ? io_ready   : 1'b0;

    assign mem_rdata = is_sram ? sram_rdata :
                       is_npu  ? npu_rdata  : 32'd0;

endmodule
