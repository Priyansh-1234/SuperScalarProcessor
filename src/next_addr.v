module next_addr (
    input  wire signed [31:0] curr_pc,
    input  wire        [31:0] if_id_pc_plus_4,
    input  wire               decj,
    input  wire               branch,
    input  wire        [15:0] imm,
    input  wire        [23:0] jta,
    input  wire signed [31:0] rs,
    input  wire        [ 1:0] br_type,
    input  wire        [ 1:0] pc_src,
    input  wire               zero,
    input  wire               sign,
    output reg         [31:0] next_pc,
    output wire               redirect_taken
);
  localparam [1:0] BRANCH_IF_ZERO         = 2'b00;
  localparam [1:0] BRANCH_IF_NON_ZERO     = 2'b01;
  localparam [1:0] BRANCH_IF_GREATER      = 2'b10;
  localparam [1:0] BRANCH_IF_LESSER_EQUAL = 2'b11;

  wire [29:0] curr_pc_plus_4 = curr_pc[31:2] + 30'd1;

  reg cond_true;
  always @(*) begin
    case (br_type)
      BRANCH_IF_ZERO:         cond_true = zero;
      BRANCH_IF_NON_ZERO:     cond_true = ~zero;
      BRANCH_IF_GREATER:      cond_true = ~zero & ~sign;
      BRANCH_IF_LESSER_EQUAL: cond_true = zero | sign;
    endcase
  end

  wire [29:0] se_id_imm = {{14{imm[15]}}, imm};
  reg  [29:0] pc_imm;
  always @(*) begin
    if (decj && (rs != 1)) pc_imm = if_id_pc_plus_4[31:2] + se_id_imm;
    else if (branch && cond_true) pc_imm = if_id_pc_plus_4[31:2] + se_id_imm;
    else pc_imm = curr_pc_plus_4;
  end

  wire [29:0] pc_jta = {if_id_pc_plus_4[31:26], jta};
  wire [29:0] pc_rs = rs[31:2];

  localparam [1:0] CHOOSE_IMM = 2'b00;
  localparam [1:0] CHOOSE_JTA = 2'b01;
  localparam [1:0] CHOOSE_RS  = 2'b10;
  always @(*) begin
    case (pc_src)
      CHOOSE_IMM: next_pc = {pc_imm, 2'b00};
      CHOOSE_JTA: next_pc = {pc_jta, 2'b00};
      CHOOSE_RS:  next_pc = {pc_rs, 2'b00};
      default:    next_pc = {curr_pc_plus_4, 2'd0};
    endcase
  end

  assign redirect_taken =
    ((pc_src == CHOOSE_JTA) ||
      (pc_src == CHOOSE_RS) ||
      (pc_src == CHOOSE_IMM &&
        ((decj && rs != 32'sd1) ||
          (branch && cond_true)
        )
      )
    );
endmodule
