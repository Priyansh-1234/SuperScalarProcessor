module next_addr (
    input  wire [31:0] if_id_pc_plus_4,
    input  wire        id_branch,
    input  wire [15:0] id_imm,
    input  wire [23:0] id_jta,
    input  wire [31:0] rs,
    input  wire [ 1:0] br_type,
    input  wire [ 1:0] pc_src,
    input  wire        zero,
    input  wire        sign,
    output reg  [31:0] next_pc
);
  localparam [1:0] BRANCH_IF_ZERO         = 2'b00;
  localparam [1:0] BRANCH_IF_NON_ZERO     = 2'b01;
  localparam [1:0] BRANCH_IF_GREATER      = 2'b10;
  localparam [1:0] BRANCH_IF_LESSER_EQUAL = 2'b11;

  reg branch_taken;
  always @(*) begin
    case (br_type)
      BRANCH_IF_ZERO:         branch_taken = zero;
      BRANCH_IF_NON_ZERO:     branch_taken = ~zero;
      BRANCH_IF_GREATER:      branch_taken = ~zero && ~sign;
      BRANCH_IF_LESSER_EQUAL: branch_taken = zero || sign;
    endcase
  end

  wire [29:0] se_id_imm = {{14{id_imm[15]}}, id_imm};
  wire [29:0] pc_imm = branch && branch_taken ? if_id_pc_plus_4[31:2] + se_id_imm : if_id_pc_plus_4;

  wire [29:0] pc_jta = {if_id_pc_plus_4[31:26], jta};
  wire [29:0] pc_rs = rs[31:2];

  localparam [1:0] CHOOSE_IMM = 2'b01;
  localparam [1:0] CHOOSE_JTA = 2'b01;
  localparam [1:0] CHOOSE_RS  = 2'b01;
  always @(*) begin
    case (pc_src)
      CHOOSE_IMM: next_pc = {pc_imm, 2'b00};
      CHOOSE_JTA: next_pc = {pc_jta, 2'b00};
      CHOOSE_RS:  next_pc = {pc_rs, 2'b00};
      default:    next_pc = if_id_pc_plus_4;
    endcase
  end
endmodule

// // Next address module to get next address for the Program counter
// // @params:
// //      * branch      : whether the current instruction is a branch
// //      * zero_flag   : zero_flag of the ALU
// //      * sign_flag   : sign_flag of the ALU
// //      * imm         : immediate data of the instruction for conditional
// //                      branches
// //      * jta         : data of the instruction for uncondtional jumps
// //      * rs_data     : contents of the rs register
// //      * br_type     : Type of conditional branch
// //                      - 00: branch if zero
// //                      - 01: branch if non zero
// //                      - 10: branch if greater
// //                      - 11: branch if lesser equal
// //      * pc_src      : next_pc's source
// //                      - 00: conditional branches and normal instructions
// //                      - 01: unconditional jumps to jta
// //                      - 10: unconditional jumps to contents of rs
// //                      - 11: unassigned
// //      * curr_pc     : current value of the pc
// //      * incr_pc     : curr_pc + 4 (link return address)
// //      * next_pc     : next value of the pc
// 
// module next_addr (
//     input  wire        branch,
//     input  wire        zero_flag,
//     input  wire        sign_flag,
//     input  wire [15:0] imm,
//     input  wire [23:0] jta,
//     input  wire [31:0] rs_data,
//     input  wire [ 1:0] br_type,
//     input  wire [ 1:0] pc_src,
//     input  wire [31:0] curr_pc,
//     output wire [31:0] incr_pc,
//     output reg  [31:0] next_pc
// );
//   wire [29:0] pc_plus_4 = curr_pc[31:2] + 1;
//   reg branch_true;
// 
//   always @(*) begin
//     case (br_type)
//       2'b00:   branch_true = zero_flag;
//       2'b01:   branch_true = ~zero_flag;
//       2'b10:   branch_true = ~zero_flag & ~sign_flag;
//       2'b11:   branch_true = zero_flag | sign_flag;
//       default: branch_true = 0;
//     endcase
//   end
// 
//   wire [29:0] se_word_offset = {{14{imm[15]}}, imm};
//   wire [29:0] branch_pc = (branch == 1'b1 && branch_true == 1'b1) ? pc_plus_4 + se_word_offset : pc_plus_4;
//   wire [29:0] jta_pc = {curr_pc[31:26], jta[23:0]};
// 
//   always @(*) begin
//     case (pc_src)
//       2'b00:   next_pc = {branch_pc, 2'b00};
//       2'b01:   next_pc = {jta_pc, 2'b00};
//       2'b10:   next_pc = rs_data;
//       default: next_pc = 32'd0;
//     endcase
//   end
// 
//   assign incr_pc = {pc_plus_4, 2'b00};
// endmodule
