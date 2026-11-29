// Logic unit for 32 bit ALU
// @params:
//    * input1      : first input to the logic unit
//    * input2      : second input to the logic unit
//    * logic_func  : logic function to be used
//                  - 000: And
//                  - 001: Or
//                  - 010: Xor
//                  - 011: Nor
//                  - 100: Not
//    * result      : result of the logic unit

module logic_unit32 (
    input  wire        [31:0] input1,
    input  wire        [31:0] input2,
    input  wire        [ 2:0] logic_func,
    output wire signed [31:0] result
);
  always @(*) begin
    case (logic_func)
      3'b000:  result = input1 & input2;
      3'b001:  result = input1 | input2;
      3'b010:  result = input1 ^ input2;
      3'b011:  result = ~(input1 | input2);
      3'b100:  result = ~input1;
      default: result = 32'b0;
    endcase
  end
endmodule
