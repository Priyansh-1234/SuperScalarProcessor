// Top-level pipelined processor module
// Connects the 5-stage processor_datapath, pipelined single-decode
// processor_controlpath, and hazard_unit, with a 2-FF reset synchronizer.
//
// @params:
//      * clk  : system clock
//      * rst  : active-high external reset (synchronized internally to sys_rst)
//      * halt : sticky active-high halt indicator once halt reaches WB

module processor (
    input  wire clk,
    input  wire rst,
    output wire halt
);
  wire sys_clk;
  wire sys_rst;
  wire locked;
  clocking_wizard clk_wiz (
      .clk_in1 (clk),
      .clk_out1(sys_clk),
      .locked  (locked)
  );

  (* ASYNC_REG = "TRUE" *) reg [1:0] sync_rst_chain;

  always @(posedge sys_clk or posedge rst) begin
    if (rst) begin
      sync_rst_chain <= 2'b11;
    end else begin
      sync_rst_chain <= {sync_rst_chain[0], ~locked};
    end
  end

  assign sys_rst = sync_rst_chain[1];

  wire        pc_en;

  wire [31:0] if_id_inst;
  wire        branch_mispredicted;
  wire [ 1:0] id_rs_src;
  wire        id_decj;
  wire        id_branch;
  wire [ 1:0] id_br_type;
  wire [ 1:0] id_pc_src;

  wire        stall_if;
  wire        stall_id;
  wire        flush_if_id;

  wire [ 1:0] wb_write_src;
  wire [ 1:0] ex_incr_type;
  wire        wb_incr_en;
  wire        wb_write32_en;
  wire        wb_write128_en;

  wire        ex_mac;
  wire [ 1:0] ex_alu32_src;
  wire        ex_alu128_src;

  wire [ 2:0] ex_rs_src;
  wire [ 2:0] ex_rt_src;
  wire [ 2:0] ex_rd_src;
  wire [ 1:0] ex_vs_src;
  wire [ 1:0] ex_vt_src;
  wire [ 1:0] ex_vd_src;

  wire        ex_load_stall;
  wire        mul32_start;
  wire        mul32_busy;
  wire        mul32_done;

  wire        mul128_start;
  wire        mul128_busy;
  wire        mul128_done;

  wire [ 1:0] ex_func_class;
  wire        ex_add_bar_sub;
  wire [ 2:0] ex_logic_func;
  wire        ex_shift_src;
  wire [ 1:0] ex_shift_func;

  wire        ex_reduction;
  wire        ex_splat_src;

  wire [ 1:0] ex_cmov_type;

  wire        stall_ex;
  wire [ 1:0] ex_mem_result32_src;
  wire        ex_mem_result128_src;
  wire        ex_arithmetic;
  wire        zero;
  wire        sign;

  wire        mem_reduction;
  wire        mem_data_ram_en;
  wire        mem_store_bar_load;
  wire [ 1:0] mem_load_store_type;

  wire        stall_mem;
  wire        wb_result32_src;
  wire        wb_result128_src;

  wire        id_is_ctrl_rs;
  wire        id_is_halt;
  wire        ex_reads_rs;
  wire        ex_reads_rt;
  wire        ex_reads_rd;
  wire        ex_reads_vs;
  wire        ex_reads_vt;
  wire        ex_reads_vd;
  wire        ex_is_mul32;
  wire        ex_is_mul128;
  wire        ex_writes32;
  wire        ex_incr_en;
  wire        ex_is_halt;
  wire [ 3:0] ex_dest32;
  wire [ 3:0] ex_incr_dest32;
  wire        mem_writes32;
  wire        mem_writes128;
  wire        mem_incr_en;
  wire        mem_is_red_load32;
  wire        mem_is_load128;
  wire        mem_is_halt;
  wire [ 3:0] mem_dest32;
  wire [ 1:0] mem_dest128;
  wire [ 3:0] mem_incr_dest32;
  wire        wb_is_halt;
  wire [ 3:0] wb_dest32;
  wire [ 1:0] wb_dest128;
  wire [ 3:0] wb_incr_dest32;

  wire [ 3:0] id_rs_addr = if_id_inst[23:20];
  wire [ 3:0] ex_rs_addr;
  wire [ 3:0] ex_rt_addr;
  wire [ 3:0] ex_rd_addr;
  processor_datapath datapath (
      .clk                 (sys_clk),
      .rst                 (sys_rst),
      .pc_en               (pc_en),
      .if_id_inst          (if_id_inst),
      .branch_mispredicted (branch_mispredicted),
      .id_rs_src           (id_rs_src),
      .id_decj             (id_decj),
      .id_branch           (id_branch),
      .id_br_type          (id_br_type),
      .id_pc_src           (id_pc_src),
      .stall_if            (stall_if),
      .stall_id            (stall_id),
      .flush_if_id         (flush_if_id),
      .wb_dest32           (wb_dest32),
      .wb_dest128          (wb_dest128),
      .wb_incr_dest32      (wb_incr_dest32),
      .ex_incr_type        (ex_incr_type),
      .wb_incr_en          (wb_incr_en),
      .wb_write32_en       (wb_write32_en),
      .wb_write128_en      (wb_write128_en),
      .ex_rs_addr          (ex_rs_addr),
      .ex_rt_addr          (ex_rt_addr),
      .ex_rd_addr          (ex_rd_addr),
      .ex_mac              (ex_mac),
      .ex_alu32_src        (ex_alu32_src),
      .ex_alu128_src       (ex_alu128_src),
      .ex_rs_src           (ex_rs_src),
      .ex_rt_src           (ex_rt_src),
      .ex_rd_src           (ex_rd_src),
      .ex_vs_src           (ex_vs_src),
      .ex_vt_src           (ex_vt_src),
      .ex_vd_src           (ex_vd_src),
      .ex_load_stall       (ex_load_stall),
      .mul32_start         (mul32_start),
      .mul32_busy          (mul32_busy),
      .mul32_done          (mul32_done),
      .mul128_start        (mul128_start),
      .mul128_busy         (mul128_busy),
      .mul128_done         (mul128_done),
      .ex_func_class       (ex_func_class),
      .ex_add_bar_sub      (ex_add_bar_sub),
      .ex_logic_func       (ex_logic_func),
      .ex_shift_src        (ex_shift_src),
      .ex_shift_func       (ex_shift_func),
      .ex_reduction        (ex_reduction),
      .ex_splat_src        (ex_splat_src),
      .ex_cmov_type        (ex_cmov_type),
      .stall_ex            (stall_ex),
      .ex_mem_result32_src (ex_mem_result32_src),
      .ex_mem_result128_src(ex_mem_result128_src),
      .ex_arithmetic       (ex_arithmetic),
      .zero                (zero),
      .sign                (sign),
      .mem_reduction       (mem_reduction),
      .mem_data_ram_en     (mem_data_ram_en),
      .mem_store_bar_load  (mem_store_bar_load),
      .mem_load_store_type (mem_load_store_type),
      .stall_mem           (stall_mem),
      .wb_result32_src     (wb_result32_src),
      .wb_result128_src    (wb_result128_src)
  );

  processor_controlpath controlpath (
      .clk                 (sys_clk),
      .rst                 (sys_rst),
      .id_inst             (if_id_inst),
      .stall_id            (stall_id),
      .stall_ex            (stall_ex),
      .stall_mem           (stall_mem),
      .id_decj             (id_decj),
      .id_branch           (id_branch),
      .id_br_type          (id_br_type),
      .id_pc_src           (id_pc_src),
      .id_is_ctrl_rs       (id_is_ctrl_rs),
      .id_is_halt          (id_is_halt),
      .ex_mac              (ex_mac),
      .ex_incr_type        (ex_incr_type),
      .ex_alu32_src        (ex_alu32_src),
      .ex_alu128_src       (ex_alu128_src),
      .mul32_start         (mul32_start),
      .mul128_start        (mul128_start),
      .ex_func_class       (ex_func_class),
      .ex_add_bar_sub      (ex_add_bar_sub),
      .ex_logic_func       (ex_logic_func),
      .ex_shift_src        (ex_shift_src),
      .ex_shift_func       (ex_shift_func),
      .ex_reduction        (ex_reduction),
      .ex_splat_src        (ex_splat_src),
      .ex_cmov_type        (ex_cmov_type),
      .ex_mem_result32_src (ex_mem_result32_src),
      .ex_mem_result128_src(ex_mem_result128_src),
      .ex_arithmetic       (ex_arithmetic),
      .ex_reads_rs         (ex_reads_rs),
      .ex_reads_rt         (ex_reads_rt),
      .ex_reads_rd         (ex_reads_rd),
      .ex_reads_vs         (ex_reads_vs),
      .ex_reads_vt         (ex_reads_vt),
      .ex_reads_vd         (ex_reads_vd),
      .ex_is_mul32         (ex_is_mul32),
      .ex_is_mul128        (ex_is_mul128),
      .ex_writes32         (ex_writes32),
      .ex_incr_en          (ex_incr_en),
      .ex_is_halt          (ex_is_halt),
      .ex_dest32           (ex_dest32),
      .ex_incr_dest32      (ex_incr_dest32),
      .mem_reduction       (mem_reduction),
      .mem_data_ram_en     (mem_data_ram_en),
      .mem_store_bar_load  (mem_store_bar_load),
      .mem_load_store_type (mem_load_store_type),
      .mem_writes32        (mem_writes32),
      .mem_writes128       (mem_writes128),
      .mem_incr_en         (mem_incr_en),
      .mem_is_red_load32   (mem_is_red_load32),
      .mem_is_load128      (mem_is_load128),
      .mem_is_halt         (mem_is_halt),
      .mem_dest32          (mem_dest32),
      .mem_dest128         (mem_dest128),
      .mem_incr_dest32     (mem_incr_dest32),
      .wb_write_src        (wb_write_src),
      .wb_incr_en          (wb_incr_en),
      .wb_write32_en       (wb_write32_en),
      .wb_write128_en      (wb_write128_en),
      .wb_result32_src     (wb_result32_src),
      .wb_result128_src    (wb_result128_src),
      .wb_is_halt          (wb_is_halt),
      .wb_dest32           (wb_dest32),
      .wb_dest128          (wb_dest128),
      .wb_incr_dest32      (wb_incr_dest32)
  );

  hazard_unit hu (
      .clk                (sys_clk),
      .rst                (sys_rst),
      .branch_mispredicted(branch_mispredicted),
      .mul32_done         (mul32_done),
      .mul128_done        (mul128_done),
      .id_rs_addr         (id_rs_addr),
      .ex_rs_addr         (ex_rs_addr),
      .ex_rt_addr         (ex_rt_addr),
      .ex_rd_addr         (ex_rd_addr),
      .id_is_ctrl_rs      (id_is_ctrl_rs),
      .id_is_halt         (id_is_halt),
      .ex_reads_rs        (ex_reads_rs),
      .ex_reads_rt        (ex_reads_rt),
      .ex_reads_rd        (ex_reads_rd),
      .ex_reads_vs        (ex_reads_vs),
      .ex_reads_vt        (ex_reads_vt),
      .ex_reads_vd        (ex_reads_vd),
      .ex_writes32        (ex_writes32),
      .ex_incr_en         (ex_incr_en),
      .ex_dest32          (ex_dest32),
      .ex_incr_dest32     (ex_incr_dest32),
      .ex_is_mul32        (ex_is_mul32),
      .ex_is_mul128       (ex_is_mul128),
      .ex_is_halt         (ex_is_halt),
      .mem_writes32       (mem_writes32),
      .mem_writes128      (mem_writes128),
      .mem_incr_en        (mem_incr_en),
      .mem_is_red_load32  (mem_is_red_load32),
      .mem_is_load128     (mem_is_load128),
      .mem_dest32         (mem_dest32),
      .mem_dest128        (mem_dest128),
      .mem_incr_dest32    (mem_incr_dest32),
      .mem_is_halt        (mem_is_halt),
      .wb_write32_en      (wb_write32_en),
      .wb_write128_en     (wb_write128_en),
      .wb_incr_en         (wb_incr_en),
      .wb_dest32          (wb_dest32),
      .wb_dest128         (wb_dest128),
      .wb_incr_dest32     (wb_incr_dest32),
      .wb_is_halt         (wb_is_halt),
      .pc_en              (pc_en),
      .flush_if_id        (flush_if_id),
      .stall_if           (stall_if),
      .stall_id           (stall_id),
      .stall_ex           (stall_ex),
      .ex_load_stall      (ex_load_stall),
      .stall_mem          (stall_mem),
      .id_rs_src          (id_rs_src),
      .ex_rs_src          (ex_rs_src),
      .ex_rt_src          (ex_rt_src),
      .ex_rd_src          (ex_rd_src),
      .ex_vs_src          (ex_vs_src),
      .ex_vt_src          (ex_vt_src),
      .ex_vd_src          (ex_vd_src),
      .halt               (halt)
  );
endmodule
