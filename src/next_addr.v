// Next address module to get next address for the Program counter
// @params:
//      * branch      : whether the current instruction is a branch
//      * zero_flag   : zero_flag of the ALU
//      * sign_flag   : sign_flag of the ALU
//      * imm         : immediate data of the instruction for conditional
//                      branches
//      * jta         : data of the instruction for uncondtional jumps
//      * rs_data     : contents of the rs register
//      * br_type     : Type of conditional branch
//                      - 00: branch if zero
//                      - 01: branch if non zero
//                      - 10: branch if greater
//                      - 11: branch if lesser equal
//      * pc_src      : next_pc's source
//                      - 00: conditional branches and normal instructions
//                      - 01: unconditional jumps to jta
//                      - 10: unconditional jumps to contents of rs
//                      - 11: unassigned
//      * curr_pc     : current value of the pc
//      * incr_pc     : curr_pc + 4 (link return address)
//      * next_pc     : next value of the pc

module next_addr (
    input  wire        branch,
    input  wire        zero_flag,
    input  wire        sign_flag,
    input  wire [15:0] imm,
    input  wire [23:0] jta,
    input  wire [31:0] rs_data,
    input  wire [ 1:0] br_type,
    input  wire [ 1:0] pc_src,
    input  wire [31:0] curr_pc,
    output wire [31:0] incr_pc,
    output reg  [31:0] next_pc
);
  wire [29:0] pc_plus_4 = curr_pc[31:2] + 1;
  reg branch_true;

  always @(*) begin
    case (br_type)
      2'b00:   branch_true = zero_flag;
      2'b01:   branch_true = ~zero_flag;
      2'b10:   branch_true = ~zero_flag & ~sign_flag;
      2'b11:   branch_true = zero_flag | sign_flag;
      default: branch_true = 0;
    endcase
  end

  wire [29:0] se_word_offset = {{14{imm[15]}}, imm};
  wire [29:0] branch_pc = (branch == 1'b1 && branch_true == 1'b1) ? pc_plus_4 + se_word_offset : pc_plus_4;
  wire [29:0] jta_pc = {curr_pc[31:26], jta[23:0]};

  always @(*) begin
    case (pc_src)
      2'b00:   next_pc = {branch_pc, 2'b00};
      2'b01:   next_pc = {jta_pc, 2'b00};
      2'b10:   next_pc = rs_data;
      default: next_pc = 32'd0;
    endcase
  end

  assign incr_pc = {pc_plus_4, 2'b00};
endmodule
