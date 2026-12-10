// Pipelined datapath for the 5-stage (IF -> ID -> EX -> MEM -> WB) RISC / SIMD processor
// Connects the PC unit, synchronous instruction ROM (IF/ID), 3-read/2-write scalar
// (16x32) and 3-read/1-write vector (4x128) register files, ID-stage next-address
// logic, EX forwarding muxes, 32-bit ALU, 128-bit SIMD ALU, multi-cycle 32-bit and
// 128-bit fast Booth multipliers, post-increment/decj adder, and dual-port data RAM.
//
// @params:
//      * clk                 : system clock
//      * rst                 : asynchronous active-high reset
//      * pc_en               : enable PC update
//      * if_id_inst          : instruction word in ID stage (from IF/ID ROM)
//      * redirect_taken      : 1 when ID-stage branch/jump redirects PC from curr_pc + 4
//      * id_rs_src           : ID-stage rs forwarding mux select (000: RF, 001: EX/MEM, 010: WB, 011: EX/MEM incr, 100: MEM/WB incr)
//      * id_decj             : 1 if ID instruction is decj
//      * id_branch           : 1 if ID instruction is a conditional branch (bz..bl)
//      * id_br_type          : branch condition code (00: Z, 01: ~Z, 10: ~Z&~N, 11: Z|N)
//      * id_pc_src           : next PC mux select (00: branch/seq, 01: JTA, 10: rs)
//      * stall_if            : stall IF stage (passed to instruction_memory)
//      * stall_id            : stall IF/ID stage and inject bubble into ID/EX when !stall_ex
//      * flush_if_id         : flush IF/ID instruction to NOP when not stalled
//      * wb_write_src        : WB primary destination selector (00: rd, 01: rt, 10: r15)
//      * ex_incr_type        : EX post-increment/decrement step (00: +1, 01: +4, 10: +16, 11: -1)
//      * wb_incr_en          : write enable for WB auto-increment / decj rf32 port
//      * wb_write32_en       : primary write enable for 16x32 scalar register file
//      * wb_write128_en      : write enable for 4x128 vector register file
//      * id_ex_inst          : latched instruction word in EX stage
//      * ex_mac              : select rd/vd on ALU input1 port for MAC accumulation
//      * ex_alu32_src        : ALU32 input2 select (00: rt, 01: se_imm, 10: mul32, 11: ze_imm)
//      * ex_alu128_src       : ALU128 input2 select (0: vt, 1: mul128)
//      * ex_rs_src           : EX scalar rs forwarding select (000: ID/EX, 001: EX/MEM, 010: WB, 011: EX/MEM incr, 100: MEM/WB incr)
//      * ex_rt_src           : EX scalar rt forwarding select (same encoding as ex_rs_src)
//      * ex_rd_src           : EX scalar rd forwarding select (same encoding as ex_rs_src)
//      * ex_vs_src           : EX vector vs forwarding select (00: ID/EX, 01: EX/MEM, 10: WB)
//      * ex_vt_src           : EX vector vt forwarding select (same encoding as ex_vs_src)
//      * ex_vd_src           : EX vector vd forwarding select (same encoding as ex_vs_src)
//      * ex_load_stall       : 1 when EX waits on a MEM load (suppresses multiplier start)
//      * mul32_start         : EX trigger for 32-bit Booth multiplier (pulse-gated internally)
//      * mul32_busy          : 32-bit multiplier busy flag
//      * mul32_done          : 32-bit multiplier done flag
//      * mul128_start        : EX trigger for 4x32-bit vector multiplier (pulse-gated internally)
//      * mul128_busy         : 128-bit multiplier busy flag
//      * mul128_done         : 128-bit multiplier done flag
//      * ex_func_class       : ALU32 / ALU128 operation class (00: lui/splat, 01: shift/valign, 10: add/sub, 11: logic)
//      * ex_add_bar_sub      : 0 for add, 1 for subtract
//      * ex_logic_func       : bitwise logic operation select
//      * ex_shift_src        : 0 for shamt field, 1 for rt[4:0]
//      * ex_shift_func       : shift operation select
//      * ex_reduction        : enable vector-to-scalar reduction in ALU128
//      * ex_splat_src        : 0 for imm_data, 1 for rs_data in ALU128 splat
//      * ex_cmov_type        : conditional move condition (00: Z, 01: ~Z, 10: ~Z&~N, 11: Z|N)
//      * ex_mem_inst         : latched instruction word in MEM stage
//      * stall_ex            : hold ID/EX (updating operands from forwarding) and bubble EX/MEM
//      * ex_mem_result32_src : EX/MEM scalar result select (000: mul32, 001: alu32, 010: cmov, 011: reduction, 100: PC+4)
//      * ex_mem_result128_src: EX/MEM vector result select (0: mul128, 1: alu128)
//      * ex_arithmetic       : update zero/sign flags from EX ALU32 and forward combinational flags
//      * zero                : active zero flag (EX ALU32 if ex_arithmetic, else latched ex_mem_zero_reg)
//      * sign                : active sign flag (EX ALU32 if ex_arithmetic, else latched ex_mem_sign_reg)
//      * mem_data_ram_en     : enable data memory access in MEM stage
//      * mem_store_bar_load  : 0 for store, 1 for load
//      * mem_load_store_type : access width (00: byte, 01: word, 10: vector)
//      * mem_wb_inst         : latched instruction word in WB stage
//      * stall_mem           : stall MEM stage and inject bubble into MEM/WB
//      * wb_result32_src     : WB scalar result select (0: EX/MEM result, 1: data RAM load)
//      * wb_result128_src    : WB vector result select (0: EX/MEM result, 1: data RAM load)

module processor_datapath (
    input wire clk,
    input wire rst,

    input wire pc_en,

    output wire [31:0] if_id_inst,
    output wire        redirect_taken,
    input  wire [ 2:0] id_rs_src,
    input  wire        id_decj,
    input  wire        id_branch,
    input  wire [ 1:0] id_br_type,
    input  wire [ 1:0] id_pc_src,

    input wire stall_if,
    input wire stall_id,
    input wire flush_if_id,

    input wire [1:0] wb_write_src,
    input wire [1:0] ex_incr_type,
    input wire       wb_incr_en,
    input wire       wb_write32_en,
    input wire       wb_write128_en,

    output reg [31:0] id_ex_inst,

    input wire       ex_mac,
    input wire [1:0] ex_alu32_src,
    input wire       ex_alu128_src,

    input wire [2:0] ex_rs_src,
    input wire [2:0] ex_rt_src,
    input wire [2:0] ex_rd_src,
    input wire [1:0] ex_vs_src,
    input wire [1:0] ex_vt_src,
    input wire [1:0] ex_vd_src,

    input  wire ex_load_stall,
    input  wire mul32_start,
    output wire mul32_busy,
    output wire mul32_done,

    input  wire mul128_start,
    output wire mul128_busy,
    output wire mul128_done,

    input wire [1:0] ex_func_class,
    input wire       ex_add_bar_sub,
    input wire [2:0] ex_logic_func,
    input wire       ex_shift_src,
    input wire [1:0] ex_shift_func,

    input wire ex_reduction,
    input wire ex_splat_src,

    input wire [1:0] ex_cmov_type,

    output reg  [31:0] ex_mem_inst,
    input  wire        stall_ex,
    input  wire [ 2:0] ex_mem_result32_src,
    input  wire        ex_mem_result128_src,
    input  wire        ex_arithmetic,
    output wire        zero,
    output wire        sign,

    input wire       mem_data_ram_en,
    input wire       mem_store_bar_load,
    input wire [1:0] mem_load_store_type,

    output reg  [31:0] mem_wb_inst,
    input  wire        stall_mem,
    input  wire        wb_result32_src,
    input  wire        wb_result128_src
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

  wire [ 31:0] rs_data;
  wire [ 31:0] rt_data;
  wire [ 31:0] rd_data;
  wire [127:0] vs_data;
  wire [127:0] vt_data;
  wire [127:0] vd_data;

  reg  [ 31:0] ex_mem_result32;
  reg  [ 31:0] ex_mem_incr;
  reg  [ 31:0] mem_wb_incr;
  reg  [ 31:0] wb_result32;
  reg  [ 31:0] id_rs;

  localparam [2:0] ID_NORMAL      = 3'b000;
  localparam [2:0] ID_EX_MEM      = 3'b001;
  localparam [2:0] ID_MEM_WB      = 3'b010;
  localparam [2:0] ID_EX_MEM_INCR = 3'b011;
  localparam [2:0] ID_MEM_WB_INCR = 3'b100;
  always @(*) begin
    case (id_rs_src)
      ID_NORMAL:      id_rs = rs_data;
      ID_EX_MEM:      id_rs = ex_mem_result32;
      ID_MEM_WB:      id_rs = wb_result32;
      ID_EX_MEM_INCR: id_rs = ex_mem_incr;
      ID_MEM_WB_INCR: id_rs = mem_wb_incr;
      default:        id_rs = 32'd0;
    endcase
  end

  wire [31:0] if_id_pc_plus_4;
  wire [15:0] id_imm = if_id_inst[15:0];
  wire [23:0] id_jta = if_id_inst[23:0];

  next_addr na (
      .curr_pc        (curr_pc),
      .if_id_pc_plus_4(if_id_pc_plus_4),
      .decj           (id_decj),
      .branch         (id_branch),
      .imm            (id_imm),
      .jta            (id_jta),
      .rs             (id_rs),
      .br_type        (id_br_type),
      .pc_src         (id_pc_src),
      .zero           (zero),
      .sign           (sign),
      .next_pc        (next_pc),
      .redirect_taken (redirect_taken)
  );

  instruction_memory inst_mem (
      .clk            (clk),
      .rst            (rst),
      .stall_if       (stall_if),
      .stall_id       (stall_id),
      .flush_if_id    (flush_if_id),
      .inst_addr      (curr_pc),
      .id_instruction (if_id_inst),
      .if_id_pc_plus_4(if_id_pc_plus_4)
  );

  wire [3:0] rs_addr = if_id_inst[23:20];
  wire [3:0] rt_addr = if_id_inst[19:16];
  wire [3:0] rd_addr = if_id_inst[15:12];

  reg  [3:0] wb_write_addr;

  wire [3:0] wb_rd_addr;
  wire [3:0] wb_rt_addr;
  wire [3:0] wb_rs_addr;
  localparam [1:0] WB_R_TYPE = 2'b00;
  localparam [1:0] WB_I_TYPE = 2'b01;
  localparam [1:0] WB_J_TYPE = 2'b10;
  always @(*) begin
    case (wb_write_src)
      WB_R_TYPE: wb_write_addr = wb_rd_addr;
      WB_I_TYPE: wb_write_addr = wb_rt_addr;
      WB_J_TYPE: wb_write_addr = 4'd15;
      default:   wb_write_addr = 4'd0;
    endcase
  end

  wire [3:0] incr_addr = wb_rs_addr;
  register_file16x32 rf32 (
      .clk       (clk),
      .rst       (rst),
      .rs_addr   (rs_addr),
      .rt_addr   (rt_addr),
      .rd_addr   (rd_addr),
      .write_addr(wb_write_addr),
      .write_en  (wb_write32_en),
      .write_data(wb_result32),
      .incr_data (mem_wb_incr),
      .incr_addr (incr_addr),
      .incr_en   (wb_incr_en),
      .rs_data   (rs_data),
      .rt_data   (rt_data),
      .rd_data   (rd_data)
  );

  wire [  1:0] vs_addr = rs_addr[1:0];
  wire [  1:0] vt_addr = rt_addr[1:0];
  wire [  1:0] vd_addr = rd_addr[1:0];

  reg  [127:0] wb_result128;
  register_file4x128 rf128 (
      .clk       (clk),
      .rst       (rst),
      .vs_addr   (vs_addr),
      .vt_addr   (vt_addr),
      .vd_addr   (vd_addr),
      .write_addr(wb_write_addr[1:0]),
      .write_en  (wb_write128_en),
      .write_data(wb_result128),
      .vs_data   (vs_data),
      .vt_data   (vt_data),
      .vd_data   (vd_data)
  );

  wire [31:0] if_id_ze_imm = {16'd0, if_id_imm};
  wire [31:0] if_id_se_imm;
  sign_extender se (
      .imm(if_id_imm),
      .result(if_id_se_imm)
  );

  reg [ 31:0] id_ex_pc_plus_4;
  reg [ 31:0] id_ex_ze_imm;
  reg [ 31:0] id_ex_imm;
  reg [ 31:0] id_ex_rs;
  reg [ 31:0] id_ex_rt;
  reg [ 31:0] id_ex_rd;
  reg [127:0] id_ex_vs;
  reg [127:0] id_ex_vt;
  reg [127:0] id_ex_vd;

  reg [ 31:0] ex_rs;
  reg [ 31:0] ex_rt;
  reg [ 31:0] ex_rd;
  reg [127:0] ex_vs;
  reg [127:0] ex_vt;
  reg [127:0] ex_vd;

  always @(posedge clk or posedge rst) begin
    if (rst || (!stall_ex && (stall_id))) begin
      id_ex_inst      <= NOP_INST;
      id_ex_pc_plus_4 <= 32'd0;
      id_ex_ze_imm    <= 32'd0;
      id_ex_imm       <= 32'd0;
      id_ex_rs        <= 32'd0;
      id_ex_rt        <= 32'd0;
      id_ex_rd        <= 32'd0;
      id_ex_vs        <= 128'd0;
      id_ex_vt        <= 128'd0;
      id_ex_vd        <= 128'd0;
    end else if (stall_ex) begin
      id_ex_inst      <= id_ex_inst;
      id_ex_pc_plus_4 <= id_ex_pc_plus_4;
      id_ex_ze_imm    <= id_ex_ze_imm;
      id_ex_imm       <= id_ex_imm;
      id_ex_rs        <= ex_rs;
      id_ex_rt        <= ex_rt;
      id_ex_rd        <= ex_rd;
      id_ex_vs        <= ex_vs;
      id_ex_vt        <= ex_vt;
      id_ex_vd        <= ex_vd;
    end else begin
      id_ex_inst      <= if_id_inst;
      id_ex_pc_plus_4 <= if_id_pc_plus_4;
      id_ex_ze_imm    <= if_id_ze_imm;
      id_ex_imm       <= if_id_se_imm;
      id_ex_rs        <= rs_data;
      id_ex_rt        <= rt_data;
      id_ex_rd        <= rd_data;
      id_ex_vs        <= vs_data;
      id_ex_vt        <= vt_data;
      id_ex_vd        <= vd_data;
    end
  end

  localparam [2:0] FWD_ID          = 3'b000;
  localparam [2:0] FWD_EX_MEM      = 3'b001;
  localparam [2:0] FWD_MEM_WB      = 3'b010;
  localparam [2:0] FWD_EX_MEM_INCR = 3'b011;
  localparam [2:0] FWD_MEM_WB_INCR = 3'b100;

  reg [127:0] ex_mem_result128;
  always @(*) begin
    case (ex_rs_src)
      FWD_ID:          ex_rs = id_ex_rs;
      FWD_EX_MEM:      ex_rs = ex_mem_result32;
      FWD_MEM_WB:      ex_rs = wb_result32;
      FWD_EX_MEM_INCR: ex_rs = ex_mem_incr;
      FWD_MEM_WB_INCR: ex_rs = mem_wb_incr;
      default:         ex_rs = 32'd0;
    endcase
    case (ex_rt_src)
      FWD_ID:          ex_rt = id_ex_rt;
      FWD_EX_MEM:      ex_rt = ex_mem_result32;
      FWD_MEM_WB:      ex_rt = wb_result32;
      FWD_EX_MEM_INCR: ex_rt = ex_mem_incr;
      FWD_MEM_WB_INCR: ex_rt = mem_wb_incr;
      default:         ex_rt = 32'd0;
    endcase
    case (ex_rd_src)
      FWD_ID:          ex_rd = id_ex_rd;
      FWD_EX_MEM:      ex_rd = ex_mem_result32;
      FWD_MEM_WB:      ex_rd = wb_result32;
      FWD_EX_MEM_INCR: ex_rd = ex_mem_incr;
      FWD_MEM_WB_INCR: ex_rd = mem_wb_incr;
      default:         ex_rd = 32'd0;
    endcase
    case (ex_vs_src)
      FWD_ID[1:0]:     ex_vs = id_ex_vs;
      FWD_EX_MEM[1:0]: ex_vs = ex_mem_result128;
      FWD_MEM_WB[1:0]: ex_vs = wb_result128;
      default:         ex_vs = 128'd0;
    endcase
    case (ex_vt_src)
      FWD_ID[1:0]:     ex_vt = id_ex_vt;
      FWD_EX_MEM[1:0]: ex_vt = ex_mem_result128;
      FWD_MEM_WB[1:0]: ex_vt = wb_result128;
      default:         ex_vt = 128'd0;
    endcase
    case (ex_vd_src)
      FWD_ID[1:0]:     ex_vd = id_ex_vd;
      FWD_EX_MEM[1:0]: ex_vd = ex_mem_result128;
      FWD_MEM_WB[1:0]: ex_vd = wb_result128;
      default:         ex_vd = 128'd0;
    endcase
  end

  reg mul32_computing;
  always @(posedge clk or posedge rst) begin
    if (rst) begin
      mul32_computing <= 1'b0;
    end else begin
      mul32_computing <= mul32_busy;
    end
  end

  wire [31:0] mul32_result;
  wire [31:0] mul32_hi_result;
  fast_booth_multiplier32 fbm32 (
      .clk         (clk),
      .rst         (rst),
      .start       (mul32_start & ~mul32_computing & ~ex_load_stall),
      .multiplicand(ex_rs),
      .multiplier  (ex_rt),
      .lo          (mul32_result),
      .hi          (mul32_hi_result),
      .busy        (mul32_busy),
      .done        (mul32_done)
  );

  reg mul128_computing;
  always @(posedge clk or posedge rst) begin
    if (rst) begin
      mul128_computing <= 1'b0;
    end else begin
      mul128_computing <= mul128_busy;
    end
  end
  wire [127:0] mul128_result;
  wire [127:0] mul128_hi_result;
  fast_booth_multiplier128 fbm128 (
      .clk         (clk),
      .rst         (rst),
      .start       (mul128_start & ~mul128_computing & ~ex_load_stall),
      .multiplicand(ex_vs),
      .multiplier  (ex_vt),
      .lo          (mul128_result),
      .hi          (mul128_hi_result),
      .busy        (mul128_busy),
      .done        (mul128_done)
  );

  reg [31:0] alu32_input1;
  reg [31:0] alu32_input2;

  always @(*) begin
    case (ex_mac)
      1'b0:    alu32_input1 = ex_rs;
      1'b1:    alu32_input1 = ex_rd;
      default: alu32_input1 = 32'd0;
    endcase
  end

  localparam [1:0] FROM_RT   = 2'b00;
  localparam [1:0] FROM_IMM  = 2'b01;
  localparam [1:0] FROM_MUL  = 2'b10;
  localparam [1:0] FROM_ZIMM = 2'b11;
  always @(*) begin
    case (ex_alu32_src)
      FROM_RT:   alu32_input2 = ex_rt;
      FROM_IMM:  alu32_input2 = id_ex_imm;
      FROM_MUL:  alu32_input2 = mul32_result;
      FROM_ZIMM: alu32_input2 = id_ex_ze_imm;
      default:   alu32_input2 = 32'd0;
    endcase
  end

  wire [ 4:0] id_ex_shamt = id_ex_inst[11:7];
  wire [31:0] alu32_result;
  wire        zero_flag;
  wire        sign_flag;
  alu32 a32 (
      .input1     (alu32_input1),
      .input2     (alu32_input2),
      .shamt      (id_ex_shamt),
      .func_class (ex_func_class),
      .add_bar_sub(ex_add_bar_sub),
      .logic_func (ex_logic_func),
      .shift_src  (ex_shift_src),
      .shift_func (ex_shift_func),
      .result     (alu32_result),
      .zero       (zero_flag),
      .sign       (sign_flag)
  );

  reg [127:0] alu128_input1;
  reg [127:0] alu128_input2;

  always @(*) begin
    case (ex_mac)
      1'b0:    alu128_input1 = ex_vs;
      1'b1:    alu128_input1 = ex_vd;
      default: alu128_input1 = 128'd0;
    endcase
  end

  localparam FROM_VT   = 1'b0;
  localparam FROM_MULV = 1'b1;
  always @(*) begin
    case (ex_alu128_src)
      FROM_VT:   alu128_input2 = ex_vt;
      FROM_MULV: alu128_input2 = mul128_result;
      default:   alu128_input2 = 128'd0;
    endcase
  end

  wire [127:0] alu128_result;
  wire [ 31:0] alu128_reduction_result;
  alu128 a128 (
      .func_class      (ex_func_class),
      .reduction       (ex_reduction),
      .logic_func      (ex_logic_func[1:0]),
      .add_bar_sub     (ex_add_bar_sub),
      .splat_src       (ex_splat_src),
      .rs_data         (ex_rs),
      .imm_data        (id_ex_imm),
      .shamt           (id_ex_shamt),
      .input1          (alu128_input1),
      .input2          (alu128_input2),
      .result          (alu128_result),
      .reduction_result(alu128_reduction_result)
  );

  reg [31:0] ex_incr_result;
  localparam [1:0] BYTE_INCR = 2'b00;
  localparam [1:0] WORD_INCR = 2'b01;
  localparam [1:0] VEC_INCR  = 2'b10;
  localparam [1:0] DECJ_DECR = 2'b11;
  always @(*) begin
    case (ex_incr_type)
      BYTE_INCR: ex_incr_result = ex_rs + 32'sd1;
      WORD_INCR: ex_incr_result = ex_rs + 32'sd4;
      VEC_INCR:  ex_incr_result = ex_rs + 32'sd16;
      DECJ_DECR: ex_incr_result = ex_rs + (-32'sd1);
      default:   ex_incr_result = 32'd0;
    endcase
  end

  reg cmov_cond;
  localparam [1:0] MOV_ZERO         = 2'b00;
  localparam [1:0] MOV_NON_ZERO     = 2'b01;
  localparam [1:0] MOV_GREATER      = 2'b10;
  localparam [1:0] MOV_LESSER_EQUAL = 2'b11;
  always @(*) begin
    case (ex_cmov_type)
      MOV_ZERO:         cmov_cond = zero;
      MOV_NON_ZERO:     cmov_cond = ~zero;
      MOV_GREATER:      cmov_cond = ~zero & ~sign;
      MOV_LESSER_EQUAL: cmov_cond = zero | sign;
      default:          cmov_cond = 1'b0;
    endcase
  end

  reg [ 31:0] ex_mem_data32;
  reg [127:0] ex_mem_data128;
  reg         ex_mem_zero_reg;
  reg         ex_mem_sign_reg;

  localparam [2:0] EX_MUL_RESULT32  = 3'b000;
  localparam [2:0] EX_ALU_RESULT32  = 3'b001;
  localparam [2:0] EX_CMOV_RESULT32 = 3'b010;
  localparam [2:0] EX_RED_RESULT32  = 3'b011;
  localparam [2:0] EX_PC_RESULT32   = 3'b100;
  localparam       EX_MUL_RESULT128 = 1'b0;
  localparam       EX_ALU_RESULT128 = 1'b1;
  always @(posedge clk or posedge rst) begin
    if (rst || stall_ex) begin
      ex_mem_inst      <= NOP_INST;
      ex_mem_result32  <= 32'd0;
      ex_mem_result128 <= 128'd0;
      ex_mem_data32    <= 32'd0;
      ex_mem_data128   <= 32'd0;
      ex_mem_incr      <= 32'd0;
      if (rst) begin
        ex_mem_zero_reg <= 1'b0;
        ex_mem_sign_reg <= 1'b0;
      end
    end else begin
      ex_mem_inst <= id_ex_inst;
      case (ex_mem_result32_src)
        EX_MUL_RESULT32:  ex_mem_result32 <= mul32_result;
        EX_ALU_RESULT32:  ex_mem_result32 <= alu32_result;
        EX_CMOV_RESULT32: ex_mem_result32 <= cmov_cond ? ex_rs : ex_rd;
        EX_RED_RESULT32:  ex_mem_result32 <= alu128_reduction_result;
        EX_PC_RESULT32:   ex_mem_result32 <= id_ex_pc_plus_4;
        default:          ex_mem_result32 <= 32'd0;
      endcase
      case (ex_mem_result128_src)
        EX_MUL_RESULT128: ex_mem_result128 <= mul128_result;
        EX_ALU_RESULT128: ex_mem_result128 <= alu128_result;
        default:          ex_mem_result128 <= 128'd0;
      endcase

      ex_mem_data32  <= ex_rt;
      ex_mem_data128 <= ex_vt;
      ex_mem_incr    <= ex_incr_result;
      if (!stall_ex && ex_arithmetic) begin
        ex_mem_zero_reg <= zero_flag;
        ex_mem_sign_reg <= sign_flag;
      end
    end
  end

  assign zero = ex_arithmetic ? zero_flag : ex_mem_zero_reg;
  assign sign = ex_arithmetic ? sign_flag : ex_mem_sign_reg;

  wire [ 31:0] mem_data32;
  wire [127:0] mem_data128;
  data_memory data_mem (
      .clk            (clk),
      .rst            (rst),
      .stall_mem      (stall_mem),
      .data_ram_en    (mem_data_ram_en),
      .store_bar_load (mem_store_bar_load),
      .load_store_type(mem_load_store_type),
      .data_addr      (ex_mem_result32),
      .scalar_input   (ex_mem_data32),
      .vector_input   (ex_mem_data128),
      .scalar_result  (mem_data32),
      .vector_result  (mem_data128)
  );

  localparam MEM_EX  = 1'b0;
  localparam MEM_RAM = 1'b1;
  reg [ 31:0] mem_wb_alu_result32;
  reg [127:0] mem_wb_alu_result128;
  always @(posedge clk or posedge rst) begin
    if (rst || stall_mem) begin
      mem_wb_inst          <= NOP_INST;
      mem_wb_alu_result32  <= 32'd0;
      mem_wb_alu_result128 <= 128'd0;
      mem_wb_incr          <= 32'd0;
    end else begin
      mem_wb_inst          <= ex_mem_inst;
      mem_wb_alu_result32  <= ex_mem_result32;
      mem_wb_alu_result128 <= ex_mem_result128;
      mem_wb_incr          <= ex_mem_incr;
    end
  end

  always @(*) begin
    case (wb_result32_src)
      MEM_EX:  wb_result32 = mem_wb_alu_result32;
      MEM_RAM: wb_result32 = mem_data32;
      default: wb_result32 = 32'd0;
    endcase
    case (wb_result128_src)
      MEM_EX:  wb_result128 = mem_wb_alu_result128;
      MEM_RAM: wb_result128 = mem_data128;
      default: wb_result128 = 128'd0;
    endcase
  end

  assign wb_rs_addr = mem_wb_inst[23:20];
  assign wb_rt_addr = mem_wb_inst[19:16];
  assign wb_rd_addr = mem_wb_inst[15:12];
endmodule
