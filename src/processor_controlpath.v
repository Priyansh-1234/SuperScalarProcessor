// Combinational per-stage control path for the pipelined RISC / SIMD processor
// Instantiates four inst_decoder modules (ID, EX, MEM, WB) so each pipeline stage
// decodes its own instruction word independently, exporting stage-aligned datapath
// controls and cross-stage hazard metadata (valid enables, flags, and destinations).
//
// @params:
//      * if_id_inst           : instruction word in ID stage
//      * id_ex_inst           : instruction word in EX stage
//      * ex_mem_inst          : instruction word in MEM stage
//      * mem_wb_inst          : instruction word in WB stage
//      * id_decj              : 1 if ID instruction is decj
//      * id_branch            : 1 if ID instruction is a conditional branch (bz..bl)
//      * id_br_type           : ID branch condition code (00: Z, 01: ~Z, 10: ~Z&~N, 11: Z|N)
//      * id_pc_src            : ID next PC mux select (00: branch/seq, 01: JTA, 10: rs)
//      * id_reads_rs          : 1 if ID instruction reads scalar rs
//      * id_reads_rt          : 1 if ID instruction reads scalar rt
//      * id_reads_rd          : 1 if ID instruction reads scalar rd (mac, cmov*)
//      * id_reads_vs          : 1 if ID instruction reads vector vs
//      * id_reads_vt          : 1 if ID instruction reads vector vt
//      * id_reads_vd          : 1 if ID instruction reads vector vd (macv)
//      * id_is_ctrl_rs        : 1 if ID control flow reads scalar rs (jr, decj)
//      * id_is_halt           : 1 if ID instruction is halt
//      * id_dest32            : ID primary 32-bit destination index
//      * id_dest128           : ID 128-bit destination index
//      * id_incr_dest32       : ID auto-increment / decj destination index (rs)
//      * ex_mac               : EX MAC accumulator select (rd/vd on ALU input1)
//      * ex_incr_type         : EX post-increment/decrement step (00: +1, 01: +4, 10: +16, 11: -1)
//      * ex_alu32_src         : EX ALU32 input2 select (00: rt, 01: se_imm, 10: mul32, 11: ze_imm)
//      * ex_alu128_src        : EX ALU128 input2 select (0: vt, 1: mul128)
//      * mul32_start          : 1 if EX instruction triggers 32-bit Booth multiplier
//      * mul128_start         : 1 if EX instruction triggers 128-bit vector multiplier
//      * ex_func_class        : EX ALU32 / ALU128 function class (00: lui/splat, 01: shift/valign, 10: add/sub, 11: logic)
//      * ex_add_bar_sub       : EX add (0) / subtract (1) select
//      * ex_logic_func        : EX bitwise logic operation select
//      * ex_shift_src         : EX shift amount source (0: shamt, 1: rt[4:0])
//      * ex_shift_func        : EX shift operation select
//      * ex_reduction         : EX vector-to-scalar reduction enable
//      * ex_splat_src         : EX splat source (0: imm_data, 1: rs_data)
//      * ex_cmov_type         : EX conditional move condition (00: Z, 01: ~Z, 10: ~Z&~N, 11: Z|N)
//      * ex_mem_result32_src  : EX/MEM scalar result select (000: mul32, 001: alu32, 010: cmov, 011: reduction, 100: PC+4)
//      * ex_mem_result128_src : EX/MEM vector result select (0: mul128, 1: alu128)
//      * ex_arithmetic        : 1 if EX instruction updates zero/sign flags
//      * ex_is_load32         : 1 if EX instruction is a scalar load
//      * ex_is_load128        : 1 if EX instruction is a vector load
//      * ex_is_mul32          : 1 if EX instruction is a scalar multiply (mul, mac)
//      * ex_is_mul128         : 1 if EX instruction is a vector multiply (mulv, macv)
//      * ex_writes32          : 1 if EX instruction writes a 32-bit register via primary port
//      * ex_writes128         : 1 if EX instruction writes a 128-bit vector register
//      * ex_incr_en           : 1 if EX instruction updates rs via incr port
//      * ex_is_halt           : 1 if EX instruction is halt
//      * ex_dest32            : EX primary 32-bit destination index
//      * ex_dest128           : EX 128-bit destination index
//      * ex_incr_dest32       : EX auto-increment / decj destination index (rs)
//      * mem_data_ram_en      : MEM data RAM enable
//      * mem_store_bar_load   : MEM access type (0: store, 1: load)
//      * mem_load_store_type  : MEM access width (00: byte, 01: word, 10: vector)
//      * mem_writes32         : 1 if MEM instruction writes a 32-bit register via primary port
//      * mem_writes128        : 1 if MEM instruction writes a 128-bit vector register
//      * mem_incr_en          : 1 if MEM instruction updates rs via incr port
//      * mem_is_load32        : 1 if MEM instruction is a scalar load
//      * mem_is_load128       : 1 if MEM instruction is a vector load
//      * mem_is_halt          : 1 if MEM instruction is halt
//      * mem_dest32           : MEM primary 32-bit destination index
//      * mem_dest128          : MEM 128-bit destination index
//      * mem_incr_dest32      : MEM auto-increment / decj destination index (rs)
//      * wb_write_src         : WB primary destination selector (00: rd, 01: rt, 10: r15)
//      * wb_incr_en           : WB auto-increment / decj write enable
//      * wb_write32_en        : WB primary 32-bit register write enable
//      * wb_write128_en       : WB 128-bit vector register write enable
//      * wb_result32_src      : WB scalar result select (0: EX/MEM result, 1: data RAM load)
//      * wb_result128_src     : WB vector result select (0: EX/MEM result, 1: data RAM load)
//      * wb_is_halt           : 1 if WB instruction is halt
//      * wb_dest32            : WB primary 32-bit destination index
//      * wb_dest128           : WB 128-bit destination index
//      * wb_incr_dest32       : WB auto-increment / decj destination index (rs)

module processor_controlpath (
    input wire [31:0] if_id_inst,
    input wire [31:0] id_ex_inst,
    input wire [31:0] ex_mem_inst,
    input wire [31:0] mem_wb_inst,

    output wire       id_decj,
    output wire       id_branch,
    output wire [1:0] id_br_type,
    output wire [1:0] id_pc_src,
    output wire       id_reads_rs,
    output wire       id_reads_rt,
    output wire       id_reads_rd,
    output wire       id_reads_vs,
    output wire       id_reads_vt,
    output wire       id_reads_vd,
    output wire       id_is_ctrl_rs,
    output wire       id_is_halt,
    output wire [3:0] id_dest32,
    output wire [1:0] id_dest128,
    output wire [3:0] id_incr_dest32,

    output wire       ex_mac,
    output wire [1:0] ex_incr_type,
    output wire [1:0] ex_alu32_src,
    output wire       ex_alu128_src,
    output wire       mul32_start,
    output wire       mul128_start,
    output wire [1:0] ex_func_class,
    output wire       ex_add_bar_sub,
    output wire [2:0] ex_logic_func,
    output wire       ex_shift_src,
    output wire [1:0] ex_shift_func,
    output wire       ex_reduction,
    output wire       ex_splat_src,
    output wire [1:0] ex_cmov_type,
    output wire [2:0] ex_mem_result32_src,
    output wire       ex_mem_result128_src,
    output wire       ex_arithmetic,
    output wire       ex_is_load32,
    output wire       ex_is_load128,
    output wire       ex_is_mul32,
    output wire       ex_is_mul128,
    output wire       ex_writes32,
    output wire       ex_writes128,
    output wire       ex_incr_en,
    output wire       ex_is_halt,
    output wire [3:0] ex_dest32,
    output wire [1:0] ex_dest128,
    output wire [3:0] ex_incr_dest32,


    output wire       mem_data_ram_en,
    output wire       mem_store_bar_load,
    output wire [1:0] mem_load_store_type,
    output wire       mem_writes32,
    output wire       mem_writes128,
    output wire       mem_incr_en,
    output wire       mem_is_load32,
    output wire       mem_is_load128,
    output wire       mem_is_halt,
    output wire [3:0] mem_dest32,
    output wire [1:0] mem_dest128,
    output wire [3:0] mem_incr_dest32,

    output wire [1:0] wb_write_src,
    output wire       wb_incr_en,
    output wire       wb_write32_en,
    output wire       wb_write128_en,
    output wire       wb_result32_src,
    output wire       wb_result128_src,
    output wire       wb_is_halt,
    output wire [3:0] wb_dest32,
    output wire [1:0] wb_dest128,
    output wire [3:0] wb_incr_dest32
);
  wire       id_id_decj;
  wire       id_id_branch;
  wire [1:0] id_id_br_type;
  wire [1:0] id_id_pc_src;
  wire       id_ex_mac;
  wire [1:0] id_ex_incr_type;
  wire [1:0] id_ex_alu32_src;
  wire       id_ex_alu128_src;
  wire       id_mul32_start;
  wire       id_mul128_start;
  wire [1:0] id_ex_func_class;
  wire       id_ex_add_bar_sub;
  wire [2:0] id_ex_logic_func;
  wire       id_ex_shift_src;
  wire [1:0] id_ex_shift_func;
  wire       id_ex_reduction;
  wire       id_ex_splat_src;
  wire [1:0] id_ex_cmov_type;
  wire [2:0] id_ex_mem_result32_src;
  wire       id_ex_mem_result128_src;
  wire       id_ex_arithmetic;
  wire       id_mem_data_ram_en;
  wire       id_mem_store_bar_load;
  wire [1:0] id_mem_load_store_type;
  wire [1:0] id_wb_write_src;
  wire       id_wb_incr_en;
  wire       id_wb_write32_en;
  wire       id_wb_write128_en;
  wire       id_wb_result32_src;
  wire       id_wb_result128_src;
  wire       id_is_load32;
  wire       id_is_load128;
  wire       id_is_mul32;
  wire       id_is_mul128;
  inst_decoder id_decoder (
      .inst                (if_id_inst),
      .is_halt             (id_is_halt),
      .id_decj             (id_id_decj),
      .id_branch           (id_id_branch),
      .id_br_type          (id_id_br_type),
      .id_pc_src           (id_id_pc_src),
      .ex_mac              (id_ex_mac),
      .ex_incr_type        (id_ex_incr_type),
      .ex_alu32_src        (id_ex_alu32_src),
      .ex_alu128_src       (id_ex_alu128_src),
      .mul32_start         (id_mul32_start),
      .mul128_start        (id_mul128_start),
      .ex_func_class       (id_ex_func_class),
      .ex_add_bar_sub      (id_ex_add_bar_sub),
      .ex_logic_func       (id_ex_logic_func),
      .ex_shift_src        (id_ex_shift_src),
      .ex_shift_func       (id_ex_shift_func),
      .ex_reduction        (id_ex_reduction),
      .ex_splat_src        (id_ex_splat_src),
      .ex_cmov_type        (id_ex_cmov_type),
      .ex_mem_result32_src (id_ex_mem_result32_src),
      .ex_mem_result128_src(id_ex_mem_result128_src),
      .ex_arithmetic       (id_ex_arithmetic),
      .mem_data_ram_en     (id_mem_data_ram_en),
      .mem_store_bar_load  (id_mem_store_bar_load),
      .mem_load_store_type (id_mem_load_store_type),
      .wb_write_src        (id_wb_write_src),
      .wb_incr_en          (id_wb_incr_en),
      .wb_write32_en       (id_wb_write32_en),
      .wb_write128_en      (id_wb_write128_en),
      .wb_result32_src     (id_wb_result32_src),
      .wb_result128_src    (id_wb_result128_src),
      .reads_rs            (id_reads_rs),
      .reads_rt            (id_reads_rt),
      .reads_rd            (id_reads_rd),
      .reads_vs            (id_reads_vs),
      .reads_vt            (id_reads_vt),
      .reads_vd            (id_reads_vd),
      .is_load32           (id_is_load32),
      .is_load128          (id_is_load128),
      .is_mul32            (id_is_mul32),
      .is_mul128           (id_is_mul128),
      .is_ctrl_rs          (id_is_ctrl_rs),
      .dest32              (id_dest32),
      .dest128             (id_dest128),
      .incr_dest32         (id_incr_dest32)
  );

  wire       ex_id_decj;
  wire       ex_id_branch;
  wire [1:0] ex_id_br_type;
  wire [1:0] ex_id_pc_src;
  wire       ex_ex_mac;
  wire [1:0] ex_ex_incr_type;
  wire [1:0] ex_ex_alu32_src;
  wire       ex_ex_alu128_src;
  wire       ex_mul32_start;
  wire       ex_mul128_start;
  wire [1:0] ex_ex_func_class;
  wire       ex_ex_add_bar_sub;
  wire [2:0] ex_ex_logic_func;
  wire       ex_ex_shift_src;
  wire [1:0] ex_ex_shift_func;
  wire       ex_ex_reduction;
  wire       ex_ex_splat_src;
  wire [1:0] ex_ex_cmov_type;
  wire [2:0] ex_ex_mem_result32_src;
  wire       ex_ex_mem_result128_src;
  wire       ex_ex_arithmetic;


  wire       ex_mem_data_ram_en;
  wire       ex_mem_store_bar_load;
  wire [1:0] ex_mem_load_store_type;

  wire [1:0] ex_wb_write_src;
  wire       ex_wb_result32_src;
  wire       ex_wb_result128_src;
  wire       ex_reads_rs;
  wire       ex_reads_rt;
  wire       ex_reads_rd;
  wire       ex_reads_vs;
  wire       ex_reads_vt;
  wire       ex_reads_vd;
  wire       ex_is_ctrl_rs;
  inst_decoder ex_decoder (
      .inst                (id_ex_inst),
      .is_halt             (ex_is_halt),
      .id_decj             (ex_id_decj),
      .id_branch           (ex_id_branch),
      .id_br_type          (ex_id_br_type),
      .id_pc_src           (ex_id_pc_src),
      .ex_mac              (ex_ex_mac),
      .ex_incr_type        (ex_ex_incr_type),
      .ex_alu32_src        (ex_ex_alu32_src),
      .ex_alu128_src       (ex_ex_alu128_src),
      .mul32_start         (ex_mul32_start),
      .mul128_start        (ex_mul128_start),
      .ex_func_class       (ex_ex_func_class),
      .ex_add_bar_sub      (ex_ex_add_bar_sub),
      .ex_logic_func       (ex_ex_logic_func),
      .ex_shift_src        (ex_ex_shift_src),
      .ex_shift_func       (ex_ex_shift_func),
      .ex_reduction        (ex_ex_reduction),
      .ex_splat_src        (ex_ex_splat_src),
      .ex_cmov_type        (ex_ex_cmov_type),
      .ex_mem_result32_src (ex_ex_mem_result32_src),
      .ex_mem_result128_src(ex_ex_mem_result128_src),
      .ex_arithmetic       (ex_ex_arithmetic),
      .mem_data_ram_en     (ex_mem_data_ram_en),
      .mem_store_bar_load  (ex_mem_store_bar_load),
      .mem_load_store_type (ex_mem_load_store_type),
      .wb_write_src        (ex_wb_write_src),
      .wb_incr_en          (ex_incr_en),
      .wb_write32_en       (ex_writes32),
      .wb_write128_en      (ex_writes128),
      .wb_result32_src     (ex_wb_result32_src),
      .wb_result128_src    (ex_wb_result128_src),
      .reads_rs            (ex_reads_rs),
      .reads_rt            (ex_reads_rt),
      .reads_rd            (ex_reads_rd),
      .reads_vs            (ex_reads_vs),
      .reads_vt            (ex_reads_vt),
      .reads_vd            (ex_reads_vd),
      .is_load32           (ex_is_load32),
      .is_load128          (ex_is_load128),
      .is_mul32            (ex_is_mul32),
      .is_mul128           (ex_is_mul128),
      .is_ctrl_rs          (ex_is_ctrl_rs),
      .dest32              (ex_dest32),
      .dest128             (ex_dest128),
      .incr_dest32         (ex_incr_dest32)
  );

  wire       mem_id_decj;
  wire       mem_id_branch;
  wire [1:0] mem_id_br_type;
  wire [1:0] mem_id_pc_src;
  wire       mem_ex_mac;
  wire [1:0] mem_ex_incr_type;
  wire [1:0] mem_ex_alu32_src;
  wire       mem_ex_alu128_src;
  wire       mem_mul32_start;
  wire       mem_mul128_start;
  wire [1:0] mem_ex_func_class;
  wire       mem_ex_add_bar_sub;
  wire [2:0] mem_ex_logic_func;
  wire       mem_ex_shift_src;
  wire [1:0] mem_ex_shift_func;
  wire       mem_ex_reduction;
  wire       mem_ex_splat_src;
  wire [1:0] mem_ex_cmov_type;
  wire [2:0] mem_ex_mem_result32_src;
  wire       mem_ex_mem_result128_src;
  wire       mem_ex_arithmetic;
  wire       mem_mem_data_ram_en;
  wire       mem_mem_store_bar_load;
  wire [1:0] mem_mem_load_store_type;
  wire [1:0] mem_wb_write_src;
  wire       mem_wb_result32_src;
  wire       mem_wb_result128_src;
  wire       mem_reads_rs;
  wire       mem_reads_rt;
  wire       mem_reads_rd;
  wire       mem_reads_vs;
  wire       mem_reads_vt;
  wire       mem_reads_vd;
  wire       mem_is_mul32;
  wire       mem_is_mul128;
  wire       mem_is_ctrl_rs;
  inst_decoder mem_decoder (
      .inst                (ex_mem_inst),
      .is_halt             (mem_is_halt),
      .id_decj             (mem_id_decj),
      .id_branch           (mem_id_branch),
      .id_br_type          (mem_id_br_type),
      .id_pc_src           (mem_id_pc_src),
      .ex_mac              (mem_ex_mac),
      .ex_incr_type        (mem_ex_incr_type),
      .ex_alu32_src        (mem_ex_alu32_src),
      .ex_alu128_src       (mem_ex_alu128_src),
      .mul32_start         (mem_mul32_start),
      .mul128_start        (mem_mul128_start),
      .ex_func_class       (mem_ex_func_class),
      .ex_add_bar_sub      (mem_ex_add_bar_sub),
      .ex_logic_func       (mem_ex_logic_func),
      .ex_shift_src        (mem_ex_shift_src),
      .ex_shift_func       (mem_ex_shift_func),
      .ex_reduction        (mem_ex_reduction),
      .ex_splat_src        (mem_ex_splat_src),
      .ex_cmov_type        (mem_ex_cmov_type),
      .ex_mem_result32_src (mem_ex_mem_result32_src),
      .ex_mem_result128_src(mem_ex_mem_result128_src),
      .ex_arithmetic       (mem_ex_arithmetic),
      .mem_data_ram_en     (mem_mem_data_ram_en),
      .mem_store_bar_load  (mem_mem_store_bar_load),
      .mem_load_store_type (mem_mem_load_store_type),
      .wb_write_src        (mem_wb_write_src),
      .wb_incr_en          (mem_incr_en),
      .wb_write32_en       (mem_writes32),
      .wb_write128_en      (mem_writes128),
      .wb_result32_src     (mem_wb_result32_src),
      .wb_result128_src    (mem_wb_result128_src),
      .reads_rs            (mem_reads_rs),
      .reads_rt            (mem_reads_rt),
      .reads_rd            (mem_reads_rd),
      .reads_vs            (mem_reads_vs),
      .reads_vt            (mem_reads_vt),
      .reads_vd            (mem_reads_vd),
      .is_load32           (mem_is_load32),
      .is_load128          (mem_is_load128),
      .is_mul32            (mem_is_mul32),
      .is_mul128           (mem_is_mul128),
      .is_ctrl_rs          (mem_is_ctrl_rs),
      .dest32              (mem_dest32),
      .dest128             (mem_dest128),
      .incr_dest32         (mem_incr_dest32)
  );

  wire       wb_id_decj;
  wire       wb_id_branch;
  wire [1:0] wb_id_br_type;
  wire [1:0] wb_id_pc_src;
  wire       wb_ex_mac;
  wire [1:0] wb_ex_incr_type;
  wire [1:0] wb_ex_alu32_src;
  wire       wb_ex_alu128_src;
  wire       wb_mul32_start;
  wire       wb_mul128_start;
  wire [1:0] wb_ex_func_class;
  wire       wb_ex_add_bar_sub;
  wire [2:0] wb_ex_logic_func;
  wire       wb_ex_shift_src;
  wire [1:0] wb_ex_shift_func;
  wire       wb_ex_reduction;
  wire       wb_ex_splat_src;
  wire [1:0] wb_ex_cmov_type;
  wire [2:0] wb_ex_mem_result32_src;
  wire       wb_ex_mem_result128_src;
  wire       wb_ex_arithmetic;
  wire       wb_mem_data_ram_en;
  wire       wb_mem_store_bar_load;
  wire [1:0] wb_mem_load_store_type;
  wire [1:0] wb_wb_write_src;
  wire       wb_wb_incr_en;
  wire       wb_wb_write32_en;
  wire       wb_wb_write128_en;
  wire       wb_wb_result32_src;
  wire       wb_wb_result128_src;
  wire       wb_reads_rs;
  wire       wb_reads_rt;
  wire       wb_reads_rd;
  wire       wb_reads_vs;
  wire       wb_reads_vt;
  wire       wb_reads_vd;
  wire       wb_is_load32;
  wire       wb_is_load128;
  wire       wb_is_mul32;
  wire       wb_is_mul128;
  wire       wb_is_ctrl_rs;
  inst_decoder wb_decoder (
      .inst                (mem_wb_inst),
      .is_halt             (wb_is_halt),
      .id_decj             (wb_id_decj),
      .id_branch           (wb_id_branch),
      .id_br_type          (wb_id_br_type),
      .id_pc_src           (wb_id_pc_src),
      .ex_mac              (wb_ex_mac),
      .ex_incr_type        (wb_ex_incr_type),
      .ex_alu32_src        (wb_ex_alu32_src),
      .ex_alu128_src       (wb_ex_alu128_src),
      .mul32_start         (wb_mul32_start),
      .mul128_start        (wb_mul128_start),
      .ex_func_class       (wb_ex_func_class),
      .ex_add_bar_sub      (wb_ex_add_bar_sub),
      .ex_logic_func       (wb_ex_logic_func),
      .ex_shift_src        (wb_ex_shift_src),
      .ex_shift_func       (wb_ex_shift_func),
      .ex_reduction        (wb_ex_reduction),
      .ex_splat_src        (wb_ex_splat_src),
      .ex_cmov_type        (wb_ex_cmov_type),
      .ex_mem_result32_src (wb_ex_mem_result32_src),
      .ex_mem_result128_src(wb_ex_mem_result128_src),
      .ex_arithmetic       (wb_ex_arithmetic),
      .mem_data_ram_en     (wb_mem_data_ram_en),
      .mem_store_bar_load  (wb_mem_store_bar_load),
      .mem_load_store_type (wb_mem_load_store_type),
      .wb_write_src        (wb_wb_write_src),
      .wb_incr_en          (wb_wb_incr_en),
      .wb_write32_en       (wb_wb_write32_en),
      .wb_write128_en      (wb_wb_write128_en),
      .wb_result32_src     (wb_wb_result32_src),
      .wb_result128_src    (wb_wb_result128_src),
      .reads_rs            (wb_reads_rs),
      .reads_rt            (wb_reads_rt),
      .reads_rd            (wb_reads_rd),
      .reads_vs            (wb_reads_vs),
      .reads_vt            (wb_reads_vt),
      .reads_vd            (wb_reads_vd),
      .is_load32           (wb_is_load32),
      .is_load128          (wb_is_load128),
      .is_mul32            (wb_is_mul32),
      .is_mul128           (wb_is_mul128),
      .is_ctrl_rs          (wb_is_ctrl_rs),
      .dest32              (wb_dest32),
      .dest128             (wb_dest128),
      .incr_dest32         (wb_incr_dest32)
  );

  assign id_decj = id_id_decj;
  assign id_branch = id_id_branch;
  assign id_br_type = id_id_br_type;
  assign id_pc_src = id_id_pc_src;

  assign ex_mac = ex_ex_mac;
  assign ex_incr_type = ex_ex_incr_type;
  assign ex_alu32_src = ex_ex_alu32_src;
  assign ex_alu128_src = ex_ex_alu128_src;
  assign mul32_start = ex_mul32_start;
  assign mul128_start = ex_mul128_start;
  assign ex_func_class = ex_ex_func_class;
  assign ex_add_bar_sub = ex_ex_add_bar_sub;
  assign ex_logic_func = ex_ex_logic_func;
  assign ex_shift_src = ex_ex_shift_src;
  assign ex_shift_func = ex_ex_shift_func;
  assign ex_reduction = ex_ex_reduction;
  assign ex_splat_src = ex_ex_splat_src;
  assign ex_cmov_type = ex_ex_cmov_type;
  assign ex_mem_result32_src = ex_ex_mem_result32_src;
  assign ex_mem_result128_src = ex_ex_mem_result128_src;
  assign ex_arithmetic = ex_ex_arithmetic;

  assign mem_data_ram_en = mem_mem_data_ram_en;
  assign mem_store_bar_load = mem_mem_store_bar_load;
  assign mem_load_store_type = mem_mem_load_store_type;

  assign wb_write_src = wb_wb_write_src;
  assign wb_incr_en = wb_wb_incr_en;
  assign wb_write32_en = wb_wb_write32_en;
  assign wb_write128_en = wb_wb_write128_en;
  assign wb_result32_src = wb_wb_result32_src;
  assign wb_result128_src = wb_wb_result128_src;
endmodule
