// Combinational 32-bit ALU
// Supports:
//      * arithmetic  : add, sub, cmp
//      * logical     : and, or, xor, nor, not
//      * shift       : sll, srl, sra, sllv, srlv, srav
//      * right pad   : lui
//
// @params:
//      * input1      : first input to the ALU
//      * input2      : second input to the ALU
//      * shamt       : shift amount
//      * func_class  : type of ALU function (00: padder, 01: shifter, 10: adder, 11: logic)
//      * add_bar_sub : instruction uses add (0) or subtract (1)
//      * logic_func  : logical function
//      * shift_src   : source for shifting (0: shamt, 1: input2[4:0])
//      * shift_func  : type of shift function
//      * result      : result of the 32 bit ALU
//      * zero        : combinational zero flag derived from adder_result
//      * sign        : combinational sign flag (MSB of adder_result)

module alu32 (
    //     input  wire               clk,
    //     input  wire               rst,
    //     input  wire               arithmetic,
    input  wire signed [31:0] input1,
    input  wire signed [31:0] input2,
    input  wire        [ 4:0] shamt,
    input  wire        [ 1:0] func_class,
    input  wire               add_bar_sub,
    input  wire        [ 2:0] logic_func,
    input  wire               shift_src,
    input  wire        [ 1:0] shift_func,
    output reg signed  [31:0] result,
    output wire               zero,
    output wire               sign
);
  wire signed [31:0] padder_result;
  padder32 p (
      .imm   (input2[15:0]),
      .result(padder_result)
  );

  wire signed [31:0] shifter_result;
  shifter32 s (
      .input1    (input1),
      .input2    (input2[4:0]),
      .shamt     (shamt),
      .shift_src (shift_src),
      .shift_func(shift_func),
      .result    (shifter_result)
  );

  wire signed [31:0] adder_result;
  adder32 a (
      .input1     (input1),
      .input2     (input2),
      .add_bar_sub(add_bar_sub),
      .result     (adder_result)
  );

  wire signed [31:0] logic_result;
  logic_unit32 lu (
      .input1    (input1),
      .input2    (input2),
      .logic_func(logic_func),
      .result    (logic_result)
  );

  always @(*) begin
    case (func_class)
      2'b00:   result = padder_result;
      2'b01:   result = shifter_result;
      2'b10:   result = adder_result;
      2'b11:   result = logic_result;
      default: result = 32'sb0;
    endcase
  end

  assign zero = ~|(adder_result);
  assign sign = adder_result[31];
//   flags f (
//       .clk       (clk),
//       .rst       (rst),
//       .alu_result(adder_result),
//       .arithmetic(arithmetic),
//       .zero      (zero),
//       .sign      (sign)
//   );
endmodule
