// Pipelined single-decode control path for the 5-stage RISC / SIMD processor
// Instantiates a single inst_decoder in ID and pipelines control and hazard
// metadata through synchronous ID/EX, EX/MEM, and MEM/WB control registers,
// clearing downstream stages to 0 (matching NOP_INST) on reset or stall bubbles
// while dropping signals once they pass their last consuming stage.
//
// @params:
//      * clk                  : system clock
//      * rst                  : active-high asynchronous reset
//      * id_inst              : instruction word in ID stage (NOP_INST on flush)
//      * stall_id             : ID stage stall; bubbles ID/EX when !stall_ex
//      * stall_ex             : EX stage stall; holds EX controls and bubbles EX/MEM when !stall_mem
//      * stall_mem            : MEM stage stall; holds MEM controls and bubbles MEM/WB
//      * id_decj              : 1 if ID instruction is decj
//      * id_branch            : 1 if ID instruction is a conditional branch (bz..bl)
//      * id_br_type           : ID branch condition code (00: Z, 01: ~Z, 10: ~Z&~N, 11: Z|N)
//      * id_pc_src            : ID next PC mux select (00: branch/seq, 01: JTA, 10: rs)
//      * id_is_ctrl_rs        : 1 if ID control flow reads scalar rs (jr, decj)
//      * id_is_halt           : 1 if ID instruction is halt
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
//      * ex_reduction         : EX Stage-1 vector-to-scalar reduction enable
//      * ex_splat_src         : EX splat source (0: imm_data, 1: rs_data)
//      * ex_cmov_type         : EX conditional move condition (00: Z, 01: ~Z, 10: ~Z&~N, 11: Z|N)
//      * ex_mem_result32_src  : EX/MEM scalar result select (00: mul32, 01: alu32, 10: cmov, 11: PC+4)
//      * ex_mem_result128_src : EX/MEM vector result select (0: mul128, 1: alu128)
//      * ex_arithmetic        : 1 if EX instruction updates zero/sign flags
//      * ex_reads_rs          : 1 if EX instruction reads scalar rs
//      * ex_reads_rt          : 1 if EX instruction reads scalar rt
//      * ex_reads_rd          : 1 if EX instruction reads scalar rd (mac, cmov*)
//      * ex_reads_vs          : 1 if EX instruction reads vector vs
//      * ex_reads_vt          : 1 if EX instruction reads vector vt
//      * ex_reads_vd          : 1 if EX instruction reads vector vd (macv)
//      * ex_is_mul32          : 1 if EX instruction is a scalar multiply (mul, mac)
//      * ex_is_mul128         : 1 if EX instruction is a vector multiply (mulv, macv)
//      * ex_writes32          : 1 if EX instruction writes a 32-bit register via primary port
//      * ex_incr_en           : 1 if EX instruction updates rs via incr port
//      * ex_is_halt           : 1 if EX instruction is halt
//      * ex_dest32            : EX primary 32-bit destination index
//      * ex_incr_dest32       : EX auto-increment / decj destination index (rs)
//      * mem_reduction        : MEM Stage-2 vector-to-scalar reduction result select
//      * mem_data_ram_en      : MEM data RAM enable
//      * mem_store_bar_load   : MEM access type (0: store, 1: load)
//      * mem_load_store_type  : MEM access width (00: byte, 01: word, 10: vector)
//      * mem_writes32         : 1 if MEM instruction writes a 32-bit register via primary port
//      * mem_writes128        : 1 if MEM instruction writes a 128-bit vector register
//      * mem_incr_en          : 1 if MEM instruction updates rs via incr port
//      * mem_is_red_load32    : 1 if MEM scalar result settles in MEM (scalar load or vector reduction)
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
    input wire        clk,
    input wire        rst,
    input wire [31:0] id_inst,
    input wire        stall_id,
    input wire        stall_ex,
    input wire        stall_mem,

    output wire       id_decj,
    output wire       id_branch,
    output wire [1:0] id_br_type,
    output wire [1:0] id_pc_src,
    output wire       id_is_ctrl_rs,
    output wire       id_is_halt,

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
    output reg       ex_reads_rs,
    output reg       ex_reads_rt,
    output reg       ex_reads_rd,
    output reg       ex_reads_vs,
    output reg       ex_reads_vt,
    output reg       ex_reads_vd,
    output reg       ex_is_mul32,
    output reg       ex_is_mul128,
    output reg       ex_writes32,
    output reg       ex_incr_en,
    output reg       ex_is_halt,
    output reg [3:0] ex_dest32,
    output reg [3:0] ex_incr_dest32,

    output reg       mem_reduction,
    output reg       mem_data_ram_en,
    output reg       mem_store_bar_load,
    output reg [1:0] mem_load_store_type,
    output reg       mem_writes32,
    output reg       mem_writes128,
    output reg       mem_incr_en,
    output reg       mem_is_red_load32,
    output reg       mem_is_load128,
    output reg       mem_is_halt,
    output reg [3:0] mem_dest32,
    output reg [1:0] mem_dest128,
    output reg [3:0] mem_incr_dest32,

    output reg [1:0] wb_write_src,
    output reg       wb_incr_en,
    output reg       wb_write32_en,
    output reg       wb_write128_en,
    output reg       wb_result32_src,
    output reg       wb_result128_src,
    output reg       wb_is_halt,
    output reg [3:0] wb_dest32,
    output reg [1:0] wb_dest128,
    output reg [3:0] wb_incr_dest32
);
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
  wire [1:0] id_ex_mem_result32_src;
  wire       id_ex_mem_result128_src;
  wire       id_ex_arithmetic;
  wire       id_mem_reduction;
  wire       id_mem_data_ram_en;
  wire       id_mem_store_bar_load;
  wire [1:0] id_mem_load_store_type;
  wire [1:0] id_wb_write_src;
  wire       id_wb_incr_en;
  wire       id_wb_write32_en;
  wire       id_wb_write128_en;
  wire       id_wb_result32_src;
  wire       id_wb_result128_src;
  wire       id_reads_rs;
  wire       id_reads_rt;
  wire       id_reads_rd;
  wire       id_reads_vs;
  wire       id_reads_vt;
  wire       id_reads_vd;
  wire       id_is_red_load32;
  wire       id_is_load128;
  wire       id_is_mul32;
  wire       id_is_mul128;
  wire [3:0] id_dest32;
  wire [1:0] id_dest128;
  wire [3:0] id_incr_dest32;

  inst_decoder id_decoder (
      .inst                (id_inst),
      .is_halt             (id_is_halt),
      .id_decj             (id_decj),
      .id_branch           (id_branch),
      .id_br_type          (id_br_type),
      .id_pc_src           (id_pc_src),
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
      .mem_reduction       (id_mem_reduction),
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
      .is_red_load32       (id_is_red_load32),
      .is_load128          (id_is_load128),
      .is_mul32            (id_is_mul32),
      .is_mul128           (id_is_mul128),
      .is_ctrl_rs          (id_is_ctrl_rs),
      .dest32              (id_dest32),
      .dest128             (id_dest128),
      .incr_dest32         (id_incr_dest32)
  );

  reg       ex_mem_reduction;
  reg       ex_mem_data_ram_en;
  reg       ex_mem_store_bar_load;
  reg [1:0] ex_mem_load_store_type;
  reg       ex_writes128;
  reg       ex_is_red_load32;
  reg       ex_is_load128;
  reg [1:0] ex_dest128;
  reg [1:0] ex_wb_write_src;
  reg       ex_wb_result32_src;
  reg       ex_wb_result128_src;

  always @(posedge clk or posedge rst) begin
    if (rst || (!stall_ex && stall_id)) begin
      ex_mac                 <= 1'b0;
      ex_incr_type           <= 2'b00;
      ex_alu32_src           <= 2'b00;
      ex_alu128_src          <= 1'b0;
      mul32_start            <= 1'b0;
      mul128_start           <= 1'b0;
      ex_func_class          <= 2'b00;
      ex_add_bar_sub         <= 1'b0;
      ex_logic_func          <= 3'b000;
      ex_shift_src           <= 1'b0;
      ex_shift_func          <= 2'b00;
      ex_reduction           <= 1'b0;
      ex_splat_src           <= 1'b0;
      ex_cmov_type           <= 2'b00;
      ex_mem_result32_src    <= 2'b00;
      ex_mem_result128_src   <= 1'b0;
      ex_arithmetic          <= 1'b0;
      ex_reads_rs            <= 1'b0;
      ex_reads_rt            <= 1'b0;
      ex_reads_rd            <= 1'b0;
      ex_reads_vs            <= 1'b0;
      ex_reads_vt            <= 1'b0;
      ex_reads_vd            <= 1'b0;
      ex_is_mul32            <= 1'b0;
      ex_is_mul128           <= 1'b0;
      ex_writes32            <= 1'b0;
      ex_incr_en             <= 1'b0;
      ex_is_halt             <= 1'b0;
      ex_dest32              <= 4'd0;
      ex_incr_dest32         <= 4'd0;

      ex_mem_reduction       <= 1'b0;
      ex_mem_data_ram_en     <= 1'b0;
      ex_mem_store_bar_load  <= 1'b0;
      ex_mem_load_store_type <= 2'b00;
      ex_writes128           <= 1'b0;
      ex_is_red_load32       <= 1'b0;
      ex_is_load128          <= 1'b0;
      ex_dest128             <= 2'd0;
      ex_wb_write_src        <= 2'b00;
      ex_wb_result32_src     <= 1'b0;
      ex_wb_result128_src    <= 1'b0;
    end else if (!stall_ex) begin
      ex_mac                 <= id_ex_mac;
      ex_incr_type           <= id_ex_incr_type;
      ex_alu32_src           <= id_ex_alu32_src;
      ex_alu128_src          <= id_ex_alu128_src;
      mul32_start            <= id_mul32_start;
      mul128_start           <= id_mul128_start;
      ex_func_class          <= id_ex_func_class;
      ex_add_bar_sub         <= id_ex_add_bar_sub;
      ex_logic_func          <= id_ex_logic_func;
      ex_shift_src           <= id_ex_shift_src;
      ex_shift_func          <= id_ex_shift_func;
      ex_reduction           <= id_ex_reduction;
      ex_splat_src           <= id_ex_splat_src;
      ex_cmov_type           <= id_ex_cmov_type;
      ex_mem_result32_src    <= id_ex_mem_result32_src;
      ex_mem_result128_src   <= id_ex_mem_result128_src;
      ex_arithmetic          <= id_ex_arithmetic;
      ex_reads_rs            <= id_reads_rs;
      ex_reads_rt            <= id_reads_rt;
      ex_reads_rd            <= id_reads_rd;
      ex_reads_vs            <= id_reads_vs;
      ex_reads_vt            <= id_reads_vt;
      ex_reads_vd            <= id_reads_vd;
      ex_is_mul32            <= id_is_mul32;
      ex_is_mul128           <= id_is_mul128;
      ex_writes32            <= id_wb_write32_en;
      ex_incr_en             <= id_wb_incr_en;
      ex_is_halt             <= id_is_halt;
      ex_dest32              <= id_dest32;
      ex_incr_dest32         <= id_incr_dest32;

      ex_mem_reduction       <= id_mem_reduction;
      ex_mem_data_ram_en     <= id_mem_data_ram_en;
      ex_mem_store_bar_load  <= id_mem_store_bar_load;
      ex_mem_load_store_type <= id_mem_load_store_type;
      ex_writes128           <= id_wb_write128_en;
      ex_is_red_load32       <= id_is_red_load32;
      ex_is_load128          <= id_is_load128;
      ex_dest128             <= id_dest128;
      ex_wb_write_src        <= id_wb_write_src;
      ex_wb_result32_src     <= id_wb_result32_src;
      ex_wb_result128_src    <= id_wb_result128_src;
    end
  end

  reg [1:0] mem_wb_write_src;
  reg       mem_wb_result32_src;
  reg       mem_wb_result128_src;

  always @(posedge clk or posedge rst) begin
    if (rst || (!stall_mem && stall_ex)) begin
      mem_reduction        <= 1'b0;
      mem_data_ram_en      <= 1'b0;
      mem_store_bar_load   <= 1'b0;
      mem_load_store_type  <= 2'b00;
      mem_writes32         <= 1'b0;
      mem_writes128        <= 1'b0;
      mem_incr_en          <= 1'b0;
      mem_is_red_load32    <= 1'b0;
      mem_is_load128       <= 1'b0;
      mem_is_halt          <= 1'b0;
      mem_dest32           <= 4'd0;
      mem_dest128          <= 2'd0;
      mem_incr_dest32      <= 4'd0;

      mem_wb_write_src     <= 2'b00;
      mem_wb_result32_src  <= 1'b0;
      mem_wb_result128_src <= 1'b0;
    end else if (!stall_mem) begin
      mem_reduction        <= ex_mem_reduction;
      mem_data_ram_en      <= ex_mem_data_ram_en;
      mem_store_bar_load   <= ex_mem_store_bar_load;
      mem_load_store_type  <= ex_mem_load_store_type;
      mem_writes32         <= ex_writes32;
      mem_writes128        <= ex_writes128;
      mem_incr_en          <= ex_incr_en;
      mem_is_red_load32    <= ex_is_red_load32;
      mem_is_load128       <= ex_is_load128;
      mem_is_halt          <= ex_is_halt;
      mem_dest32           <= ex_dest32;
      mem_dest128          <= ex_dest128;
      mem_incr_dest32      <= ex_incr_dest32;

      mem_wb_write_src     <= ex_wb_write_src;
      mem_wb_result32_src  <= ex_wb_result32_src;
      mem_wb_result128_src <= ex_wb_result128_src;
    end
  end

  always @(posedge clk or posedge rst) begin
    if (rst || stall_mem) begin
      wb_write_src     <= 2'b00;
      wb_incr_en       <= 1'b0;
      wb_write32_en    <= 1'b0;
      wb_write128_en   <= 1'b0;
      wb_result32_src  <= 1'b0;
      wb_result128_src <= 1'b0;
      wb_is_halt       <= 1'b0;
      wb_dest32        <= 4'd0;
      wb_dest128       <= 2'd0;
      wb_incr_dest32   <= 4'd0;
    end else begin
      wb_write_src     <= mem_wb_write_src;
      wb_incr_en       <= mem_incr_en;
      wb_write32_en    <= mem_writes32;
      wb_write128_en   <= mem_writes128;
      wb_result32_src  <= mem_wb_result32_src;
      wb_result128_src <= mem_wb_result128_src;
      wb_is_halt       <= mem_is_halt;
      wb_dest32        <= mem_dest32;
      wb_dest128       <= mem_dest128;
      wb_incr_dest32   <= mem_incr_dest32;
    end
  end
endmodule
