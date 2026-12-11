// SIMD ALU for 128 bit data (4 lanes of 32 bit data)
// Made with 4 sub ALUs plus a dedicated reduction Stage-2 sub ALU in MEM
// supports:
//      * Add, Sub, And, Or, Xor, Nor, Splat, Valign
//      * Reds: Reduction with Sum
//      * Reda: Reduction with And
//      * Redo: Reduction with Or
//      * Redx: Reduction with Xor
// Note: Redn doesn't exist as Nor isn't associative
//
// @params:
//      * clk               : system clock (latches Stage-1 reduction pairs on EX -> MEM)
//      * rst               : asynchronous active-high reset
//      * stall_ex          : stalls EX stage (prevents overwriting Stage-1 reduction registers)
//      * func_class        : Type of function the ALU has to perform
//                           - 00: Splat
//                           - 01: Valign
//                           - 10: Arithmetic
//                           - 11: Logical
//      * ex_reduction      : 1 when EX instruction is a vector reduction (Stage 1)
//      * logic_func        : Type of logic function
//      * add_bar_sub       : Whether to add or subtract
//      * splat_src         : Selects the source from where to splat from
//                            - 0: immediate data
//                            - 1: data from register rs
//      * rs_data           : data in the rs register
//      * imm_data          : sign-extended immediate data
//      * shamt             : word alignment (0..3) for valign instruction
//      * input1            : first input to the ALU
//      * input2            : second input to the ALU
//      * result            : EX-stage 128-bit vector result
//      * reduction_result  : MEM-stage 32-bit Stage-2 reduction result

module alu128 (
    input  wire                clk,
    input  wire                rst,
    input  wire                stall_ex,
    input  wire        [  1:0] func_class,
    input  wire                ex_reduction,
    input  wire        [  1:0] logic_func,
    input  wire                add_bar_sub,
    input  wire                splat_src,
    input  wire signed [ 31:0] rs_data,
    input  wire signed [ 31:0] imm_data,
    input  wire        [  1:0] shamt,
    input  wire signed [127:0] input1,
    input  wire signed [127:0] input2,
    output wire signed [127:0] result,
    output wire signed [ 31:0] reduction_result
);
  wire [31:0] sub_input1      [3:0];
  wire [31:0] sub_input2      [3:0];
  wire [31:0] sub_result      [3:0];

  reg  [ 1:0] func_class_reg;
  reg  [ 1:0] logic_func_reg;
  reg         add_bar_sub_reg;
  reg  [31:0] reduction_pair1;
  reg  [31:0] reduction_pair2;

  always @(posedge clk or posedge rst) begin
    if (rst) begin
      func_class_reg  <= 2'b00;
      logic_func_reg  <= 2'b00;
      add_bar_sub_reg <= 1'b0;
      reduction_pair1 <= 32'd0;
      reduction_pair2 <= 32'd0;
    end else if (!stall_ex && ex_reduction) begin
      func_class_reg  <= func_class;
      logic_func_reg  <= logic_func;
      add_bar_sub_reg <= add_bar_sub;
      reduction_pair1 <= sub_result[0];
      reduction_pair2 <= sub_result[2];
    end
  end

  assign sub_input1[0] = input1[127:96];
  assign sub_input1[1] = input1[95:64];
  assign sub_input1[2] = input1[63:32];
  assign sub_input1[3] = input1[31:0];

  assign sub_input2[0] = ex_reduction ? input1[95:64] : input2[127:96];
  assign sub_input2[1] = input2[95:64];
  assign sub_input2[2] = ex_reduction ? input1[31:0] : input2[63:32];
  assign sub_input2[3] = input2[31:0];

  assign result        = {sub_result[0], sub_result[1], sub_result[2], sub_result[3]};
  subalu red_alu (
      .func_class (func_class_reg),
      .logic_func (logic_func_reg),
      .add_bar_sub(add_bar_sub_reg),
      .splat_src  (1'b0),
      .rs_data    (32'd0),
      .imm_data   (32'd0),
      .valign_data(32'd0),
      .input1     (reduction_pair1),
      .input2     (reduction_pair2),
      .result     (reduction_result)
  );

  wire [31:0] words[6:0];
  assign {words[6], words[5], words[4], words[3], words[2], words[1], words[0]} = {
    input2[95:0], input1
  };
  genvar index;
  generate
    for (index = 0; index < 4; index = index + 1) begin : gen_sub_alus

      reg [31:0] valign_data;
      always @(*) begin
        case (shamt)
          2'b00:   valign_data = words[3-index];
          2'b01:   valign_data = words[4-index];
          2'b10:   valign_data = words[5-index];
          2'b11:   valign_data = words[6-index];
          default: valign_data = 32'd0;
        endcase
      end

      subalu salu (
          .func_class (func_class),
          .logic_func (logic_func),
          .add_bar_sub(add_bar_sub),
          .splat_src  (splat_src),
          .rs_data    (rs_data),
          .imm_data   (imm_data),
          .valign_data(valign_data),
          .input1     (sub_input1[index]),
          .input2     (sub_input2[index]),
          .result     (sub_result[index])
      );
    end
  endgenerate
endmodule
