module processor_datapath (
    input  wire       clk,
    input  wire       rst,
    input  wire       pc_en,
    input  wire       fetch,
    input  wire       mac,
    input  wire [1:0] rf_src,
    input  wire       write32_en,
    input  wire       write128_en,
    input  wire       branch,
    input  wire [1:0] br_type,
    input  wire [1:0] pc_src,
    input  wire       mul32_start,
    input  wire       mul128_start,
    input  wire [1:0] alu32_src,
    input  wire       arithmetic,
    input  wire [1:0] func_class,
    input  wire       add_bar_sub,
    input  wire [2:0] logic_func,
    input  wire       shift_src,
    input  wire [1:0] shift_func,
    input  wire       alu128_src,
    input  wire       data_ram_en,
    input  wire       store_bar_load,
    input  wire       load_store_type,
    input  wire [2:0] write_back_src,
    output wire       mul32_busy,
    output wire       mul32_done,
    output wire       mul128_busy,
    output wire       mul128_done,
    output wire       zero,
    output wire       sign
);

  wire [31:0] next_pc;
  wire [31:0] curr_pc;
  pc_unit pcu (
      .clk    (clk),
      .rst    (rst),
      .pc_en  (pc_en),
      .next_pc(next_pc),
      .curr_pc(curr_pc)
  );


  wire [ 7:0] opcode;
  wire [ 3:0] rs_addr;
  wire [ 3:0] rt_addr;
  wire [ 3:0] rd_addr;
  wire [ 4:0] shamt;
  wire [ 6:0] funct;
  wire [15:0] imm;
  wire [23:0] jta;

  instruction_memory inst (
      .clk      (clk),
      .rst      (rst),
      .fetch    (fetch),
      .inst_addr(curr_pc[11:0]),
      .opcode   (opcode),
      .rs_addr  (rs_addr),
      .rt_addr  (rt_addr),
      .rd_addr  (rd_addr),
      .shamt    (shamt),
      .funct    (funct),
      .imm      (imm),
      .jta      (jta)
  );


  wire [ 3:0] write_addr;
  wire [31:0] write32_data;
  wire [31:0] reg32_data1;
  wire [31:0] reg32_data2;

  always @(*) begin
    case (rf_src)
      2'b00: write_addr = rd_addr;  // R type
      2'b01: write_addr = rt_addr;  // I type
      2'b10: write_addr = 4'd15;  // jr
      2'b11: write_addr = rs_addr;  // increment load and store
    endcase
  end

  register_file16x32 rf32 (
      .clk       (clk),
      .rst       (rst),
      .rs_addr   (rs_addr),
      .rt_addr   (rt_addr),
      .rd_addr   (rd_addr),
      .mac       (mac),
      .write_addr(write_addr),
      .write_data(write32_data),
      .write_en  (write32_en),
      .register1 (reg32_data1),
      .register2 (reg32_data2)
  );

  wire [127:0] reg128_data1;
  wire [127:0] reg128_data2;
  wire [127:0] write_data128;
  register_file4x128 rf128 (
      .clk       (clk),
      .rst       (rst),
      .vs_addr   (rs_addr[1:0]),
      .vt_addr   (rt_addr[1:0]),
      .vd_addr   (rd_addr[1:0]),
      .mac       (mac),
      .write_addr(write_addr[1:0]),
      .write_data(write_data128),
      .write_en  (write128_en),
      .register1 (reg128_data1),
      .register2 (reg128_data2)
  );

  wire [31:0] incr_pc;
  next_addr na (
      .branch     (branch),
      .zero_flag  (zero),
      .sign_flag  (sign),
      .imm        (imm),
      .jta        (jta),
      .rs_data    (reg32_data1),
      .branch_type(br_type),
      .pc_src     (pc_src),
      .curr_pc    (curr_pc),
      .incr_pc    (incr_pc),
      .next_pc    (next_pc)
  );

  wire [31:0] se_imm;
  sign_extender se (
      .imm   (imm),
      .result(se_imm)
  );

  wire [31:0] mul32_result;
  wire [31:0] mul32_hi_result;
  fast_booth_multiplier32 fbm32 (
      .clk         (clk),
      .rst         (rst),
      .start       (mul32_start),
      .multiplicand(reg32_data1),
      .multiplier  (reg32_data2),
      .lo          (mul32_result),
      .hi          (mul32_hi_result),
      .busy        (mul32_busy),
      .done        (mul32_done)
  );

  wire [127:0] mul128_result;
  wire [127:0] mul128_hi_result;
  fast_booth_multiplier128 fbm128 (
      .clk         (clk),
      .rst         (rst),
      .start       (mul128_start),
      .multiplicand(reg128_data1),
      .multiplier  (reg128_data2),
      .lo          (mul128_result),
      .hi          (mul128_hi_result),
      .busy        (mul128_busy),
      .done        (mul128_done)
  );

  wire [31:0] alu32_input2;

  wire [31:0] incr_value;
  always @(*) begin
    case (load_store_type)
      2'b00:   incr_value = 32'd1;
      2'b01:   incr_value = 32'd4;
      2'b10:   incr_value = 32'd16;
      default: incr_value = 32'd0;
    endcase
  end

  always @(*) begin
    case (alu32_src)
      2'b00:   alu32_input2 = reg32_data2;
      2'b01:   alu32_input2 = se_imm;
      2'b10:   alu32_input2 = mul32_result;
      2'b11:   alu32_input2 = incr_value;
      default: alu32_input2 = 32'd0;
    endcase
  end

  wire [31:0] alu32_result;
  alu32 a32 (
      .clk        (clk),
      .rst        (rst),
      .arithmetic (arithmetic),
      .input1     (reg32_data1),
      .input2     (alu32_input2),
      .shamt      (shamt),
      .func_class (func_class),
      .add_bar_sub(add_bar_sub),
      .logic_func (logic_func),
      .shift_src  (shift_src),
      .shift_func (shift_func),
      .result     (alu32_result),
      .zero       (zero),
      .sign       (sign)
  );

  wire [127:0] alu128_input2;
  always @(*) begin
    case (alu128_src)
      1'b0:    alu128_input2 = reg128_data2;
      1'b1:    alu128_input2 = mul128_result;
      default: alu128_input2 = 128'd0;
    endcase
  end

  wire [127:0] alu128_result;
  wire [ 31:0] alu128_reduction_result;
  alu128 a128 (
      .func_class      (func_class),
      .reduction       (reduction),
      .logic_func      (logic_func[1:0]),
      .add_bar_sub     (add_bar_sub),
      .splat_src       (splat_src),
      .rs_data         (reg32_data1),
      .imm_data        (se_imm),
      .input1          (reg128_data1),
      .input2          (alu128_input2),
      .result          (alu128_result),
      .reduction_result(alu128_reduction_result)
  );


  wire [127:0] vector_result;
  wire [ 31:0] scalar_result;
  data_memory data (
      .clk            (clk),
      .rst            (rst),
      .data_ram_en    (data_ram_en),
      .store_bar_load (store_bar_load),
      .data_addr      (alu32_result[17:0]),
      .vector_input   (reg128_data2),
      .scalar_input   (reg32_data2),
      .load_store_type(load_store_type),
      .vector_result  (vector_result),
      .scalar_result  (scalar_result)
  );

  always @(*) begin
    case (write_back_src)
      3'b000:  write32_data = mul32_result;
      3'b001:  write32_data = reg32_data1;
      3'b010:  write32_data = alu32_result;
      3'b011:  write32_data = scalar_result;
      3'b100:  write32_data = incr_pc;
      3'b101:  write32_data = alu128_reduction_result;
      default: write32_data = 32'd0;
    endcase
  end

  always @(*) begin
    case (write_back_src[1:0])
      2'b00:   write128_data = mul128_result;
      2'b10:   write128_data = alu128_result;
      2'b11:   write128_data = vector_result;
      default: write128_data = 128'd0;
    endcase
  end
endmodule
