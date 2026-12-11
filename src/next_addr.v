// Next-address logic for sequential fetch and ID-stage branches/jumps
// Computes the next PC in IF/ID (handling sequential curr_pc+4, conditional
// branches, decj rs != 1 loops, JTA jumps, and register jumps) and signals
// redirect_taken when control flow diverges from curr_pc + 4.
//
// @params:
//      * curr_pc        : current IF-stage program counter
//      * if_id_pc_plus_4: PC + 4 of the instruction currently in ID
//      * decj           : 1 if ID instruction is decj (branch when rs != 1)
//      * branch         : 1 if ID instruction is a conditional branch (bz..bl)
//      * imm            : 16-bit signed word branch offset
//      * jta            : 24-bit jump target word address
//      * rs             : forwarded 32-bit scalar rs value for jr
//      * rs_neq1        : precomputed (rs != 1) flag for decj
//      * br_type        : branch condition code (00: Z, 01: ~Z, 10: ~Z&~N, 11: Z|N)
//      * pc_src         : next PC source (00: branch/seq, 01: JTA, 10: rs)
//      * zero           : current ALU zero flag (combinational or latched)
//      * sign           : current ALU sign flag (combinational or latched)
//      * next_pc        : selected next program counter
//      * redirect_taken : 1 when next_pc redirects away from sequential fetch

module next_addr (
    input  wire signed [31:0] curr_pc,
    input  wire        [31:0] if_id_pc_plus_4,
    input  wire               decj,
    input  wire               branch,
    input  wire        [15:0] imm,
    input  wire        [23:0] jta,
    input  wire signed [31:0] rs,
    input  wire               rs_neq1,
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
  wire take_imm_branch = (decj && rs_neq1) || (branch && cond_true);
  reg [29:0] pc_imm;
  always @(*) begin
    if (take_imm_branch) pc_imm = if_id_pc_plus_4[31:2] + se_id_imm;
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
      (pc_src == CHOOSE_IMM && take_imm_branch)
    );
endmodule
