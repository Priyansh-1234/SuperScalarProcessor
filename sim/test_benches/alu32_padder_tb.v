`timescale 1ns / 1ps
// Testbench for checking the functionality of the ALU
// Testcases are generated as I couldn't sit here and think of numbers
// Rest all is handwritten

module alu32_padder_tb;
  reg clk, rst, arithmetic, add_bar_sub, shift_src;
  reg signed [31:0] input1;
  reg signed [31:0] input2;
  reg [4:0] shamt;
  reg [1:0] func_class;
  reg [2:0] logic_func;
  reg [1:0] shift_func;

  wire [31:0] result;
  wire zero, sign;
  alu32 uut (
      .clk        (clk),
      .rst        (rst),
      .arithmetic (arithmetic),
      .input1     (input1),
      .input2     (input2),
      .shamt      (shamt),
      .func_class (func_class),
      .add_bar_sub(add_bar_sub),
      .logic_func (logic_func),
      .shift_src  (shift_src),
      .shift_func (shift_func),
      .result     (result),
      .zero       (zero),
      .sign       (sign)
  );

  integer test_pass_count = 0;
  integer test_fail_count = 0;

  initial begin
    clk = 1'b0;
    rst = 1'b0;
    arithmetic = 1'b0;
    input1 = 32'sd0;
    input2 = 32'sd0;
    shamt = 5'd0;
    func_class = 2'd0;
    add_bar_sub = 1'b0;
    logic_func = 3'd0;
    shift_src = 1'b0;
    shift_func = 2'b0;
  end

  always #5 clk = ~clk;

  // Task for testing padding
  // padding requires:
  //      * arithmetic = 1'b0;
  //      * input2
  //      * func_class = 2'b00
  task padder_test;
    input signed [31:0] a;
    input signed [31:0] expected;
    begin
      @(negedge clk);
      arithmetic = 1'b0;
      input2 = a;
      func_class = 2'b00;
      @(posedge clk);
      if (result === expected) begin
        $display("[PASS]: %d << 16 = %d", a, expected);
        test_pass_count = test_pass_count + 1;
      end else begin
        $error("[FAIL]: %d << 16 = %d not %d", a, expected, result);
        test_fail_count = test_fail_count + 1;
      end
    end
  endtask

  initial begin
    $dumpfile("alu32_padder.vcd");
    $dumpvars(0, alu32_padder_tb);

    rst = 1'b1;
    #50;
    rst = 1'b0;
    #50;

    // Padder tests
    // Basic and zero cases
    padder_test(32'h0000_0000, 32'h0000_0000);
    padder_test(32'h0000_1234, 32'h1234_0000);
    padder_test(32'h0000_DEAD, 32'hDEAD_0000);
    padder_test(32'h0000_FFFF, 32'hFFFF_0000);

    // Boundary bit positions (LSB, bit 15 -> MSB, bit 16 -> shifted out)
    padder_test(32'h0000_0001, 32'h0001_0000);
    padder_test(32'h0000_8000, 32'h8000_0000);  // Bit 15 moves to sign bit
    padder_test(32'h0000_7FFF, 32'h7FFF_0000);
    padder_test(32'h0001_0000, 32'h0000_0000);  // Bit 16 discarded

    // Upper 16 bits non-zero (verifies upper half is cleanly truncated)
    padder_test(32'hFFFF_0000, 32'h0000_0000);
    padder_test(32'hFFFF_FFFF, 32'hFFFF_0000);
    padder_test(32'h1234_5678, 32'h5678_0000);
    padder_test(32'h8000_0001, 32'h0001_0000);

    // Alternating bit patterns
    padder_test(32'hAAAA_5555, 32'h5555_0000);
    padder_test(32'h5555_AAAA, 32'hAAAA_0000);
    if (test_fail_count != 0) begin
      $error("xx %d tests FAILED xx", test_fail_count);
    end else begin
      $display("-- All tests PASSED -- ");
    end
    $finish;
  end
endmodule

