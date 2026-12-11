// Combinational single-instruction decoder for the pipelined RISC / SIMD processor
// Decodes a 32-bit instruction word into stage-scoped datapath control signals,
// register read/write hazard metadata, and resolved destination register indices.
//
// @params:
//      * inst                 : 32-bit instruction word to decode
//      * is_halt              : 1 if instruction is halt
//      * id_decj              : 1 if instruction is decj
//      * id_branch            : 1 if instruction is a conditional branch (bz..bl)
//      * id_br_type           : branch condition code (00: Z, 01: ~Z, 10: ~Z&~N, 11: Z|N)
//      * id_pc_src            : next PC mux select (00: branch/seq, 01: JTA, 10: rs)
//      * ex_mac               : select rd/vd on ALU input1 port for MAC accumulation
//      * ex_incr_type         : post-increment/decrement step (00: +1, 01: +4, 10: +16, 11: -1)
//      * ex_alu32_src         : ALU32 input2 select (00: rt, 01: se_imm, 10: mul32, 11: ze_imm)
//      * ex_alu128_src        : ALU128 input2 select (0: vt, 1: mul128)
//      * mul32_start          : 1 if instruction uses 32-bit Booth multiplier
//      * mul128_start         : 1 if instruction uses 128-bit vector multiplier
//      * ex_func_class        : ALU32 / ALU128 operation class (00: lui/splat, 01: shift/valign, 10: add/sub, 11: logic)
//      * ex_add_bar_sub       : 0 for add, 1 for subtract
//      * ex_logic_func        : bitwise logic operation select
//      * ex_shift_src         : 0 for shamt field, 1 for rt[4:0]
//      * ex_shift_func        : shift operation select
//      * ex_reduction         : enable Stage-1 vector-to-scalar reduction in ALU128
//      * ex_splat_src         : 0 for imm_data, 1 for rs_data in ALU128 splat
//      * ex_cmov_type         : conditional move condition (00: Z, 01: ~Z, 10: ~Z&~N, 11: Z|N)
//      * ex_mem_result32_src  : EX/MEM scalar result select (00: mul32, 01: alu32, 10: cmov, 11: PC+4)
//      * ex_mem_result128_src : EX/MEM vector result select (0: mul128, 1: alu128)
//      * ex_arithmetic        : 1 if instruction updates zero/sign flags (add, sub, cmp, addi)
//      * mem_reduction        : select Stage-2 vector-to-scalar reduction result in MEM stage
//      * mem_data_ram_en      : enable data memory access
//      * mem_store_bar_load   : 0 for store, 1 for load
//      * mem_load_store_type  : access width (00: byte, 01: word, 10: vector)
//      * wb_write_src         : primary destination selector (00: rd, 01: rt, 10: r15)
//      * wb_incr_en           : 1 if instruction updates rs via auto-increment / decj port
//      * wb_write32_en        : 1 if instruction writes a 32-bit scalar register via primary port
//      * wb_write128_en       : 1 if instruction writes a 128-bit vector register
//      * wb_result32_src      : WB scalar result select (0: EX/MEM result, 1: data RAM load)
//      * wb_result128_src     : WB vector result select (0: EX/MEM result, 1: data RAM load)
//      * reads_rs             : 1 if instruction reads scalar register rs
//      * reads_rt             : 1 if instruction reads scalar register rt
//      * reads_rd             : 1 if instruction reads scalar register rd (mac, cmov*)
//      * reads_vs             : 1 if instruction reads vector register vs
//      * reads_vt             : 1 if instruction reads vector register vt
//      * reads_vd             : 1 if instruction reads vector register vd (macv)
//      * is_red_load32        : 1 if scalar result settles in MEM (scalar load or vector reduction)
//      * is_load128           : 1 if instruction is a vector load (lv, lvi)
//      * is_mul32             : 1 if instruction is a scalar multiply (mul, mac)
//      * is_mul128            : 1 if instruction is a vector multiply (mulv, macv)
//      * is_ctrl_rs           : 1 if ID-stage control flow reads scalar rs (jr, decj)
//      * dest32               : primary 32-bit destination register index (rd, rt, or r15)
//      * dest128              : 128-bit destination register index (vd or vt)
//      * incr_dest32          : auto-increment / decj 32-bit destination index (always rs)

module inst_decoder (
    input  wire [31:0] inst,
    output wire        is_halt,

    output reg       id_decj,
    output reg       id_branch,
    output reg [1:0] id_br_type,
    output reg [1:0] id_pc_src,

    output reg       ex_mac,
    output reg [1:0] ex_incr_type,
    output reg [1:0] ex_alu32_src,
    output reg       ex_alu128_src,
    output reg       mul32_start,
    output reg       mul128_start,
    output reg [1:0] ex_func_class,
    output reg       ex_add_bar_sub,
    output reg [2:0] ex_logic_func,
    output reg       ex_shift_src,
    output reg [1:0] ex_shift_func,
    output reg       ex_reduction,
    output reg       ex_splat_src,
    output reg [1:0] ex_cmov_type,
    output reg [1:0] ex_mem_result32_src,
    output reg       ex_mem_result128_src,
    output reg       ex_arithmetic,

    output reg       mem_reduction,
    output reg       mem_data_ram_en,
    output reg       mem_store_bar_load,
    output reg [1:0] mem_load_store_type,

    output reg [1:0] wb_write_src,
    output reg       wb_incr_en,
    output reg       wb_write32_en,
    output reg       wb_write128_en,
    output reg       wb_result32_src,
    output reg       wb_result128_src,

    output reg reads_rs,
    output reg reads_rt,
    output reg reads_rd,
    output reg reads_vs,
    output reg reads_vt,
    output reg reads_vd,
    output reg is_red_load32,
    output reg is_load128,
    output reg is_mul32,
    output reg is_mul128,
    output reg is_ctrl_rs,

    output reg  [3:0] dest32,
    output reg  [1:0] dest128,
    output wire [3:0] incr_dest32
);
  localparam [1:0] FMT_R            = 2'b00;
  localparam [1:0] FMT_I            = 2'b01;
  localparam [1:0] FMT_J            = 2'b10;
  localparam [1:0] FMT_S            = 2'b11;

  localparam [2:0] R_GRP_MUL        = 3'b000;
  localparam [2:0] R_GRP_VEC        = 3'b001;
  localparam [2:0] R_GRP_ALU        = 3'b010;
  localparam [2:0] R_GRP_DATA       = 3'b011;
  localparam [2:0] R_GRP_JR         = 3'b100;
  localparam [2:0] R_GRP_RED        = 3'b101;
  localparam [2:0] R_GRP_CMOV       = 3'b110;

  localparam [1:0] I_GRP_VEC        = 2'b01;
  localparam [1:0] I_GRP_ALU        = 2'b10;
  localparam [1:0] I_GRP_DATA       = 2'b11;

  localparam [7:0] OP_SPLAT         = 8'b00001100;
  localparam [7:0] OP_JR            = 8'b00100010;
  localparam [7:0] OP_SPLATI        = 8'b01010000;
  localparam [7:0] OP_LUI           = 8'b01100000;
  localparam [7:0] OP_ADDI          = 8'b01100010;
  localparam [7:0] OP_DECJ          = 8'b01101110;

  localparam [2:0] LOGIC_NOT        = 3'b100;

  localparam [1:0] CHOOSE_IMM       = 2'b00;
  localparam [1:0] CHOOSE_JTA       = 2'b01;
  localparam [1:0] CHOOSE_RS        = 2'b10;

  localparam [1:0] FROM_RT          = 2'b00;
  localparam [1:0] FROM_IMM         = 2'b01;
  localparam [1:0] FROM_MUL         = 2'b10;
  localparam [1:0] FROM_ZIMM        = 2'b11;

  localparam       FROM_VT          = 1'b0;
  localparam       FROM_MULV        = 1'b1;

  localparam [1:0] FC_LUI_SPLAT     = 2'b00;
  localparam [1:0] FC_SHIFT_ALIGN   = 2'b01;
  localparam [1:0] FC_ADD_SUB       = 2'b10;
  localparam [1:0] FC_LOGIC         = 2'b11;

  localparam [1:0] LS_VEC           = 2'b10;
  localparam [1:0] INCR_DECJ        = 2'b11;

  localparam [1:0] EX_MUL_RESULT32  = 2'b00;
  localparam [1:0] EX_ALU_RESULT32  = 2'b01;
  localparam [1:0] EX_CMOV_RESULT32 = 2'b10;
  localparam [1:0] EX_PC_RESULT32   = 2'b11;

  localparam       EX_MUL_RESULT128 = 1'b0;
  localparam       EX_ALU_RESULT128 = 1'b1;

  localparam       MEM_EX           = 1'b0;
  localparam       MEM_RAM          = 1'b1;

  localparam [1:0] WB_R_TYPE        = 2'b00;
  localparam [1:0] WB_I_TYPE        = 2'b01;
  localparam [1:0] WB_J_TYPE        = 2'b10;

  wire [7:0] opcode = inst[31:24];
  wire [6:0] funct = inst[6:0];

  wire [3:0] rs_addr = inst[23:20];
  wire [3:0] rt_addr = inst[19:16];
  wire [3:0] rd_addr = inst[15:12];

  wire [1:0] vs_addr = rs_addr[1:0];
  wire [1:0] vt_addr = rt_addr[1:0];
  wire [1:0] vd_addr = rd_addr[1:0];

  wire [1:0] format = opcode[7:6];
  wire [2:0] r_grp = opcode[5:3];
  wire [1:0] i_grp = opcode[5:4];
  wire [1:0] op_low = opcode[1:0];

  wire       f_sub = funct[6];
  wire [2:0] f_logic = funct[5:3];
  wire       f_shift_src = funct[2];
  wire [1:0] f_shift_func = funct[1:0];

  wire       is_r = format == FMT_R;
  wire       is_i = format == FMT_I;
  wire       is_j = format == FMT_J;
  wire       is_s = format == FMT_S;

  wire       is_r_mul = is_r && (r_grp == R_GRP_MUL);
  wire       is_r_mac = is_r_mul && opcode[0];
  wire       is_r_splat = opcode == OP_SPLAT;
  wire       is_r_vec_alu = is_r && (r_grp == R_GRP_VEC) && !opcode[2];
  wire       is_r_alu = is_r && (r_grp == R_GRP_ALU);
  wire       is_r_alu_wr = is_r_alu && opcode[2];
  wire       is_r_cmp = is_r_alu && !opcode[2];
  wire       is_r_shift_imm = is_r_alu && (op_low == FC_SHIFT_ALIGN) && !f_shift_src;
  wire       is_r_not = is_r_alu && (op_low == FC_LOGIC) && (f_logic == LOGIC_NOT);
  wire       is_r_jr = opcode == OP_JR;
  wire       is_r_red = is_r && (r_grp == R_GRP_RED);
  wire       is_r_cmov = is_r && (r_grp == R_GRP_CMOV);

  wire       is_i_splati = opcode == OP_SPLATI;
  wire       is_i_decj = opcode == OP_DECJ;
  wire       is_i_lui = opcode == OP_LUI;
  wire       is_i_addi = opcode == OP_ADDI;
  wire       is_i_logic = is_i && (i_grp == I_GRP_ALU) && (op_low == FC_LOGIC);
  wire       is_i_mem = is_i && (i_grp == I_GRP_DATA);

  wire       mem_is_incr = opcode[3];
  wire       mem_is_load = opcode[2];
  wire       mem_is_vec = op_low == LS_VEC;

  wire       is_j_branch = is_j && opcode[5];
  wire       is_j_jump = is_j && !opcode[5];
  wire       is_j_jal = is_j_jump && opcode[4];

  assign is_halt = is_s && opcode[5];
  assign incr_dest32 = rs_addr;

  always @(*) begin
    id_decj              = 1'b0;
    id_branch            = 1'b0;
    id_br_type           = 2'b00;
    id_pc_src            = CHOOSE_IMM;

    ex_mac               = 1'b0;
    ex_incr_type         = 2'b00;
    ex_alu32_src         = 2'b00;
    ex_alu128_src        = 1'b0;
    mul32_start          = 1'b0;
    mul128_start         = 1'b0;
    ex_func_class        = 2'b00;
    ex_add_bar_sub       = 1'b0;
    ex_logic_func        = 3'b000;
    ex_shift_src         = 1'b0;
    ex_shift_func        = 2'b00;
    ex_reduction         = 1'b0;
    ex_splat_src         = 1'b0;
    ex_cmov_type         = 2'b00;
    ex_mem_result32_src  = 2'b00;
    ex_mem_result128_src = 1'b0;
    ex_arithmetic        = 1'b0;

    mem_reduction        = 1'b0;
    mem_data_ram_en      = 1'b0;
    mem_store_bar_load   = 1'b0;
    mem_load_store_type  = 2'b00;

    wb_write_src         = 2'b00;
    wb_incr_en           = 1'b0;
    wb_write32_en        = 1'b0;
    wb_write128_en       = 1'b0;
    wb_result32_src      = 1'b0;
    wb_result128_src     = 1'b0;

    reads_rs             = 1'b0;
    reads_rt             = 1'b0;
    reads_rd             = 1'b0;
    reads_vs             = 1'b0;
    reads_vt             = 1'b0;
    reads_vd             = 1'b0;
    is_red_load32        = 1'b0;
    is_load128           = 1'b0;
    is_mul32             = 1'b0;
    is_mul128            = 1'b0;
    is_ctrl_rs           = 1'b0;

    if (is_r) begin
      dest32  = rd_addr;
      dest128 = vd_addr;
    end else if (is_i) begin
      dest32  = rt_addr;
      dest128 = vt_addr;
    end else if (is_j) begin
      dest32  = 4'd15;
      dest128 = 2'd0;
    end else begin
      dest32  = 4'd0;
      dest128 = 2'd0;
    end

    if (is_r_mul) begin
      ex_mac        = is_r_mac;
      ex_func_class = FC_ADD_SUB;
      wb_write_src  = WB_R_TYPE;
      if (opcode[2]) begin  // vector_bar_scalar
        is_mul32            = 1'b1;
        mul32_start         = 1'b1;
        ex_alu32_src        = FROM_MUL;
        ex_mem_result32_src = is_r_mac ? EX_ALU_RESULT32 : EX_MUL_RESULT32;
        wb_write32_en       = 1'b1;
        reads_rs            = 1'b1;
        reads_rt            = 1'b1;
        reads_rd            = is_r_mac;
      end else begin
        is_mul128            = 1'b1;
        mul128_start         = 1'b1;
        ex_alu128_src        = FROM_MULV;
        ex_mem_result128_src = is_r_mac ? EX_ALU_RESULT128 : EX_MUL_RESULT128;
        wb_write128_en       = 1'b1;
        reads_vs             = 1'b1;
        reads_vt             = 1'b1;
        reads_vd             = is_r_mac;
      end
    end else if (is_r_splat) begin
      ex_func_class        = FC_LUI_SPLAT;
      ex_splat_src         = 1'b1;
      ex_mem_result128_src = EX_ALU_RESULT128;
      wb_result128_src     = MEM_EX;
      wb_write_src         = WB_R_TYPE;
      wb_write128_en       = 1'b1;
      reads_rs             = 1'b1;
    end else if (is_r_vec_alu) begin
      ex_alu128_src        = FROM_VT;
      ex_func_class        = op_low;
      ex_add_bar_sub       = f_sub;
      ex_logic_func        = f_logic;
      ex_mem_result128_src = EX_ALU_RESULT128;
      wb_result128_src     = MEM_EX;
      wb_write_src         = WB_R_TYPE;
      wb_write128_en       = 1'b1;
      reads_vs             = 1'b1;
      reads_vt             = 1'b1;
    end else if (is_r_alu) begin
      ex_alu32_src        = FROM_RT;
      ex_func_class       = op_low;
      ex_add_bar_sub      = f_sub;
      ex_logic_func       = f_logic;
      ex_shift_src        = f_shift_src;
      ex_shift_func       = f_shift_func;
      ex_arithmetic       = (op_low == FC_ADD_SUB);
      ex_mem_result32_src = EX_ALU_RESULT32;
      wb_result32_src     = MEM_EX;
      wb_write_src        = WB_R_TYPE;
      wb_write32_en       = is_r_alu_wr;
      reads_rs            = 1'b1;
      reads_rt            = !(is_r_shift_imm || is_r_not);
    end else if (is_r_jr) begin
      id_pc_src  = CHOOSE_RS;
      reads_rs   = 1'b1;
      is_ctrl_rs = 1'b1;
    end else if (is_r_red) begin
      ex_func_class   = op_low;
      ex_add_bar_sub  = f_sub;
      ex_logic_func   = f_logic;
      ex_reduction    = 1'b1;
      mem_reduction   = 1'b1;
      wb_result32_src = MEM_EX;
      wb_write_src    = WB_R_TYPE;
      wb_write32_en   = 1'b1;
      is_red_load32   = 1'b1;
      reads_vs        = 1'b1;
    end else if (is_r_cmov) begin
      ex_cmov_type        = op_low;
      ex_mem_result32_src = EX_CMOV_RESULT32;
      wb_result32_src     = MEM_EX;
      wb_write_src        = WB_R_TYPE;
      wb_write32_en       = 1'b1;
      reads_rs            = 1'b1;
      reads_rd            = 1'b1;
    end else if (is_i_splati) begin
      ex_func_class        = FC_LUI_SPLAT;
      ex_splat_src         = 1'b0;
      ex_mem_result128_src = EX_ALU_RESULT128;
      wb_result128_src     = MEM_EX;
      wb_write_src         = WB_I_TYPE;
      wb_write128_en       = 1'b1;
    end else if (is_i_decj) begin
      id_decj      = 1'b1;
      ex_incr_type = INCR_DECJ;
      wb_incr_en   = 1'b1;
      reads_rs     = 1'b1;
      is_ctrl_rs   = 1'b1;
    end else if (is_i_lui) begin
      ex_alu32_src        = FROM_IMM;
      ex_func_class       = FC_LUI_SPLAT;
      ex_mem_result32_src = EX_ALU_RESULT32;
      wb_result32_src     = MEM_EX;
      wb_write_src        = WB_I_TYPE;
      wb_write32_en       = 1'b1;
    end else if (is_i_addi) begin
      ex_alu32_src        = FROM_IMM;
      ex_func_class       = FC_ADD_SUB;
      ex_arithmetic       = 1'b1;
      ex_add_bar_sub      = 1'b0;
      ex_mem_result32_src = EX_ALU_RESULT32;
      wb_result32_src     = MEM_EX;
      wb_write_src        = WB_I_TYPE;
      wb_write32_en       = 1'b1;
      reads_rs            = 1'b1;
    end else if (is_i_logic) begin
      ex_alu32_src        = FROM_ZIMM;
      ex_func_class       = FC_LOGIC;
      ex_logic_func       = {1'b0, opcode[3:2]};
      ex_mem_result32_src = EX_ALU_RESULT32;
      wb_result32_src     = MEM_EX;
      wb_write_src        = WB_I_TYPE;
      wb_write32_en       = 1'b1;
      reads_rs            = 1'b1;
    end else if (is_i_mem) begin
      ex_alu32_src        = FROM_IMM;
      ex_func_class       = FC_ADD_SUB;
      ex_add_bar_sub      = 1'b0;
      ex_incr_type        = op_low;
      ex_mem_result32_src = EX_ALU_RESULT32;
      mem_data_ram_en     = 1'b1;
      mem_store_bar_load  = mem_is_load;
      mem_load_store_type = op_low;
      wb_write_src        = WB_I_TYPE;
      wb_incr_en          = mem_is_incr;
      wb_write32_en       = mem_is_load && !mem_is_vec;
      wb_write128_en      = mem_is_load && mem_is_vec;
      wb_result32_src     = mem_is_load && !mem_is_vec;
      wb_result128_src    = mem_is_load && mem_is_vec;
      reads_rs            = 1'b1;
      reads_rt            = !mem_is_load && !mem_is_vec;
      reads_vt            = !mem_is_load && mem_is_vec;
      is_red_load32       = mem_is_load && !mem_is_vec;
      is_load128          = mem_is_load && mem_is_vec;
    end else if (is_j_branch) begin
      id_branch  = 1'b1;
      id_br_type = opcode[3:2];
    end else if (is_j_jump) begin
      id_pc_src           = CHOOSE_JTA;
      ex_mem_result32_src = EX_PC_RESULT32;
      wb_write_src        = WB_J_TYPE;
      wb_write32_en       = is_j_jal;
    end
  end
endmodule
