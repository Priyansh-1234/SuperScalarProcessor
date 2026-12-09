module processor_datapath (
    input wire clk,
    input wire rst,

    input wire pc_en,

    output wire [31:0] if_id_inst,
    output wire        redirect_taken,
    input  wire [ 2:0] id_rs_src,
    input  wire        id_decj,
    input  wire        id_branch,
    input  wire [ 1:0] br_type,
    input  wire [ 1:0] pc_src,

    input wire stall_if,
    input wire stall_id,
    input wire flush_if_id,

    input wire [1:0] wb_write_src,
    input wire [1:0] incr_type,
    input wire       incr_en,
    input wire       wb_write32_en,
    input wire       wb_write128_en,

    output reg [31:0] id_ex_inst,

    input wire mac,
    input wire [2:0] alu32_src,
    input wire alu128_src,

    input wire [2:0] ex_rs_src,
    input wire [2:0] ex_rt_src,
    input wire [2:0] ex_rd_src,
    input wire [1:0] ex_vs_src,
    input wire [1:0] ex_vt_src,
    input wire [1:0] ex_vd_src,

    input  wire mul32_start,
    output wire mul32_busy,
    output wire mul32_done,

    input  wire mul128_start,
    output wire mul128_busy,
    output wire mul128_done,

    input wire [1:0] func_class,
    input wire       add_bar_sub,
    input wire [2:0] logic_func,
    input wire       shift_src,
    input wire [1:0] shift_func,

    input wire reduction,
    input wire splat_src,

    input wire [1:0] cmov_type,

    output reg  [31:0] ex_mem_inst,
    input  wire        stall_ex,
    input  wire [ 3:0] ex_mem_result32_src,
    input  wire        ex_mem_result128_src,
    input  wire        arithmetic,
    output wire        zero,
    output wire        sign,

    input wire       data_ram_en,
    input wire       store_bar_load,
    input wire [1:0] load_store_type,

    output reg  [31:0] mem_wb_inst,
    input  wire        stall_mem,
    input  wire        mem_wb_result32_src,
    input  wire        mem_wb_result128_src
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
      .br_type        (br_type),
      .pc_src         (pc_src),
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
  localparam [1:0] R_TYPE = 2'b00;
  localparam [1:0] I_TYPE = 2'b01;
  localparam [1:0] J_TYPE = 2'b10;
  localparam [1:0] AUTO_INCR = 2'b11;
  always @(*) begin
    case (wb_write_src)
      R_TYPE:    wb_write_addr = wb_rd_addr;
      I_TYPE:    wb_write_addr = wb_rt_addr;
      J_TYPE:    wb_write_addr = 4'd15;
      AUTO_INCR: wb_write_addr = wb_rs_addr;
      default:   wb_write_addr = 4'd0;
    endcase
  end

  reg  [31:0] mem_wb_incr;
  wire [ 3:0] incr_addr = wb_rs_addr;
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
      .incr_en   (incr_en),
      .rs_data   (rs_data),
      .rt_data   (rt_data),
      .rd_data   (rd_data)
  );

  wire [1:0] vs_addr = rs_addr[1:0];
  wire [1:0] vt_addr = rt_addr[1:0];
  wire [1:0] vd_addr = rd_addr[1:0];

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

  reg [ 31:0] ex_rs;
  reg [ 31:0] ex_rt;
  reg [ 31:0] ex_rd;
  reg [127:0] ex_vs;
  reg [127:0] ex_vt;
  reg [127:0] ex_vd;

  localparam [2:0] FWD_ID       = 3'b000;
  localparam [2:0] FWD_EX       = 3'b001;
  localparam [2:0] FWD_MEM      = 3'b010;
  localparam [2:0] FWD_EX_INCR  = 3'b011;
  localparam [2:0] FWD_MEM_INCR = 3'b100;

  reg [127:0] ex_mem_result128;
  reg [127:0] wb_result128;
  always @(*) begin
    case (ex_rs_src)
      FWD_ID:       ex_rs = id_ex_rs;
      FWD_EX:       ex_rs = ex_mem_result32;
      FWD_MEM:      ex_rs = wb_result32;
      FWD_EX_INCR:  ex_rs = ex_mem_incr;
      FWD_MEM_INCR: ex_rs = mem_wb_incr;
      default:      ex_rs = 32'd0;
    endcase
    case (ex_rt_src)
      FWD_ID:       ex_rt = id_ex_rt;
      FWD_EX:       ex_rt = ex_mem_result32;
      FWD_MEM:      ex_rt = wb_result32;
      FWD_EX_INCR:  ex_rt = ex_mem_incr;
      FWD_MEM_INCR: ex_rt = mem_wb_incr;
      default:      ex_rt = 32'd0;
    endcase
    case (ex_rd_src)
      FWD_ID:       ex_rd = id_ex_rd;
      FWD_EX:       ex_rd = ex_mem_result32;
      FWD_MEM:      ex_rd = wb_result32;
      FWD_EX_INCR:  ex_rd = ex_mem_incr;
      FWD_MEM_INCR: ex_rd = mem_wb_incr;
      default:      ex_rd = 32'd0;
    endcase
    case (ex_vs_src)
      FWD_ID:  ex_vs = id_ex_vs;
      FWD_EX:  ex_vs = ex_mem_result128;
      FWD_MEM: ex_vs = wb_result128;
      default: ex_vs = 128'd0;
    endcase
    case (ex_vt_src)
      FWD_ID:  ex_vt = id_ex_vt;
      FWD_EX:  ex_vt = ex_mem_result128;
      FWD_MEM: ex_vt = wb_result128;
      default: ex_vt = 128'd0;
    endcase
    case (ex_vd_src)
      FWD_ID:  ex_vd = id_ex_vd;
      FWD_EX:  ex_vd = ex_mem_result128;
      FWD_MEM: ex_vd = wb_result128;
      default: ex_vd = 128'd0;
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
      .start       (mul32_start & ~mul32_computing),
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
      .start       (mul128_start & ~mul128_computing),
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
    case (mac)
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
    case (alu32_src)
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
      .func_class (func_class),
      .add_bar_sub(add_bar_sub),
      .logic_func (logic_func),
      .shift_src  (shift_src),
      .shift_func (shift_func),
      .result     (alu32_result),
      .zero       (zero_flag),
      .sign       (sign_flag)
  );

  reg [127:0] alu128_input1;
  reg [127:0] alu128_input2;

  always @(*) begin
    case (mac)
      1'b0:    alu128_input1 = ex_vs;
      1'b1:    alu128_input1 = ex_vd;
      default: alu128_input1 = 128'd0;
    endcase
  end

  localparam FROM_VT  = 1'b0;
  localparam FROM_MUL = 1'b1;
  always @(*) begin
    case (alu128_src)
      FROM_VT:  alu128_input2 = ex_vt;
      FROM_MUL: alu128_input2 = mul128_result;
      default:  alu128_input2 = 128'd0;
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
    case (incr_type)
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
    case (cmov_type)
      MOV_ZERO:         cmov_cond = zero;
      MOV_NON_ZERO:     cmov_cond = ~zero;
      MOV_GREATER:      cmov_cond = ~zero & ~sign;
      MOV_LESSER_EQUAL: cmov_cond = zero | sign;
      default:          cmov_cond = 1'b0;
    endcase
  end

  reg [ 31:0] ex_mem_data32;
  reg [127:0] ex_mem_data128;
  reg [ 31:0] ex_mem_incr;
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
      if (!stall_ex && arithmetic) begin
        ex_mem_zero_reg <= zero_flag;
        ex_mem_sign_reg <= sign_flag;
      end
    end
  end

  assign zero = arithmetic ? zero_flag : ex_mem_zero_reg;
  assign sign = arithmetic ? sign_flag : ex_mem_sign_reg;

  wire [ 31:0] mem_data32;
  wire [127:0] mem_data128;
  data_memory data_mem (
      .clk            (clk),
      .rst            (rst),
      .stall_mem      (stall_mem),
      .data_ram_en    (data_ram_en),
      .store_bar_load (store_bar_load),
      .load_store_type(load_store_type),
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
    case (mem_wb_result32_src)
      MEM_EX:  wb_result32 = mem_wb_alu_result32;
      MEM_RAM: wb_result32 = mem_data32;
      default: wb_result32 = 32'd0;
    endcase
    case (mem_wb_result128_src)
      MEM_EX:  wb_result128 = mem_wb_alu_result128;
      MEM_RAM: wb_result128 = mem_data128;
      default: wb_result128 = 128'd0;
    endcase
  end

  assign wb_rs_addr = mem_wb_inst[23:20];
  assign wb_rt_addr = mem_wb_inst[19:16];
  assign wb_rd_addr = mem_wb_inst[15:12];
endmodule
