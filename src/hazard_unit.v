// Pipeline hazard detection, forwarding control, stall cascade, and sticky halt unit
// Resolves ID-stage control-rs hazards (jr, decj) and EX-stage scalar/vector
// data hazards with forwarding priority EX/MEM > EX/MEM_incr > MEM/WB > MEM/WB_incr
// (excluding scalar r0, preserving writable vector v0). Coordinates load/reduction-use stalls,
// multi-cycle Booth multiplier stalls, IF/ID flushes, stall cascade (mem > ex > id > if),
// and sticky halt assertion once halt completes WB.
//
// @params:
//      * clk            : system clock (latches sticky halt_reg)
//      * rst            : asynchronous active-high reset
//      * redirect_taken : 1 when ID-stage branch/jump redirects PC
//      * mul32_done     : 1 when 32-bit Booth multiplier finishes
//      * mul128_done    : 1 when 128-bit vector multiplier finishes
//      * id_rs_addr     : scalar rs register index in ID stage
//      * ex_rs_addr     : scalar rs register index in EX stage
//      * ex_rt_addr     : scalar rt register index in EX stage
//      * ex_rd_addr     : scalar rd register index in EX stage
//      * id_is_ctrl_rs  : 1 if ID instruction reads scalar rs for PC (jr, decj)
//      * id_is_halt     : 1 if ID instruction is halt
//      * ex_reads_rs    : 1 if EX instruction reads scalar rs
//      * ex_reads_rt    : 1 if EX instruction reads scalar rt
//      * ex_reads_rd    : 1 if EX instruction reads scalar rd (mac, cmov*)
//      * ex_reads_vs    : 1 if EX instruction reads vector vs
//      * ex_reads_vt    : 1 if EX instruction reads vector vt
//      * ex_reads_vd    : 1 if EX instruction reads vector vd (macv)
//      * ex_writes32    : 1 if EX instruction writes scalar primary register
//      * ex_incr_en     : 1 if EX instruction updates rs via incr port
//      * ex_dest32      : EX primary 32-bit destination index
//      * ex_incr_dest32 : EX auto-increment / decj destination index (rs)
//      * ex_is_mul32    : 1 if EX instruction is a 32-bit multiply (mul, mac)
//      * ex_is_mul128   : 1 if EX instruction is a 128-bit multiply (mulv, macv)
//      * ex_is_halt     : 1 if EX instruction is halt
//      * mem_writes32   : 1 if MEM instruction writes scalar primary register
//      * mem_writes128  : 1 if MEM instruction writes vector register
//      * mem_incr_en    : 1 if MEM instruction updates rs via incr port
//      * mem_is_red_load32 : 1 if MEM instruction settles scalar result in MEM (load or reduction)
//      * mem_is_load128    : 1 if MEM instruction is a vector load
//      * mem_dest32     : MEM primary 32-bit destination index
//      * mem_dest128    : MEM 128-bit destination index
//      * mem_incr_dest32: MEM auto-increment / decj destination index (rs)
//      * mem_is_halt    : 1 if MEM instruction is halt
//      * wb_write32_en  : 1 if WB instruction writes scalar primary register
//      * wb_write128_en : 1 if WB instruction writes vector register
//      * wb_incr_en     : 1 if WB instruction updates rs via incr port
//      * wb_dest32      : WB primary 32-bit destination index
//      * wb_dest128     : WB 128-bit destination index
//      * wb_incr_dest32 : WB auto-increment / decj destination index (rs)
//      * wb_is_halt     : 1 if WB instruction is halt
//      * pc_en          : enable PC update (~stall_if)
//      * flush_if_id    : flush IF/ID to NOP on unstalled redirect or halt entry
//      * stall_if       : stall IF stage (PC freeze)
//      * stall_id       : stall IF/ID stage and bubble ID/EX when !stall_ex
//      * stall_ex       : stall ID/EX and bubble EX/MEM
//      * ex_load_stall     : 1 when EX waits 1 cycle on a MEM load or Stage-2 reduction (gates mul start)
//      * stall_mem      : stall MEM/WB while halted
//      * id_rs_src      : ID scalar rs forwarding select (000: RF, 001: EX/MEM, 010: WB, 011: EX/MEM incr, 100: MEM/WB incr)
//      * ex_rs_src      : EX scalar rs forwarding select (000: ID/EX, 001: EX/MEM, 010: WB, 011: EX/MEM incr, 100: MEM/WB incr)
//      * ex_rt_src      : EX scalar rt forwarding select (same encoding as ex_rs_src)
//      * ex_rd_src      : EX scalar rd forwarding select (same encoding as ex_rs_src)
//      * ex_vs_src      : EX vector vs forwarding select (00: ID/EX, 01: EX/MEM, 10: WB)
//      * ex_vt_src      : EX vector vt forwarding select (same encoding as ex_vs_src)
//      * ex_vd_src      : EX vector vd forwarding select (same encoding as ex_vs_src)
//      * halt           : sticky active-high halt indicator once halt reaches WB

module hazard_unit (
    input wire clk,
    input wire rst,

    input wire       redirect_taken,
    input wire       mul32_done,
    input wire       mul128_done,
    input wire [3:0] id_rs_addr,
    input wire [3:0] ex_rs_addr,
    input wire [3:0] ex_rt_addr,
    input wire [3:0] ex_rd_addr,

    input wire       id_is_ctrl_rs,
    input wire       id_is_halt,

    input wire       ex_reads_rs,
    input wire       ex_reads_rt,
    input wire       ex_reads_rd,
    input wire       ex_reads_vs,
    input wire       ex_reads_vt,
    input wire       ex_reads_vd,
    input wire       ex_writes32,
    input wire       ex_incr_en,
    input wire [3:0] ex_dest32,
    input wire [3:0] ex_incr_dest32,
    input wire       ex_is_mul32,
    input wire       ex_is_mul128,
    input wire       ex_is_halt,

    input wire       mem_writes32,
    input wire       mem_writes128,
    input wire       mem_incr_en,
    input wire       mem_is_red_load32,
    input wire       mem_is_load128,
    input wire [3:0] mem_dest32,
    input wire [1:0] mem_dest128,
    input wire [3:0] mem_incr_dest32,
    input wire       mem_is_halt,

    input wire       wb_write32_en,
    input wire       wb_write128_en,
    input wire       wb_incr_en,
    input wire [3:0] wb_dest32,
    input wire [1:0] wb_dest128,
    input wire [3:0] wb_incr_dest32,
    input wire       wb_is_halt,

    output wire       pc_en,
    output wire       flush_if_id,
    output wire       stall_if,
    output wire       stall_id,
    output wire       stall_ex,
    output reg        ex_load_stall,
    output wire       stall_mem,
    output reg  [2:0] id_rs_src,
    output reg  [2:0] ex_rs_src,
    output reg  [2:0] ex_rt_src,
    output reg  [2:0] ex_rd_src,
    output reg  [1:0] ex_vs_src,
    output reg  [1:0] ex_vt_src,
    output reg  [1:0] ex_vd_src,
    output wire       halt
);


  localparam [2:0] ID_NORMAL       = 3'b000;
  localparam [2:0] ID_EX_MEM       = 3'b001;
  localparam [2:0] ID_MEM_WB       = 3'b010;
  localparam [2:0] ID_EX_MEM_INCR  = 3'b011;
  localparam [2:0] ID_MEM_WB_INCR  = 3'b100;

  localparam [2:0] FWD_ID          = 3'b000;
  localparam [2:0] FWD_EX_MEM      = 3'b001;
  localparam [2:0] FWD_MEM_WB      = 3'b010;
  localparam [2:0] FWD_EX_MEM_INCR = 3'b011;
  localparam [2:0] FWD_MEM_WB_INCR = 3'b100;

  // Forwarding rs to ID stage
  reg id_ctrl_stall;
  always @(*) begin
    id_rs_src = ID_NORMAL;
    id_ctrl_stall = 1'b0;

    if (id_is_ctrl_rs && id_rs_addr != 4'd0) begin
      if (ex_writes32 && ex_dest32 == id_rs_addr) begin
        id_ctrl_stall = 1'b1;
      end else if (ex_incr_en && ex_incr_dest32 == id_rs_addr) begin
        id_ctrl_stall = 1'b1;
      end else if (mem_writes32 && mem_dest32 == id_rs_addr) begin
        if (mem_is_red_load32) begin
          id_ctrl_stall = 1'b1;
        end else begin
          id_rs_src = ID_EX_MEM;
        end
      end else if (mem_incr_en && mem_incr_dest32 == id_rs_addr) begin
        id_rs_src = ID_EX_MEM_INCR;
      end else if (wb_write32_en && wb_dest32 == id_rs_addr) begin
        id_rs_src = ID_MEM_WB;
      end else if (wb_incr_en && wb_incr_dest32 == id_rs_addr) begin
        id_rs_src = ID_MEM_WB_INCR;
      end
    end
  end

  wire [1:0] ex_vs_addr = ex_rs_addr[1:0];
  wire [1:0] ex_vt_addr = ex_rt_addr[1:0];
  wire [1:0] ex_vd_addr = ex_rd_addr[1:0];
  // Forwarding rs/rt/rd/vs/vt/vd to EX stage
  always @(*) begin
    ex_rs_src = FWD_ID;
    ex_rt_src = FWD_ID;
    ex_rd_src = FWD_ID;
    ex_vs_src = FWD_ID[1:0];
    ex_vt_src = FWD_ID[1:0];
    ex_vd_src = FWD_ID[1:0];
    ex_load_stall = 1'b0;

    if (ex_reads_rs && ex_rs_addr != 4'd0) begin
      if (mem_writes32 && mem_dest32 == ex_rs_addr) begin
        if (mem_is_red_load32) begin
          ex_load_stall = 1'b1;
        end else begin
          ex_rs_src = FWD_EX_MEM;
        end
      end else if (mem_incr_en && mem_incr_dest32 == ex_rs_addr) begin
        ex_rs_src = FWD_EX_MEM_INCR;
      end else if (wb_write32_en && wb_dest32 == ex_rs_addr) begin
        ex_rs_src = FWD_MEM_WB;
      end else if (wb_incr_en && wb_incr_dest32 == ex_rs_addr) begin
        ex_rs_src = FWD_MEM_WB_INCR;
      end
    end

    if (ex_reads_rt && ex_rt_addr != 4'd0) begin
      if (mem_writes32 && mem_dest32 == ex_rt_addr) begin
        if (mem_is_red_load32) begin
          ex_load_stall = 1'b1;
        end else begin
          ex_rt_src = FWD_EX_MEM;
        end
      end else if (mem_incr_en && mem_incr_dest32 == ex_rt_addr) begin
        ex_rt_src = FWD_EX_MEM_INCR;
      end else if (wb_write32_en && wb_dest32 == ex_rt_addr) begin
        ex_rt_src = FWD_MEM_WB;
      end else if (wb_incr_en && wb_incr_dest32 == ex_rt_addr) begin
        ex_rt_src = FWD_MEM_WB_INCR;
      end
    end

    if (ex_reads_rd && ex_rd_addr != 4'd0) begin
      if (mem_writes32 && mem_dest32 == ex_rd_addr) begin
        if (mem_is_red_load32) begin
          ex_load_stall = 1'b1;
        end else begin
          ex_rd_src = FWD_EX_MEM;
        end
      end else if (mem_incr_en && mem_incr_dest32 == ex_rd_addr) begin
        ex_rd_src = FWD_EX_MEM_INCR;
      end else if (wb_write32_en && wb_dest32 == ex_rd_addr) begin
        ex_rd_src = FWD_MEM_WB;
      end else if (wb_incr_en && wb_incr_dest32 == ex_rd_addr) begin
        ex_rd_src = FWD_MEM_WB_INCR;
      end
    end

    if (ex_reads_vs) begin
      if (mem_writes128 && mem_dest128 == ex_vs_addr) begin
        if (mem_is_load128) begin
          ex_load_stall = 1'b1;
        end else begin
          ex_vs_src = FWD_EX_MEM[1:0];
        end
      end else if (wb_write128_en && wb_dest128 == ex_vs_addr) begin
        ex_vs_src = FWD_MEM_WB[1:0];
      end
    end

    if (ex_reads_vt) begin
      if (mem_writes128 && mem_dest128 == ex_vt_addr) begin
        if (mem_is_load128) begin
          ex_load_stall = 1'b1;
        end else begin
          ex_vt_src = FWD_EX_MEM[1:0];
        end
      end else if (wb_write128_en && wb_dest128 == ex_vt_addr) begin
        ex_vt_src = FWD_MEM_WB[1:0];
      end
    end

    if (ex_reads_vd) begin
      if (mem_writes128 && mem_dest128 == ex_vd_addr) begin
        if (mem_is_load128) begin
          ex_load_stall = 1'b1;
        end else begin
          ex_vd_src = FWD_EX_MEM[1:0];
        end
      end else if (wb_write128_en && wb_dest128 == ex_vd_addr) begin
        ex_vd_src = FWD_MEM_WB[1:0];
      end
    end
  end

  wire ex_mul_stall = (ex_is_mul32 && !mul32_done) || (ex_is_mul128 && !mul128_done);

  reg  halt_reg;
  always @(posedge clk or posedge rst) begin
    if (rst) begin
      halt_reg <= 1'b0;
    end else if (wb_is_halt) begin
      halt_reg <= 1'b1;
    end
  end
  assign halt        = wb_is_halt | halt_reg;

  assign stall_mem   = wb_is_halt || halt_reg;
  assign stall_ex    = stall_mem || ex_load_stall || ex_mul_stall || mem_is_halt;
  assign stall_id    = stall_ex || id_ctrl_stall || ex_is_halt;
  assign stall_if    = stall_id || id_is_halt;
  assign pc_en       = ~stall_if;
  assign flush_if_id = (redirect_taken || id_is_halt) && !stall_id;
endmodule
