// Control path FSM for the RISC / SIMD multi-cycle processor
// Implements a pipeline-aligned multi-cycle state machine with a coalesced
// memory access stage (S_MEM_ACCESS) and post-index auto-increment support.
//
// States:
//      * S_FETCH         : fetch instruction from ROM into IR
//      * S_DECODE        : decode opcode/funct, run NOP/CMOV/HALT, start MUL
//      * S_EX_MUL        : wait for 32-bit or 128-bit Booth multiplier completion
//      * S_EX_MAC        : accumulate multiplier result with rd/vd
//      * S_EX_SIMD       : execute SIMD vector / splat / reduction operation
//      * S_EX_ALU        : execute 32-bit scalar ALU / shift / logic / lui operation
//      * S_JUMP          : update PC for j, jal (with r15 link), and jr
//      * S_BRANCH        : update PC conditionally for bz, bn, bg, bl
//      * S_DECJ_DECR     : decrement rs by 1 and latch flags for decj
//      * S_DECJ_BR       : branch if rs != 0 for decj
//      * S_MEM_ACCESS    : compute effective addr (rs + se_imm) and access data RAM
//      * S_MEM_WB        : write loaded byte / word / vector back to register file
//      * S_MEM_AUTO_INCR : increment base register rs by 1, 4, or 16
//      * S_HALT          : halt execution until reset
//
// @params:
//      * clk             : system clock
//      * rst             : asynchronous active-high reset
//      * opcode          : instruction opcode [31:24]
//      * funct           : R-type funct [6:0]
//      * mul32_busy      : 32-bit multiplier busy flag
//      * mul32_done      : 32-bit multiplier done flag
//      * mul128_busy     : 128-bit multiplier busy flag
//      * mul128_done     : 128-bit multiplier done flag
//      * zero            : latched ALU zero flag
//      * sign            : latched ALU sign flag
//      * pc_en           : enable PC update
//      * fetch           : enable instruction fetch
//      * mac             : select rd/vd on register1 port for MAC accumulation
//      * rf_write_src    : destination register selector (00: rd, 01: rt, 10: r15, 11: rs)
//      * write32_en      : write enable for 16x32 scalar register file
//      * write128_en     : write enable for 4x128 vector register file
//      * branch          : enable conditional branch target selection
//      * br_type         : branch condition code (00: Z, 01: ~Z, 10: ~Z&~N, 11: Z|N)
//      * pc_src          : next PC mux select (00: branch/seq, 01: JTA, 10: rs)
//      * mul32_start     : start pulse for 32-bit multiplier
//      * mul128_start    : start pulse for 4x32-bit vector multiplier
//      * alu32_src       : ALU32 input2 select (000: rt, 001: se_imm, 010: mul32, 011: incr, 100: ze_imm)
//      * arithmetic      : update zero and sign flags from ALU32 result
//      * func_class      : ALU32 / ALU128 operation class
//      * add_bar_sub     : 0 for add, 1 for subtract
//      * logic_func      : bitwise logic operation select
//      * shift_src       : 0 for shamt field, 1 for rt[4:0]
//      * shift_func      : shift operation select
//      * reduction       : enable vector-to-scalar reduction in ALU128
//      * splat_src       : 0 for imm_data, 1 for rs_data in ALU128 splat
//      * alu128_src      : ALU128 input2 select (0: vt, 1: mul128)
//      * data_ram_en     : enable data memory access
//      * store_bar_load  : 0 for store, 1 for load
//      * load_store_type : access width (00: byte, 01: word, 10: vector)
//      * write_back_src  : writeback data source selector

module processor_controlpath (
    input  wire       clk,
    input  wire       rst,
    input  wire [7:0] opcode,
    input  wire [6:0] funct,
    input  wire       mul32_busy,
    input  wire       mul32_done,
    input  wire       mul128_busy,
    input  wire       mul128_done,
    input  wire       zero,
    input  wire       sign,
    output reg        pc_en,
    output reg        fetch,
    output reg        mac,
    output reg  [1:0] rf_write_src,
    output reg        write32_en,
    output reg        write128_en,
    output reg        branch,
    output reg  [1:0] br_type,
    output reg  [1:0] pc_src,
    output reg        mul32_start,
    output reg        mul128_start,
    output reg  [2:0] alu32_src,
    output reg        arithmetic,
    output reg  [1:0] func_class,
    output reg        add_bar_sub,
    output reg  [2:0] logic_func,
    output reg        shift_src,
    output reg  [1:0] shift_func,
    output reg        reduction,
    output reg        splat_src,
    output reg        alu128_src,
    output reg        data_ram_en,
    output reg        store_bar_load,
    output reg  [1:0] load_store_type,
    output reg  [2:0] write_back_src,
    output reg        halt
);
  localparam S_FETCH         = 4'd0;
  localparam S_DECODE        = 4'd1;
  localparam S_EX_MUL        = 4'd2;
  localparam S_EX_MAC        = 4'd3;
  localparam S_EX_SIMD       = 4'd4;
  localparam S_EX_ALU        = 4'd5;
  localparam S_JUMP          = 4'd6;
  localparam S_BRANCH        = 4'd7;
  localparam S_DECJ_DECR     = 4'd8;
  localparam S_DECJ_BR       = 4'd9;
  localparam S_MEM_ACCESS    = 4'd10;
  localparam S_MEM_WB        = 4'd11;
  localparam S_MEM_AUTO_INCR = 4'd12;
  localparam S_HALT          = 4'd13;

  reg [3:0] curr_state;
  reg [3:0] next_state;

  always @(posedge clk or posedge rst) begin
    if (rst) begin
      curr_state <= S_FETCH;
    end else begin
      curr_state <= next_state;
    end
  end

  localparam R_TYPE  = 2'b00;
  localparam I_TYPE  = 2'b01;
  localparam J_TYPE  = 2'b10;
  localparam S_TYPE  = 2'b11;

  localparam WB_MUL  = 3'b000;
  localparam WB_VEC  = 3'b001;
  localparam WB_ALU  = 3'b010;
  localparam WB_DATA = 3'b011;
  localparam WB_JR   = 3'b100;
  localparam WB_RED  = 3'b101;
  localparam WB_CMOV = 3'b110;

  wire [1:0] instruction_type = opcode[7:6];
  wire [2:0] r_write_back_src = opcode[5:3];
  wire [2:0] i_write_back_src = {1'b0, opcode[5:4]};
  wire       increment = opcode[3];
  wire       mem_load = opcode[2];
  wire       fbm_inst = (instruction_type == R_TYPE && r_write_back_src == WB_MUL);
  wire       vec_mul = fbm_inst && (!opcode[2]);
  wire       mac_inst = fbm_inst && opcode[0];
  wire       mul_done = vec_mul ? mul128_done : mul32_done;

  reg        cmov_condition;
  always @(*) begin
    case (opcode[1:0])
      2'b00:   cmov_condition = zero;
      2'b01:   cmov_condition = ~zero;
      2'b10:   cmov_condition = ~zero & ~sign;
      2'b11:   cmov_condition = zero | sign;
      default: cmov_condition = 1'b0;
    endcase
  end

  always @(*) begin
    next_state = S_FETCH;

    case (curr_state)
      S_FETCH: next_state = S_DECODE;

      S_DECODE: begin
        case (instruction_type)
          R_TYPE: begin
            case (r_write_back_src)
              WB_MUL:  next_state = S_EX_MUL;
              WB_VEC:  next_state = S_EX_SIMD;
              WB_ALU:  next_state = S_EX_ALU;
              WB_JR:   next_state = S_JUMP;
              WB_RED:  next_state = S_EX_SIMD;
              WB_CMOV: next_state = S_FETCH;
              default: next_state = S_FETCH;
            endcase
          end
          I_TYPE: begin
            case (i_write_back_src)
              WB_VEC:  next_state = S_EX_SIMD;
              WB_ALU: begin
                if (opcode[3:0] == 4'b1110) next_state = S_DECJ_DECR;
                else next_state = S_EX_ALU;
              end
              WB_DATA: next_state = S_MEM_ACCESS;
              default: next_state = S_FETCH;
            endcase
          end
          J_TYPE: begin
            if (opcode[5] == 1'b0) next_state = S_JUMP;
            else next_state = S_BRANCH;
          end
          S_TYPE: begin
            if (opcode[5] == 1'b1) next_state = S_HALT;
            else next_state = S_FETCH;
          end
          default: next_state = S_FETCH;
        endcase
      end

      S_EX_MUL: begin
        if (!mul_done) next_state = S_EX_MUL;
        else if (mac_inst) next_state = S_EX_MAC;
        else next_state = S_FETCH;
      end

      S_EX_MAC:    next_state = S_FETCH;
      S_EX_SIMD:   next_state = S_FETCH;
      S_EX_ALU:    next_state = S_FETCH;
      S_JUMP:      next_state = S_FETCH;
      S_BRANCH:    next_state = S_FETCH;
      S_DECJ_DECR: next_state = S_DECJ_BR;
      S_DECJ_BR:   next_state = S_FETCH;

      S_MEM_ACCESS: begin
        if (mem_load) next_state = S_MEM_WB;
        else if (increment) next_state = S_MEM_AUTO_INCR;
        else next_state = S_FETCH;
      end

      S_MEM_WB: begin
        if (increment) next_state = S_MEM_AUTO_INCR;
        else next_state = S_FETCH;
      end

      S_MEM_AUTO_INCR: next_state = S_FETCH;
      S_HALT:          next_state = S_HALT;
      default:         next_state = S_FETCH;
    endcase
  end

  always @(*) begin
    pc_en           = 1'd0;
    fetch           = 1'd0;
    mac             = 1'd0;
    rf_write_src    = 2'd0;
    write32_en      = 1'd0;
    write128_en     = 1'd0;
    branch          = 1'd0;
    br_type         = 2'd0;
    pc_src          = 2'd0;
    mul32_start     = 1'd0;
    mul128_start    = 1'd0;
    alu32_src       = 3'd0;
    arithmetic      = 1'd0;
    func_class      = 2'd0;
    add_bar_sub     = 1'd0;
    logic_func      = 3'd0;
    shift_src       = 1'd0;
    shift_func      = 2'd0;
    reduction       = 1'd0;
    splat_src       = 1'd0;
    alu128_src      = 1'd0;
    data_ram_en     = 1'd0;
    store_bar_load  = 1'd0;
    load_store_type = 2'd0;
    write_back_src  = 3'd0;
    halt            = 1'd0;

    case (curr_state)
      S_FETCH: begin
        fetch = 1'b1;
      end

      S_DECODE: begin
        case (instruction_type)
          R_TYPE: begin
            case (r_write_back_src)
              WB_MUL: begin
                if (vec_mul) mul128_start = 1'b1;
                else mul32_start = 1'b1;
              end
              WB_CMOV: begin
                pc_en          = 1'b1;
                pc_src         = 2'b00;
                rf_write_src   = 2'b00;
                write_back_src = r_write_back_src;
                write32_en     = cmov_condition;
              end
              WB_VEC, WB_ALU, WB_JR, WB_RED: begin
                // Control signal generated in the next respective states
              end
              default: begin
                pc_en = 1'b1;
              end
            endcase
          end
          I_TYPE: begin
            case (i_write_back_src)
              WB_VEC, WB_ALU, WB_DATA: begin
                // Control signal generated in the next respective states
              end
              default: begin
                pc_en = 1'b1;
              end
            endcase
          end
          J_TYPE: begin  // Control signal generated in the next S_JUMP / S_BRANCH state
          end
          S_TYPE: begin
            if (opcode[5]) begin
              pc_en = 1'b0;
            end else begin
              pc_src = 2'b00;
              pc_en  = 1'b1;
            end
          end
        endcase
      end

      S_EX_MUL: begin
        if (mul_done && !mac_inst) begin
          pc_en          = 1'b1;
          pc_src         = 2'b00;
          rf_write_src   = 2'b00;
          write_back_src = r_write_back_src;
          if (vec_mul) write128_en = 1'b1;
          else write32_en = 1'b1;
        end
      end

      S_EX_MAC: begin
        mac          = 1'b1;
        func_class   = 2'b10;
        add_bar_sub  = 1'b0;
        rf_write_src = 2'b00;
        pc_src       = 2'b00;
        pc_en        = 1'b1;
        if (vec_mul) begin
          alu128_src     = 1'b1;
          reduction      = 1'b0;
          write_back_src = WB_VEC;
          write128_en    = 1'b1;
        end else begin
          alu32_src      = 3'b010;
          write_back_src = WB_ALU;
          write32_en     = 1'b1;
        end
      end

      S_EX_SIMD: begin
        case (instruction_type)
          R_TYPE: begin
            alu128_src     = 1'b0;
            splat_src      = opcode[2];
            func_class     = opcode[1:0];
            add_bar_sub    = funct[6];
            logic_func     = funct[5:3];
            reduction      = funct[2];
            write128_en    = ~funct[2];
            write32_en     = funct[2];
            rf_write_src   = 2'b00;
            write_back_src = r_write_back_src;
            pc_src         = 2'b00;
            pc_en          = 1'b1;
          end
          I_TYPE: begin
            alu128_src     = 1'b0;
            splat_src      = opcode[2];
            func_class     = opcode[1:0];
            reduction      = 1'b0;
            write128_en    = 1'b1;
            rf_write_src   = 2'b01;
            write_back_src = i_write_back_src;
            pc_src         = 2'b00;
            pc_en          = 1'b1;
          end
        endcase
      end

      S_EX_ALU: begin
        case (instruction_type)
          R_TYPE: begin
            alu32_src      = 3'b000;
            write32_en     = opcode[2];
            rf_write_src   = 2'b00;
            func_class     = opcode[1:0];
            add_bar_sub    = funct[6];
            logic_func     = funct[5:3];
            shift_src      = funct[2];
            shift_func     = funct[1:0];
            arithmetic     = (opcode[1:0] == 2'b10);
            write_back_src = r_write_back_src;
            pc_src         = 2'b00;
            pc_en          = 1'b1;
          end
          I_TYPE: begin
            alu32_src      = (opcode[1:0] == 2'b11) ? 3'b100 : 3'b001;
            write32_en     = 1'b1;
            rf_write_src   = 2'b01;
            logic_func     = {1'b0, opcode[3:2]};
            add_bar_sub    = opcode[3] & opcode[2];
            func_class     = opcode[1:0];
            arithmetic     = (opcode[1:0] == 2'b10);
            write_back_src = i_write_back_src;
            pc_src         = 2'b00;
            pc_en          = 1'b1;
          end
        endcase
      end

      S_JUMP: begin
        pc_src = opcode[1:0];
        pc_en  = 1'b1;
        if (instruction_type == J_TYPE && opcode[4] == 1'b1) begin
          write32_en     = 1'b1;
          rf_write_src   = 2'b10;
          write_back_src = WB_JR;
        end
      end

      S_BRANCH: begin
        branch  = 1'b1;
        br_type = opcode[3:2];
        pc_src  = opcode[1:0];
        pc_en   = 1'b1;
      end

      S_DECJ_DECR: begin
        alu32_src       = 3'b011;
        load_store_type = 2'b00;
        add_bar_sub     = 1'b1;
        func_class      = 2'b10;
        arithmetic      = 1'b1;
        write_back_src  = i_write_back_src;
        rf_write_src    = 2'b11;
        write32_en      = 1'b1;
      end

      S_DECJ_BR: begin
        branch  = 1'b1;
        br_type = 2'b01;
        pc_src  = 2'b00;
        pc_en   = 1'b1;
      end

      S_MEM_ACCESS: begin
        alu32_src       = 3'b001;
        func_class      = 2'b10;
        add_bar_sub     = 1'b0;
        arithmetic      = 1'b0;
        data_ram_en     = 1'b1;
        store_bar_load  = mem_load;
        load_store_type = opcode[1:0];
        if (!mem_load && !increment) begin
          pc_src = 2'b00;
          pc_en  = 1'b1;
        end
      end

      S_MEM_WB: begin
        load_store_type = opcode[1:0];
        write_back_src  = WB_DATA;
        rf_write_src    = 2'b01;
        if (opcode[1:0] == 2'b10) write128_en = 1'b1;
        else write32_en = 1'b1;
        if (!increment) begin
          pc_src = 2'b00;
          pc_en  = 1'b1;
        end
      end

      S_MEM_AUTO_INCR: begin
        alu32_src       = 3'b011;
        load_store_type = opcode[1:0];
        func_class      = 2'b10;
        add_bar_sub     = 1'b0;
        arithmetic      = 1'b0;
        write_back_src  = WB_ALU;
        rf_write_src    = 2'b11;
        write32_en      = 1'b1;
        pc_src          = 2'b00;
        pc_en           = 1'b1;
      end

      S_HALT: begin
        pc_en = 1'b0;
        halt  = 1'b1;
      end
    endcase
  end
endmodule
