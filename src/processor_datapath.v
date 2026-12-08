module processor_datapath (
    input wire       clk,
    input wire       rst,
    input wire       pc_en,
    input wire [1:0] br_type,
    input wire [1:0] pc_src,
    input wire       stall_if,
    input wire       stall_id,
    input wire       flush_if_id
);
  localparam [31:0] NOP_INST = 32'hC0000000;
  wire [31:0] next_pc;
  wire [31:0] curr_pc;
  pc_unit pcu (
      .clk    (clk),
      .rst    (rst),
      .pc_en  (pc_en),
      .next_pc(next_pc),
      .curr_pc(curr_pc)
  );

  wire [31:0] if_id_inst;
  wire [31:0] if_id_pc_plus_4;
  wire [31:0] rs_data;
  wire [15:0] if_id_imm = if_id_inst[15:0];
  wire [23:0] if_id_jta = if_id_inst[23:0];
  wire zero;
  wire sign;
  next_addr na (
      .if_id_pc_plus_4(if_id_pc_plus_4),
      .id_branch      (id_branch),
      .if_id_imm      (if_id_imm),
      .if_id_jta      (if_id_jta),
      .rs             (rs_data),
      .br_type        (br_type),
      .pc_src         (pc_src),
      .zero           (zero),
      .sign           (sign),
      .next_pc        (next_pc)
  );

  instruction_memory inst (
      .clk            (clk),
      .rst            (rst),
      .stall_if       (stall_if),
      .stall_id       (stall_id),
      .flush_if_id    (flush_if_id),
      .inst_addr      (curr_pc),
      .id_instruction (if_id_inst),
      .if_id_pc_plus_4(if_id_pc_plus_4)
  );

  wire [ 3:0] id_rs_addr = if_id_inst[23:20];
  wire [ 3:0] id_rt_addr = if_id_inst[19:16];
  wire [ 3:0] id_rd_addr = if_id_inst[15:12];
  wire [ 3:0] wb_write32_addr;
  wire [ 3:0] wb_write32_en;
  wire [31:0] wb_write32_data;
  wire [31:0] rt_data;
  wire [31:0] rd_data;
  register_file16x32 rf32 (
      .clk       (clk),
      .rst       (rst),
      .rs_addr   (id_rs_addr),
      .rt_addr   (id_rt_addr),
      .rd_addr   (id_rd_addr),
      .write_addr(wb_write32_addr),
      .write_en  (wb_write32_en),
      .write_data(wb_write32_data),
      .rs_data   (rs_data),
      .rt_data   (rt_data),
      .rd_data   (rd_data)
  );

  wire [  1:0] id_vs_addr = id_rs_addr[1:0];
  wire [  1:0] id_vt_addr = id_rt_addr[1:0];
  wire [  1:0] id_vd_addr = id_rd_addr[1:0];
  wire [  1:0] wb_write128_addr = wb_write32_addr[1:0];
  wire         wb_write_128_en;
  wire [127:0] wb_write128_data;
  wire [127:0] vs_data;
  wire [127:0] vt_data;
  wire [127:0] vd_data;
  register_file4x128 rf128 (
      .clk       (clk),
      .rst       (rst),
      .vs_addr   (id_vs_addr),
      .vt_addr   (id_vt_addr),
      .vd_addr   (id_vd_addr),
      .write_addr(wb_write128_addr),
      .write_en  (wb_write128_en),
      .write_data(wb_write128_data),
      .vs_data   (vs_data),
      .vt_data   (vt_data),
      .vd_data   (vd_data)
  );

  reg  [ 31:0] id_ex_inst;
  reg  [ 31:0] id_ex_imm;
  reg  [ 31:0] id_ex_rs;
  reg  [ 31:0] id_ex_rt;
  reg  [ 31:0] id_ex_rd;
  reg  [127:0] id_ex_vs;
  reg  [127:0] id_ex_vt;
  reg  [127:0] id_ex_vd;
  reg  [ 31:0] id_ex_auto_incr;

  wire [ 31:0] if_id_se_imm;
  sign_extender se (
      .imm   (if_id_imm),
      .result(if_id_se_imm)
  );

  localparam [2:0] NORMAL = 2'b00;
  localparam [2:0] FWD_EX = 2'b01;
  localparam [2:0] FWD_MEM = 2'b10;
  localparam [2:0] FWD_WB = 2'b11;
  localparam [2:0] FWD_EX_RED = 3'b100;
  wire [ 31:0] ex_alu32_result;
  wire [127:0] ex_alu128_result;
  wire [ 31:0] mem_wb32_data;
  wire [127:0] mem_wb128_data;
  wire [ 31:0] ex_reduction_result;
  always @(posedge clk or posedge rst) begin
    if (rst) begin
      id_ex_inst      <= NOP_INST;
      id_ex_imm       <= 32'd0;
      id_ex_rs        <= 32'd0;
      id_ex_rt        <= 32'd0;
      id_ex_rd        <= 32'd0;
      id_ex_vs        <= 128'd0;
      id_ex_vt        <= 128'd0;
      id_ex_vd        <= 128'd0;
      id_ex_auto_incr <= 32'd0;
    end else if (!stall_id) begin
      id_ex_inst <= if_id_inst;
      id_ex_imm  <= if_id_se_imm;
      case (load_store_type)
        2'b00:   id_ex_auto_incr <= 32'd1;
        2'b01:   id_ex_auto_incr <= 32'd4;
        2'b10:   id_ex_auto_incr <= 32'd16;
        default: id_ex_auto_incr <= 32'd0;
      endcase
      case (rs_src)
        NORMAL:     id_ex_rs <= rs_data;
        FWD_EX:     id_ex_rs <= ex_alu32_result;
        FWD_MEM:    id_ex_rs <= mem_wb32_data;
        FWD_WB:     id_ex_rs <= rs_data;  // Forwarded in the register file module itself
        FWD_EX_RED: id_ex_rs <= ex_reduction_result;
      endcase
      case (rt_src)
        NORMAL:     id_ex_rt <= rt_data;
        FWD_EX:     id_ex_rt <= ex_alu32_result;
        FWD_MEM:    id_ex_rt <= mem_wb32_data;
        FWD_WB:     id_ex_rt <= rt_data;  // Forwarded in the register file module itself
        FWD_EX_RED: id_ex_rt <= ex_reduction_result;
      endcase
      case (rd_src)
        NORMAL:     id_ex_rd <= rd_data;
        FWD_EX:     id_ex_rd <= ex_alu32_result;
        FWD_MEM:    id_ex_rd <= mem_wb32_data;
        FWD_WB:     id_ex_rd <= rd_data;  // Forwarded in the register file module itself
        FWD_EX_RED: id_ex_rd <= ex_reduction_result;
      endcase
      case (vs_src)
        NORMAL[1:0]:  id_ex_vs <= vs_data;
        FWD_EX[1:0]:  id_ex_vs <= ex_alu128_result;
        FWD_MEM[1:0]: id_ex_vs <= mem_wb128_data;
        FWD_WB[1:0]:  id_ex_vs <= vs_data;  // Forwarded in the register file module itself
      endcase
      case (vt_src)
        NORMAL[1:0]:  id_ex_vt <= vt_data;
        FWD_EX[1:0]:  id_ex_vt <= ex_alu128_result;
        FWD_MEM[1:0]: id_ex_vt <= mem_wb128_data;
        FWD_WB[1:0]:  id_ex_vt <= vt_data;  // Forwarded in the register file module itself
      endcase
      case (vd_src)
        NORMAL[1:0]:  id_ex_vd <= vd_data;
        FWD_EX[1:0]:  id_ex_vd <= ex_alu128_result;
        FWD_MEM[1:0]: id_ex_vd <= mem_wb128_data;
        FWD_WB[1:0]:  id_ex_vd <= vd_data;  // Forwarded in the register file module itself
      endcase
    end
  end

  wire        mul32_start;
  wire        mul32_busy;
  wire        mul32_done;
  wire [31:0] mul32_result;
  wire [31:0] mul32_hi_result;
  fast_booth_multiplier32 fmb32 (
      .clk         (clk),
      .rst         (rst),
      .start       (mul32_start),
      .multiplicand(id_ex_rs),
      .multiplier  (id_ex_rt),
      .lo          (mul32_result),
      .hi          (mul32_hi_result),
      .busy        (mul32_busy),
      .done        (mul32_done)
  );

  wire         mul128_start;
  wire         mul128_busy;
  wire         mul128_done;
  wire [127:0] mul128_result;
  wire [127:0] mul128_hi_result;
  fast_booth_multiplier128 fmb128 (
      .clk         (clk),
      .rst         (rst),
      .start       (mul128_start),
      .multiplicand(id_ex_vs),
      .multiplier  (id_ex_vt),
      .lo          (mul128_result),
      .hi          (mul128_hi_result),
      .busy        (mul128_busy),
      .done        (mul128_done)
  );

  wire [31:0] alu32_input1;
  always @(*) begin
    case (mac)
      1'b0:    alu32_input1 = id_ex_rs;
      1'b1:    alu32_input1 = id_ex_rd;
      default: alu32_input1 = 32'd0;
    endcase
  end

  wire [31:0] alu32_input2;
  localparam [1:0] RT        = 2'b00;
  localparam [1:0] IMM       = 2'b01;
  localparam [1:0] MUL       = 2'b10;
  localparam [1:0] AUTO_INCR = 2'b11;
  always @(*) begin
    case (alu32_src)
      RT:        alu32_input2 = id_ex_rt;
      IMM:       alu32_input2 = id_ex_imm;
      MUL:       alu32_input2 = mul32_result;
      AUTO_INCR: alu32_input2 = id_ex_auto_incr;
      default:   alu32_input2 = 32'd0;
    endcase
  end

  wire [4:0] id_ex_shamt = id_ex_inst[11:7];
  alu32 a32 (
      .clk        (clk),
      .rst        (rst),
      .arithmetic (arithmetic),
      .input1     (alu32_input1),
      .input2     (alu32_input2),
      .shamt      (id_ex_shamt),
      .func_class (func_class),
      .add_bar_sub(add_bar_sub),
      .logic_func (logic_func),
      .shift_src  (shift_src),
      .shift_func (shift_func),
      .result     (ex_alu32_result),
      .zero       (zero),
      .sign       (sign)
  );

  wire [127:0] alu128_input1;
  always @(*) begin
    case (mac)
      1'b0:    alu128_input1 = id_ex_vs;
      1'b1:    alu128_input1 = id_ex_vd;
      default: alu128_input1 = 128'd0;
    endcase
  end

  wire [127:0] alu128_input2;
  localparam FROM_VT   = 1'b0;
  localparam FROM_MULV = 1'b1;
  always @(*) begin
    case (alu128_src)
      FROM_VT:   alu128_input2 = id_ex_vt;
      FROM_MULV: alu128_input2 = id_ex_mul128_result;
      default:   alu128_input2 = 128'd0;
    endcase
  end

  alu128 a128 (
      .func_class      (func_class),
      .reduction       (reduction),
      .logic_func      (logic_func[1:0]),
      .add_bar_sub     (add_bar_sub),
      .splat_src       (splat_src),
      .rs_data         (id_ex_rs),
      .imm_data        (id_ex_imm),
      .shamt           (id_ex_shamt),
      .input1          (alu128_input1),
      .input2          (alu128_input2),
      .result          (ex_alu128_result),
      .reduction_result(ex_reduction_result)
  );

  reg [ 31:0] ex_mem_rs;
  reg [ 31:0] ex_mem_mul32_result;
  reg [127:0] ex_mem_mul128_result;
  reg [ 31:0] ex_mem_rt;
  reg [127:0] ex_mem_vt;
  reg [ 31:0] ex_mem_alu32_result;
  reg [127:0] ex_mem_alu128_result;
  reg [ 31:0] ex_mem_reduction_result;
  reg [ 31:0] ex_mem_inst;
  always @(posedge clk or posedge rst) begin
    if (rst) begin
      ex_mem_inst             <= NOP_INST;
      ex_mem_rs               <= 32'd0;
      ex_mem_mul32_result     <= 32'd0;
      ex_mem_mul128_result    <= 128'd0;
      ex_mem_rt               <= 32'd0;
      ex_mem_vt               <= 128'd0;
      ex_mem_alu32_result     <= 32'd0;
      ex_mul_alu128_reslut    <= 128'd0;
      ex_mem_reduction_result <= 32'd0;
    end else if (!stall_ex) begin
      ex_mem_inst             <= id_ex_inst;
      ex_mem_rs               <= 32'd0;
      ex_mem_mul32_result     <= mul32_result;
      ex_mem_mul128_result    <= mul128_result;
      ex_mem_rt               <= id_ex_rt;
      ex_mem_vt               <= id_ex_vt;
      ex_mem_alu32_result     <= ex_alu32_result;
      ex_mem_alu128_result    <= ex_alu128_result;
      ex_mem_reduction_result <= ex_reduction_result;
    end
  end

  data_memory data (
      .clk            (clk),
      .rst            (rst),
      .data_ram_en    (data_ram_en),
      .store_bar_load (store_bar_load),
      .data_addr      (id_ex_alu32_result),
      .vector_input   (ex_mem_vt),
      .scalar_input   (ex_mem_rt),
      .load_store_type(load_store_type),
      .vector_result  (mem_wb128_data),
      .scalar_result  (mem_wb32_data)
  );

  reg [ 31:0] mem_wb_inst;
  reg [ 31:0] mem_wb_mul32_result;
  reg [ 31:0] mem_wb_mul128_result;
  reg [ 31:0] mem_wb_rs;
  reg [ 31:0] mem_wb_alu32_result;
  reg [127:0] mem_wb_alu128_result;
  reg [ 32:0] mem_wb_reduction_result;
  always @(posedge clk or posedge rst) begin
    if (rst) begin
      mem_wb_inst             <= NOP_INST;
      mem_wb_rs               <= 32'd0;
      mem_wb_mul32_result     <= 32'd0;
      mem_wb_mul128_result    <= 128'd0;
      mem_wb_alu32_result     <= 32'd0;
      mem_wb_alu128_result    <= 128'd0;
      mem_wb_reduction_result <= 32'd0;
    end else begin
      mem_wb_inst             <= ex_mem_inst;
      mem_wb_rs               <= ex_mem_rs;
      mem_wb_mul32_result     <= ex_mem_mul32_result;
      mem_wb_mul128_result    <= ex_mem_mul128_result;
      mem_wb_alu32_result     <= ex_mem_alu32_result;
      mem_wb_alu128_result    <= ex_mem_alu128_result;
      mem_wb_reduction_result <= ex_mem_reduction_result;
    end
  end

  localparam [2:0] FROM_MUL       = 3'b000;
  localparam [2:0] FROM_VEC       = 3'b001;
  localparam [2:0] FROM_ALU       = 3'b010;
  localparam [2:0] FROM_DATA      = 3'b011;
  localparam [2:0] FROM_NEXT_ADDR = 3'b100;
  localparam [2:0] FROM_RED       = 3'b101;
  localparam [2:0] FROM_CMOV      = 3'b110;
  always @(*) begin
    case (write_back_src)
      FROM_MUL:       wb_write32_data = mem_wb_mul32_result;
      FROM_VEC:       wb_write32_data = 32'd0;  // vector register file employed
      FROM_ALU:       wb_write32_data = mem_wb_alu32_result;
      FROM_DATA:      wb_write32_data = mem_wb32_data;
      FROM_NEXT_ADDR: wb_write32_data = mem_wb_incr_pc;
      FROM_RED:       wb_write32_data = mem_wb_reduction_result;
      FROM_CMOV:      wb_write32_data = mem_wb_rs;
      default:        wb_write32_data = 32'd0;
    endcase

    case (write_back_src[1:0])
      FROM_MUL:  wb_write128_data = mem_wb_mul128_result;
      FROM_VEC:  wb_write128_data = mem_wb_alu128_result;
      FROM_DATA: wb_write128_data = mem_wb128_data;
      default:   wb_write128_data = 128'd0;
    endcase
  end
endmodule

// // Datapath for the RISC / SIMD multi-cycle processor
// // Connects the PC unit, instruction ROM, scalar (16x32) and vector (4x128)
// // register files, next-address logic, 32-bit ALU, 128-bit SIMD ALU, 32-bit
// // and 128-bit fast Booth multipliers, and dual-port data memory.
// //
// // @params:
// //      * clk             : system clock
// //      * rst             : asynchronous active-high reset
// //      * pc_en           : enable PC update
// //      * fetch           : enable instruction ROM fetch and IR latch
// //      * mac             : select rd/vd on register1 port for MAC accumulation
// //      * rf_write_src    : destination register selector (00: rd, 01: rt, 10: r15, 11: rs)
// //      * write32_en      : write enable for 16x32 scalar register file
// //      * write128_en     : write enable for 4x128 vector register file
// //      * branch          : enable conditional branch target selection
// //      * br_type         : branch condition code (00: Z, 01: ~Z, 10: ~Z&~N, 11: Z|N)
// //      * pc_src          : next PC mux select (00: branch/seq, 01: JTA, 10: rs)
// //      * mul32_start     : start pulse for 32-bit multiplier
// //      * mul128_start    : start pulse for 4x32-bit vector multiplier
// //      * alu32_src       : ALU32 input2 select (000: rt, 001: se_imm, 010: mul32, 011: incr, 100: ze_imm)
// //      * arithmetic      : update zero and sign flags from ALU32 result
// //      * func_class      : ALU32 / ALU128 operation class
// //      * add_bar_sub     : 0 for add, 1 for subtract
// //      * logic_func      : bitwise logic operation select
// //      * shift_src       : 0 for shamt field, 1 for rt[4:0]
// //      * shift_func      : shift operation select
// //      * reduction       : enable vector-to-scalar reduction in ALU128
// //      * splat_src       : 0 for imm_data, 1 for rs_data in ALU128 splat
// //      * alu128_src      : ALU128 input2 select (0: vt, 1: mul128)
// //      * data_ram_en     : enable data memory access
// //      * store_bar_load  : 0 for store, 1 for load
// //      * load_store_type : access width (00: byte, 01: word, 10: vector)
// //      * write_back_src  : writeback data source selector
// //      * mul32_busy      : 32-bit multiplier busy flag
// //      * mul32_done      : 32-bit multiplier done flag
// //      * mul128_busy     : 128-bit multiplier busy flag
// //      * mul128_done     : 128-bit multiplier done flag
// //      * zero            : latched ALU zero flag
// //      * sign            : latched ALU sign flag
// //      * opcode          : instruction opcode [31:24]
// //      * funct           : R-type funct [6:0]
// 
// module processor_datapath (
//     input  wire       clk,
//     input  wire       rst,
//     input  wire       pc_en,
//     input  wire       fetch,
//     input  wire       mac,
//     input  wire [1:0] rf_write_src,
//     input  wire       write32_en,
//     input  wire       write128_en,
//     input  wire       branch,
//     input  wire [1:0] br_type,
//     input  wire [1:0] pc_src,
//     input  wire       mul32_start,
//     input  wire       mul128_start,
//     input  wire [2:0] alu32_src,
//     input  wire       arithmetic,
//     input  wire [1:0] func_class,
//     input  wire       add_bar_sub,
//     input  wire [2:0] logic_func,
//     input  wire       shift_src,
//     input  wire [1:0] shift_func,
//     input  wire       reduction,
//     input  wire       splat_src,
//     input  wire       alu128_src,
//     input  wire       data_ram_en,
//     input  wire       store_bar_load,
//     input  wire [1:0] load_store_type,
//     input  wire [2:0] write_back_src,
//     output wire       mul32_busy,
//     output wire       mul32_done,
//     output wire       mul128_busy,
//     output wire       mul128_done,
//     output wire       zero,
//     output wire       sign,
//     output wire [7:0] opcode,
//     output wire [6:0] funct
// );
// 
//   wire [31:0] next_pc;
//   wire [31:0] curr_pc;
//   pc_unit pcu (
//       .clk    (clk),
//       .rst    (rst),
//       .pc_en  (pc_en),
//       .next_pc(next_pc),
//       .curr_pc(curr_pc)
//   );
// 
// 
//   wire [ 3:0] rs_addr;
//   wire [ 3:0] rt_addr;
//   wire [ 3:0] rd_addr;
//   wire [ 4:0] shamt;
//   wire [15:0] imm;
//   wire [23:0] jta;
// 
//   instruction_memory inst (
//       .clk      (clk),
//       .rst      (rst),
//       .fetch    (fetch),
//       .inst_addr(curr_pc),
//       .opcode   (opcode),
//       .rs_addr  (rs_addr),
//       .rt_addr  (rt_addr),
//       .rd_addr  (rd_addr),
//       .shamt    (shamt),
//       .funct    (funct),
//       .imm      (imm),
//       .jta      (jta)
//   );
// 
// 
//   reg  [ 3:0] write_addr;
//   reg  [31:0] write32_data;
//   wire [31:0] reg32_data1;
//   wire [31:0] reg32_data2;
// 
//   always @(*) begin
//     case (rf_write_src)
//       2'b00: write_addr = rd_addr;  // R type
//       2'b01: write_addr = rt_addr;  // I type
//       2'b10: write_addr = 4'd15;  // jal ($ra)
//       2'b11: write_addr = rs_addr;  // increment load/store and decj
//     endcase
//   end
// 
//   register_file16x32 rf32 (
//       .clk       (clk),
//       .rst       (rst),
//       .rs_addr   (rs_addr),
//       .rt_addr   (rt_addr),
//       .rd_addr   (rd_addr),
//       .mac       (mac),
//       .write_addr(write_addr),
//       .write_data(write32_data),
//       .write_en  (write32_en),
//       .register1 (reg32_data1),
//       .register2 (reg32_data2)
//   );
// 
//   wire [127:0] reg128_data1;
//   wire [127:0] reg128_data2;
//   reg  [127:0] write_data128;
//   register_file4x128 rf128 (
//       .clk       (clk),
//       .rst       (rst),
//       .vs_addr   (rs_addr[1:0]),
//       .vt_addr   (rt_addr[1:0]),
//       .vd_addr   (rd_addr[1:0]),
//       .mac       (mac),
//       .write_addr(write_addr[1:0]),
//       .write_data(write_data128),
//       .write_en  (write128_en),
//       .register1 (reg128_data1),
//       .register2 (reg128_data2)
//   );
// 
//   wire [31:0] incr_pc;
//   next_addr na (
//       .branch   (branch),
//       .zero_flag(zero),
//       .sign_flag(sign),
//       .imm      (imm),
//       .jta      (jta),
//       .rs_data  (reg32_data1),
//       .br_type  (br_type),
//       .pc_src   (pc_src),
//       .curr_pc  (curr_pc),
//       .incr_pc  (incr_pc),
//       .next_pc  (next_pc)
//   );
// 
//   wire [31:0] se_imm;
//   wire [31:0] ze_imm = {16'd0, imm};
//   sign_extender se (
//       .imm   (imm),
//       .result(se_imm)
//   );
// 
//   wire [31:0] mul32_result;
//   wire [31:0] mul32_hi_result;
//   fast_booth_multiplier32 fbm32 (
//       .clk         (clk),
//       .rst         (rst),
//       .start       (mul32_start),
//       .multiplicand(reg32_data1),
//       .multiplier  (reg32_data2),
//       .lo          (mul32_result),
//       .hi          (mul32_hi_result),
//       .busy        (mul32_busy),
//       .done        (mul32_done)
//   );
// 
//   wire [127:0] mul128_result;
//   wire [127:0] mul128_hi_result;
//   fast_booth_multiplier128 fbm128 (
//       .clk         (clk),
//       .rst         (rst),
//       .start       (mul128_start),
//       .multiplicand(reg128_data1),
//       .multiplier  (reg128_data2),
//       .lo          (mul128_result),
//       .hi          (mul128_hi_result),
//       .busy        (mul128_busy),
//       .done        (mul128_done)
//   );
// 
//   reg [31:0] alu32_input2;
// 
//   reg [31:0] incr_value;
//   always @(*) begin
//     case (load_store_type)
//       2'b00:   incr_value = 32'd1;
//       2'b01:   incr_value = 32'd4;
//       2'b10:   incr_value = 32'd16;
//       default: incr_value = 32'd0;
//     endcase
//   end
// 
//   always @(*) begin
//     case (alu32_src)
//       3'b000:  alu32_input2 = reg32_data2;
//       3'b001:  alu32_input2 = se_imm;
//       3'b010:  alu32_input2 = mul32_result;
//       3'b011:  alu32_input2 = incr_value;
//       3'b100:  alu32_input2 = ze_imm;
//       default: alu32_input2 = 32'd0;
//     endcase
//   end
// 
//   wire [31:0] alu32_result;
//   alu32 a32 (
//       .clk        (clk),
//       .rst        (rst),
//       .arithmetic (arithmetic),
//       .input1     (reg32_data1),
//       .input2     (alu32_input2),
//       .shamt      (shamt),
//       .func_class (func_class),
//       .add_bar_sub(add_bar_sub),
//       .logic_func (logic_func),
//       .shift_src  (shift_src),
//       .shift_func (shift_func),
//       .result     (alu32_result),
//       .zero       (zero),
//       .sign       (sign)
//   );
// 
//   reg [127:0] alu128_input2;
//   always @(*) begin
//     case (alu128_src)
//       1'b0:    alu128_input2 = reg128_data2;
//       1'b1:    alu128_input2 = mul128_result;
//       default: alu128_input2 = 128'd0;
//     endcase
//   end
// 
//   wire [127:0] alu128_result;
//   wire [ 31:0] alu128_reduction_result;
//   alu128 a128 (
//       .func_class      (func_class),
//       .reduction       (reduction),
//       .logic_func      (logic_func[1:0]),
//       .add_bar_sub     (add_bar_sub),
//       .splat_src       (splat_src),
//       .rs_data         (reg32_data1),
//       .imm_data        (se_imm),
//       .shamt           (shamt),
//       .input1          (reg128_data1),
//       .input2          (alu128_input2),
//       .result          (alu128_result),
//       .reduction_result(alu128_reduction_result)
//   );
// 
// 
//   wire [127:0] vector_result;
//   wire [ 31:0] scalar_result;
//   data_memory data (
//       .clk            (clk),
//       .rst            (rst),
//       .data_ram_en    (data_ram_en),
//       .store_bar_load (store_bar_load),
//       .data_addr      (alu32_result[17:0]),
//       .vector_input   (reg128_data2),
//       .scalar_input   (reg32_data2),
//       .load_store_type(load_store_type),
//       .vector_result  (vector_result),
//       .scalar_result  (scalar_result)
//   );
// 
//   always @(*) begin
//     case (write_back_src)
//       3'b000:  write32_data = mul32_result;
//       3'b010:  write32_data = alu32_result;
//       3'b011:  write32_data = scalar_result;
//       3'b100:  write32_data = incr_pc;
//       3'b101:  write32_data = alu128_reduction_result;
//       3'b110:  write32_data = reg32_data1;
//       default: write32_data = 32'd0;
//     endcase
//   end
// 
//   always @(*) begin
//     case (write_back_src[1:0])
//       2'b00:   write_data128 = mul128_result;
//       2'b01:   write_data128 = alu128_result;
//       2'b11:   write_data128 = vector_result;
//       default: write_data128 = 128'd0;
//     endcase
//   end
// endmodule
