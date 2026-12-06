// Top-level processor module
// Connects the controlpath FSM and datapath for the RISC / SIMD processor.
//
// @params:
//      * clk : system clock
//      * rst : asynchronous active-high reset

module processor (
    input  wire clk,
    input  wire rst,
    output wire halt
);
  wire sys_rst;
  (* ASYNC_REG = "TRUE" *) reg [1:0] sync_rst_chain;

  always @(posedge clk or posedge rst) begin
    sync_rst_chain <= {sync_rst_chain[0], rst};
  end

  assign sys_rst = sync_rst_chain[1];

  wire       pc_en;
  wire       fetch;
  wire       mac;
  wire [1:0] rf_write_src;
  wire       write32_en;
  wire       write128_en;
  wire       branch;
  wire [1:0] br_type;
  wire [1:0] pc_src;
  wire       mul32_start;
  wire       mul128_start;
  wire [2:0] alu32_src;
  wire       arithmetic;
  wire [1:0] func_class;
  wire       add_bar_sub;
  wire [2:0] logic_func;
  wire       shift_src;
  wire [1:0] shift_func;
  wire       reduction;
  wire       splat_src;
  wire       alu128_src;
  wire       data_ram_en;
  wire       store_bar_load;
  wire [1:0] load_store_type;
  wire [2:0] write_back_src;

  wire       mul32_busy;
  wire       mul32_done;
  wire       mul128_busy;
  wire       mul128_done;
  wire       zero;
  wire       sign;
  wire [7:0] opcode;
  wire [6:0] funct;

  processor_controlpath controlpath (
      .clk            (clk),
      .rst            (sys_rst),
      .opcode         (opcode),
      .funct          (funct),
      .mul32_busy     (mul32_busy),
      .mul32_done     (mul32_done),
      .mul128_busy    (mul128_busy),
      .mul128_done    (mul128_done),
      .zero           (zero),
      .sign           (sign),
      .pc_en          (pc_en),
      .fetch          (fetch),
      .mac            (mac),
      .rf_write_src   (rf_write_src),
      .write32_en     (write32_en),
      .write128_en    (write128_en),
      .branch         (branch),
      .br_type        (br_type),
      .pc_src         (pc_src),
      .mul32_start    (mul32_start),
      .mul128_start   (mul128_start),
      .alu32_src      (alu32_src),
      .arithmetic     (arithmetic),
      .func_class     (func_class),
      .add_bar_sub    (add_bar_sub),
      .logic_func     (logic_func),
      .shift_src      (shift_src),
      .shift_func     (shift_func),
      .reduction      (reduction),
      .splat_src      (splat_src),
      .alu128_src     (alu128_src),
      .data_ram_en    (data_ram_en),
      .store_bar_load (store_bar_load),
      .load_store_type(load_store_type),
      .write_back_src (write_back_src),
      .halt           (halt)
  );

  processor_datapath datapath (
      .clk            (clk),
      .rst            (sys_rst),
      .pc_en          (pc_en),
      .fetch          (fetch),
      .mac            (mac),
      .rf_write_src   (rf_write_src),
      .write32_en     (write32_en),
      .write128_en    (write128_en),
      .branch         (branch),
      .br_type        (br_type),
      .pc_src         (pc_src),
      .mul32_start    (mul32_start),
      .mul128_start   (mul128_start),
      .alu32_src      (alu32_src),
      .arithmetic     (arithmetic),
      .func_class     (func_class),
      .add_bar_sub    (add_bar_sub),
      .logic_func     (logic_func),
      .shift_src      (shift_src),
      .shift_func     (shift_func),
      .reduction      (reduction),
      .splat_src      (splat_src),
      .alu128_src     (alu128_src),
      .data_ram_en    (data_ram_en),
      .store_bar_load (store_bar_load),
      .load_store_type(load_store_type),
      .write_back_src (write_back_src),
      .mul32_busy     (mul32_busy),
      .mul32_done     (mul32_done),
      .mul128_busy    (mul128_busy),
      .mul128_done    (mul128_done),
      .zero           (zero),
      .sign           (sign),
      .opcode         (opcode),
      .funct          (funct)
  );
endmodule
