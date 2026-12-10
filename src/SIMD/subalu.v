// A 32 bit Sub ALU for the SIMD ALU
// Supports
//      * Splat, Valign, Add, Sub, And, Or, Xor, Nor
//
// @params:
//      * func_class    : Type of function the ALU has to perform
//                       - 00: Splat
//                       - 01: Valign
//                       - 10: Arithmetic
//                       - 11: Logical
//      * logic_func    : Type of logic function
//      * add_bar_sub   : Whether to add or subtract
//      * splat_src     : Selects the source from where to splat from
//                        - 0: immediate data
//                        - 1: data from register rs
//      * rs_data       : data in the rs register
//      * imm_data      : data available in the immediate register
//      * valign_data   : word for valign instruction
//      * input1        : first input to the ALU
//      * input2        : second input to the ALU
//      * result        : result of the sub ALU

module subalu (
    input  wire        [ 1:0] func_class,
    input  wire        [ 1:0] logic_func,
    input  wire               add_bar_sub,
    input  wire               splat_src,
    input  wire signed [31:0] rs_data,
    input  wire signed [31:0] imm_data,
    input  wire signed [31:0] valign_data,
    input  wire signed [31:0] input1,
    input  wire signed [31:0] input2,
    output reg signed  [31:0] result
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
      .logic_func({1'b0, logic_func[1:0]}),
      .result    (logic_result)
  );

  wire signed [31:0] splat_result = (splat_src == 1'b1) ? rs_data : imm_data;

  always @(*) begin
    case (func_class)
      2'b00:   result = splat_result;
      2'b01:   result = valign_data;
      2'b10:   result = adder_result;
      2'b11:   result = logic_result;
      default: result = 32'd0;
    endcase
  end
endmodule
