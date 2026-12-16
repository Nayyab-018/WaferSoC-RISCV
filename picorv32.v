`timescale 1ns / 1ps

module picorv32 #(
    parameter [0:0] ENABLE_MUL = 1,
    parameter [0:0] ENABLE_DIV = 0,
    parameter [0:0] ENABLE_IRQ = 0,
    parameter [31:0] PROGADDR_RESET = 32'h0000_0000,
    parameter [31:0] STACKADDR = 32'h0000_FFF0
) (
    input  wire        clk,
    input  wire        resetn,
    output reg         trap,
    output reg         mem_valid,
    output reg         mem_instr,
    input  wire        mem_ready,
    output reg  [31:0] mem_addr,
    output reg  [31:0] mem_wdata,
    output reg  [3:0]  mem_wstrb,
    input  wire [31:0] mem_rdata
);
    reg [31:0] pc;
    reg [31:0] instr;
    reg [31:0] regs [0:31];
    reg [63:0] cycle_cnt;
    reg [1:0]  state;

    localparam S_FETCH = 2'd0, S_EXEC = 2'd1, S_MEM = 2'd2;

    wire [6:0]  opcode = instr[6:0];
    wire [4:0]  rd     = instr[11:7];
    wire [2:0]  funct3 = instr[14:12];
    wire [4:0]  rs1    = instr[19:15];
    wire [4:0]  rs2    = instr[24:20];
    wire [6:0]  funct7 = instr[31:25];

    wire [31:0] imm_i = {{20{instr[31]}}, instr[31:20]};
    wire [31:0] imm_s = {{20{instr[31]}}, instr[31:25], instr[11:7]};
    wire [31:0] imm_b = {{19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0};
    wire [31:0] imm_u = {instr[31:12], 12'd0};
    wire [31:0] imm_j = {{11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};

    wire [31:0] r1 = (rs1 == 0) ? 32'd0 : regs[rs1];
    wire [31:0] r2 = (rs2 == 0) ? 32'd0 : regs[rs2];
    wire [31:0] store_addr = r1 + imm_s;

    reg [31:0] alu_out;
    wire [31:0] op_b = (opcode == 7'b0110011) ? r2 : imm_i;

    always @(*) begin
        if (opcode == 7'b0110011 && funct7 == 7'b0000001) begin
            alu_out = $signed(r1) * $signed(r2);
        end else begin
            case (funct3)
                3'b000: alu_out = (opcode == 7'b0110011 && funct7[5]) ? (r1 - op_b) : (r1 + op_b);
                3'b001: alu_out = r1 << op_b[4:0];
                3'b010: alu_out = ($signed(r1) < $signed(op_b)) ? 32'd1 : 32'd0;
                3'b011: alu_out = (r1 < op_b) ? 32'd1 : 32'd0;
                3'b100: alu_out = r1 ^ op_b;
                3'b101: alu_out = funct7[5] ? ($signed(r1) >>> op_b[4:0]) : (r1 >> op_b[4:0]);
                3'b110: alu_out = r1 | op_b;
                3'b111: alu_out = r1 & op_b;
                default: alu_out = 32'd0;
            endcase
        end
    end

    reg take_branch;
    always @(*) begin
        case (funct3)
            3'b000: take_branch = (r1 == r2);
            3'b001: take_branch = (r1 != r2);
            3'b100: take_branch = ($signed(r1) < $signed(r2));
            3'b101: take_branch = ($signed(r1) >= $signed(r2));
            3'b110: take_branch = (r1 < r2);
            3'b111: take_branch = (r1 >= r2);
            default: take_branch = 1'b0;
        endcase
    end

    integer k;
    always @(posedge clk) begin
        if (!resetn) begin
            pc        <= PROGADDR_RESET;
            trap      <= 1'b0;
            mem_valid <= 1'b0;
            mem_instr <= 1'b0;
            mem_addr  <= 32'd0;
            mem_wdata <= 32'd0;
            mem_wstrb <= 4'd0;
            cycle_cnt <= 64'd0;
            state     <= S_FETCH;
            for (k = 0; k < 32; k = k + 1) regs[k] <= 32'd0;
        end else if (!trap) begin
            cycle_cnt <= cycle_cnt + 64'd1;
            regs[0]   <= 32'd0;

            case (state)
                S_FETCH: begin
                    mem_valid <= 1'b1;
                    mem_instr <= 1'b1;
                    mem_addr  <= pc;
                    mem_wstrb <= 4'd0;
                    if (mem_valid && mem_ready) begin
                        instr     <= mem_rdata;
                        mem_valid <= 1'b0;
                        mem_instr <= 1'b0;
                        state     <= S_EXEC;
                    end
                end

                S_EXEC: begin
                    case (opcode)
                        7'b0110111: begin
                            if (rd != 0) regs[rd] <= imm_u;
                            pc <= pc + 4; state <= S_FETCH;
                        end
                        7'b0010111: begin
                            if (rd != 0) regs[rd] <= pc + imm_u;
                            pc <= pc + 4; state <= S_FETCH;
                        end
                        7'b1101111: begin
                            if (rd != 0) regs[rd] <= pc + 4;
                            pc <= pc + imm_j; state <= S_FETCH;
                        end
                        7'b1100111: begin
                            if (rd != 0) regs[rd] <= pc + 4;
                            pc <= (r1 + imm_i) & ~32'd1; state <= S_FETCH;
                        end
                        7'b1100011: begin
                            pc <= take_branch ? (pc + imm_b) : (pc + 4);
                            state <= S_FETCH;
                        end
                        7'b0010011, 7'b0110011: begin
                            if (rd != 0) regs[rd] <= alu_out;
                            pc <= pc + 4; state <= S_FETCH;
                        end
                        7'b0000011: begin
                            mem_valid <= 1'b1;
                            mem_instr <= 1'b0;
                            mem_addr  <= r1 + imm_i;
                            mem_wstrb <= 4'd0;
                            state     <= S_MEM;
                        end
                        7'b0100011: begin
                            mem_valid <= 1'b1;
                            mem_instr <= 1'b0;
                            mem_addr  <= store_addr;
                            mem_wdata <= r2;
                            mem_wstrb <= (funct3 == 3'b000) ? (4'b0001 << store_addr[1:0]) :
                                         (funct3 == 3'b001) ? (4'b0011 << store_addr[1:0]) : 4'b1111;
                            state     <= S_MEM;
                        end
                        7'b1110011: begin
                            if (funct3 == 3'b010 && instr[31:20] == 12'hC00) begin
                                if (rd != 0) regs[rd] <= cycle_cnt[31:0];
                                pc <= pc + 4; state <= S_FETCH;
                            end else begin
                                trap <= 1'b1;
                            end
                        end
                        default: begin
                            pc <= pc + 4; state <= S_FETCH;
                        end
                    endcase
                end

                S_MEM: begin
                    if (mem_valid && mem_ready) begin
                        if (opcode == 7'b0000011 && rd != 0) begin
                            case (funct3)
                                3'b000: regs[rd] <= {{24{mem_rdata[7]}}, mem_rdata[7:0]};
                                3'b001: regs[rd] <= {{16{mem_rdata[15]}}, mem_rdata[15:0]};
                                3'b100: regs[rd] <= {24'd0, mem_rdata[7:0]};
                                3'b101: regs[rd] <= {16'd0, mem_rdata[15:0]};
                                default: regs[rd] <= mem_rdata;
                            endcase
                        end
                        mem_valid <= 1'b0;
                        mem_wstrb <= 4'd0;
                        pc <= pc + 4;
                        state <= S_FETCH;
                    end
                end
            endcase
        end
    end
endmodule
