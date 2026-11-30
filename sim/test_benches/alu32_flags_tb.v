`timescale 1ns / 1ps
// Testbench for checking the functionality of the ALU
// Testcases are generated as I couldn't sit here and think of numbers
// Rest all is handwritten

module alu32_flags_tb;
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

  // Task for testing flags setup
  // flags requires:
  //      * arithmetic = 1'b1;
  //      * input1
  //      * input2
  //      * func_class = 2'b10
  //      * add_bar_sub
  task flags_test;
    input add_or_sub;
    input signed [31:0] a;
    input signed [31:0] b;
    input signed [31:0] expected;
    input zero_exp;
    input sign_exp;
    begin
      @(negedge clk);
      arithmetic = 1'b1;
      input1 = a;
      input2 = b;
      func_class = 2'b10;
      add_bar_sub = add_or_sub;
      @(posedge clk);
      #10; // Wait 1 clock cycle for the NBA to finish
      if (zero === zero_exp && sign == sign_exp) begin
        $display("[PASS]: flags match");
        test_pass_count = test_pass_count + 1;
      end else begin
        $error(
            "[FAIL]: flags don't match for %d %s %d = %d\n zero = %d zero_exp = %d\n sign = %d sign_exp = %d",
            a, add_or_sub == 1'b0 ? "+" : "-", b, expected, zero, zero_exp, sign, sign_exp);
        test_fail_count = test_fail_count + 1;
      end
    end
  endtask

  initial begin
    $dumpfile("alu32_flags.vcd");
    $dumpvars(0, alu32_flags_tb);

    rst = 1'b1;
    #50;
    rst = 1'b0;
    #50;

    // Flags setup tests
    // ADD (1'b0) - Positive non-zero results (zero = 0, sign = 0)
    flags_test(1'b0, 32'sd3, 32'sd2, 32'sd5, 1'b0, 1'b0);
    flags_test(1'b0, 32'sd0, 32'sd1, 32'sd1, 1'b0, 1'b0);
    flags_test(1'b0, -32'sd5, 32'sd10, 32'sd5, 1'b0, 1'b0);
    flags_test(1'b0, 32'sh8000_0000, -32'sd1, 32'sh7FFF_FFFF, 1'b0,
               1'b0);  // Negative overflow clears sign

    // ADD (1'b0) - Zero results (zero = 1, sign = 0)
    flags_test(1'b0, 32'sd0, 32'sd0, 32'sd0, 1'b1, 1'b0);
    flags_test(1'b0, 32'sd42, -32'sd42, 32'sd0, 1'b1, 1'b0);
    flags_test(1'b0, 32'shFFFF_FFFF, 32'sd1, 32'sd0, 1'b1, 1'b0);  // Wrap-around to zero
    flags_test(1'b0, 32'sh8000_0000, 32'sh8000_0000, 32'sd0, 1'b1,
               1'b0);  // INT_MIN + INT_MIN wraps to zero

    // ADD (1'b0) - Negative / MSB-set results (zero = 0, sign = 1)
    flags_test(1'b0, -32'sd5, 32'sd2, -32'sd3, 1'b0, 1'b1);
    flags_test(1'b0, 32'sd0, -32'sd1, -32'sd1, 1'b0, 1'b1);
    flags_test(1'b0, -32'sd10, -32'sd20, -32'sd30, 1'b0, 1'b1);
    flags_test(1'b0, 32'sh7FFF_FFFF, 32'sd1, 32'sh8000_0000, 1'b0,
               1'b1);  // Positive overflow sets sign

    // SUB (1'b1) - Positive non-zero results (zero = 0, sign = 0)
    flags_test(1'b1, 32'sd5, 32'sd2, 32'sd3, 1'b0, 1'b0);
    flags_test(1'b1, 32'sd1, 32'sd0, 32'sd1, 1'b0, 1'b0);
    flags_test(1'b1, -32'sd3, -32'sd5, 32'sd2, 1'b0, 1'b0);
    flags_test(1'b1, 32'sh8000_0000, 32'sd1, 32'sh7FFF_FFFF, 1'b0,
               1'b0);  // Negative overflow clears sign

    // SUB (1'b1) - Zero results (zero = 1, sign = 0)
    flags_test(1'b1, 32'sd0, 32'sd0, 32'sd0, 1'b1, 1'b0);
    flags_test(1'b1, 32'sd12345, 32'sd12345, 32'sd0, 1'b1, 1'b0);
    flags_test(1'b1, -32'sd12345, -32'sd12345, 32'sd0, 1'b1, 1'b0);
    flags_test(1'b1, 32'sh8000_0000, 32'sh8000_0000, 32'sd0, 1'b1, 1'b0);  // INT_MIN - INT_MIN = 0

    // SUB (1'b1) - Negative / MSB-set results (zero = 0, sign = 1)
    flags_test(1'b1, 32'sd2, 32'sd5, -32'sd3, 1'b0, 1'b1);
    flags_test(1'b1, 32'sd0, 32'sd1, -32'sd1, 1'b0, 1'b1);
    flags_test(1'b1, 32'sh7FFF_FFFF, -32'sd1, 32'sh8000_0000, 1'b0,
               1'b1);  // Positive overflow sets sign
    flags_test(1'b1, 32'sd0, 32'sh8000_0000, 32'sh8000_0000, 1'b0,
               1'b1);  // 0 - INT_MIN wraps to INT_MIN

    if (test_fail_count != 0) begin
      $error("xx %d tests FAILED xx", test_fail_count);
    end else begin
      $display("-- All tests PASSED -- ");
    end
    $finish;
  end
endmodule
