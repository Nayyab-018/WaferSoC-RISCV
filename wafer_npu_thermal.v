`timescale 1ns / 1ps

module wafer_npu_thermal (
    input  wire        clk,
    input  wire        resetn,
    // PicoRV32 Native Memory Bus Interface
    input  wire        mem_valid,
    input  wire [31:0] mem_addr,
    input  wire [31:0] mem_wdata,
    input  wire [3:0]  mem_wstrb,
    output reg         mem_ready,
    output reg  [31:0] mem_rdata,
    output wire        thermal_throttle
);

    reg signed [31:0] pixel_reg;
    reg signed [31:0] weight_reg;
    reg signed [15:0] pw_weight;
    reg signed [15:0] bias_reg;
    reg signed [31:0] result_reg;
    reg        [7:0]  die_temp_c;

    // EdgeThermal-SoC Hardware Comparator (> 85C triggers DVFS throttle)
    assign thermal_throttle = (die_temp_c > 8'd85);

    // Unpack 4x INT8 pixels and 4x INT8 weights
    wire signed [7:0] p0 = pixel_reg[7:0];
    wire signed [7:0] p1 = pixel_reg[15:8];
    wire signed [7:0] p2 = pixel_reg[23:16];
    wire signed [7:0] p3 = pixel_reg[31:24];

    wire signed [7:0] w0 = weight_reg[7:0];
    wire signed [7:0] w1 = weight_reg[15:8];
    wire signed [7:0] w2 = weight_reg[23:16];
    wire signed [7:0] w3 = weight_reg[31:24];

    // Stage 1: Depthwise MAC + Fused ReLU
    wire signed [31:0] dw_sum  = (p0 * w0) + (p1 * w1) + (p2 * w2) + (p3 * w3);
    wire signed [31:0] dw_relu = (dw_sum > 0) ? dw_sum : 32'sd0;

    // Stage 2: Pointwise Multiply-Accumulate + Fused ReLU
    wire signed [31:0] pw_sum  = (dw_relu * pw_weight) + {{16{bias_reg[15]}}, bias_reg};
    wire signed [31:0] pw_relu = (pw_sum > 0) ? pw_sum : 32'sd0;

    always @(posedge clk) begin
        if (!resetn) begin
            mem_ready  <= 1'b0;
            mem_rdata  <= 32'd0;
            pixel_reg  <= 32'd0;
            weight_reg <= 32'd0;
            pw_weight  <= 16'd1;
            bias_reg   <= 16'd0;
            result_reg <= 32'd0;
            die_temp_c <= 8'd45;
        end else begin
            mem_ready <= 1'b0;
            if (mem_valid && !mem_ready && (mem_addr[31:28] == 4'h1)) begin
                mem_ready <= 1'b1;
                case (mem_addr[7:0])
                    8'h00: begin // CTRL: Trigger NPU MAC execution
                        if (|mem_wstrb && mem_wdata[0])
                            result_reg <= pw_relu;
                        mem_rdata <= {31'd0, thermal_throttle};
                    end
                    8'h04: begin // PIXEL_PACK
                        if (|mem_wstrb) pixel_reg <= mem_wdata;
                        mem_rdata <= pixel_reg;
                    end
                    8'h08: begin // WEIGHT_PACK
                        if (|mem_wstrb) weight_reg <= mem_wdata;
                        mem_rdata <= weight_reg;
                    end
                    8'h0C: begin // PW_WEIGHT [15:0] & BIAS [31:16]
                        if (|mem_wstrb) begin
                            pw_weight <= mem_wdata[15:0];
                            bias_reg  <= mem_wdata[31:16];
                        end
                        mem_rdata <= {bias_reg, pw_weight};
                    end
                    8'h10: begin // RESULT
                        mem_rdata <= result_reg;
                    end
                    8'h14: begin // DIE_TEMP_C & DVFS STATUS
                        if (|mem_wstrb) die_temp_c <= mem_wdata[7:0];
                        mem_rdata <= {23'd0, thermal_throttle, die_temp_c};
                    end
                    default: mem_rdata <= 32'hDEAD_BEEF;
                endcase
            end
        end
    end
endmodule
