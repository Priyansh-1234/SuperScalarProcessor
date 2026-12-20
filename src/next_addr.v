// Next-address logic with IF-stage branch prediction and ID-stage misprediction recovery
// Resolves ID-stage branches/jumps (conditional branches, decj rs != 1 loops,
// JTA jumps, and register jumps), compares against the prediction made in IF,
// redirects PC (and asserts branch_mispredicted) on misprediction, and otherwise
// follows the IF-stage branch predictor or sequential curr_pc + 4.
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
//      * if_pred_taken  : IF-stage branch predictor taken flag
//      * if_pred_target : IF-stage branch predictor target PC
//      * id_pred_taken  : latched prediction direction for instruction in ID
//      * id_pred_target : latched predicted target PC for instruction in ID
//      * actual_taken   : resolved taken/not-taken outcome in ID (for predictor update)
//      * actual_target  : resolved target PC in ID (for predictor update)
//      * next_pc        : selected next program counter
//      * branch_mispredicted : 1 when ID detects a misprediction and must flush IF/ID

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
    input  wire               if_pred_taken,
    input  wire        [31:0] if_pred_target,
    input  wire               id_pred_taken,
    input  wire        [31:0] id_pred_target,
    output wire               actual_taken,
    output wire        [31:0] actual_target,
    output reg         [31:0] next_pc,
    output wire               branch_mispredicted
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

  wire [29:0] imm_target = if_id_pc_plus_4[31:2] + se_id_imm;
  wire [29:0] pc_jta = {if_id_pc_plus_4[31:26], jta};
  wire [29:0] pc_rs = rs[31:2];

  localparam [1:0] CHOOSE_IMM = 2'b00;
  localparam [1:0] CHOOSE_JTA = 2'b01;
  localparam [1:0] CHOOSE_RS  = 2'b10;

  assign actual_taken =
    ((pc_src == CHOOSE_JTA) ||
      (pc_src == CHOOSE_RS) ||
      (pc_src == CHOOSE_IMM && take_imm_branch)
    );

  reg [29:0] actual_target_word;
  always @(*) begin
    case (pc_src)
      CHOOSE_JTA: actual_target_word = pc_jta;
      CHOOSE_RS:  actual_target_word = pc_rs;
      default:    actual_target_word = imm_target;
    endcase
  end
  assign actual_target = {actual_target_word, 2'b00};

  wire mispredict_dir = (actual_taken != id_pred_taken);
  wire mispredict_target = actual_taken && id_pred_taken &&
                           (actual_target_word != id_pred_target[31:2]);
  assign branch_mispredicted = mispredict_dir || mispredict_target;

  always @(*) begin
    if (branch_mispredicted) begin
      next_pc = actual_taken ? actual_target : if_id_pc_plus_4;
    end else if (if_pred_taken) begin
      next_pc = {if_pred_target[31:2], 2'b00};
    end else begin
      next_pc = {curr_pc_plus_4, 2'b00};
    end
  end
endmodule
