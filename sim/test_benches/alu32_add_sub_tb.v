`timescale 1ns / 1ps
// Testbench for checking the functionality of the ALU
// Testcases are generated as I couldn't sit here and think of numbers
// Rest all is handwritten

module alu32_add_sub_tb;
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

  // Task for testing addition
  // add requires:
  //      * arithmetic = 1'b1;
  //      * input1
  //      * input2
  //      * func_class = 2'b10
  //      * add_bar_sub = 1'b0;
  task add_test;
    input signed [31:0] a;
    input signed [31:0] b;
    input signed [31:0] expected;
    begin
      @(negedge clk);
      arithmetic = 1'b1;
      input1 = a;
      input2 = b;
      func_class = 2'b10;
      add_bar_sub = 1'b0;
      @(posedge clk);
      if (result === expected) begin
        $display("[PASS]: %d + %d = %d", a, b, expected);
        test_pass_count = test_pass_count + 1;
      end else begin
        $error("[FAIL]: %d + %d = %d not %d", a, b, expected, result);
        test_fail_count = test_fail_count + 1;
      end
    end
  endtask

  // Task for testing subtraction
  // sub requires:
  //      * arithmetic = 1'b1;
  //      * input1
  //      * input2
  //      * func_class = 2'b10
  //      * add_bar_sub = 1'b1;
  task sub_test;
    input signed [31:0] a;
    input signed [31:0] b;
    input signed [31:0] expected;
    begin
      @(negedge clk);
      arithmetic = 1'b1;
      input1 = a;
      input2 = b;
      func_class = 2'b10;
      add_bar_sub = 1'b1;
      @(posedge clk);
      if (result === expected) begin
        $display("[PASS]: %d - %d = %d", a, b, expected);
        test_pass_count = test_pass_count + 1;
      end else begin
        $error("[FAIL]: %d - %d = %d not %d", a, b, expected, result);
        test_fail_count = test_fail_count + 1;
      end
    end
  endtask

  initial begin
    $dumpfile("alu32_add_sub.vcd");
    $dumpvars(0, alu32_add_sub_tb);

    rst = 1'b1;
    #50;
    rst = 1'b0;
    #50;

    // Addition tests
    // Basic & Zero Cases
    add_test(32'sd0, 32'sd0, 32'sd0);
    add_test(32'sd1, 32'sd2, 32'sd3);
    add_test(32'sd42, 32'sd0, 32'sd42);
    add_test(-32'sd42, 32'sd0, -32'sd42);

    // Signed & Negative Cases
    add_test(-32'sd10, -32'sd25, -32'sd35);
    add_test(32'sd50, -32'sd20, 32'sd30);
    add_test(32'sd20, -32'sd50, -32'sd30);
    add_test(32'sd12345, -32'sd12345, 32'sd0);
    add_test(-32'sd1, -32'sd1, -32'sd2);

    // Carry Propagation & Boundary Cases
    add_test(32'sd65535, 32'sd1, 32'sd65536);  // 16-bit ripple carry
    add_test(32'sd2147483647, 32'sd0, 32'sd2147483647);  // MAX_INT + 0
    add_test(32'sd2147483647, -32'sd2147483648, -32'sd1);  // MAX_INT + MIN_INT

    //  Two's Complement Overflow Wrap-Around Cases
    add_test(32'sd2147483647, 32'sd1, -32'sd2147483648);  // MAX_INT + 1 -> MIN_INT
    add_test(32'sd2147483647, 32'sd2147483647, -32'sd2);  // MAX_INT + MAX_INT
    add_test(-32'sd2147483648, -32'sd1, 32'sd2147483647);  // MIN_INT + (-1) -> MAX_INT
    add_test(-32'sd2147483648, -32'sd2147483648, 32'sd0);  // MIN_INT + MIN_INT

    // Subtraction tests
    // Basic subtraction (positive and negative)
    sub_test(32'sd3, 32'sd2, 32'sd1);
    sub_test(32'sd2, 32'sd5, -32'sd3);
    sub_test(-32'sd5, -32'sd3, -32'sd2);
    sub_test(-32'sd3, -32'sd5, 32'sd2);
    sub_test(-32'sd5, 32'sd3, -32'sd8);
    sub_test(32'sd5, -32'sd3, 32'sd8);

    // Zero and identity cases
    sub_test(32'sd0, 32'sd0, 32'sd0);
    sub_test(32'sd42, 32'sd0, 32'sd42);
    sub_test(32'sd0, 32'sd42, -32'sd42);
    sub_test(32'sd0, -32'sd42, 32'sd42);
    sub_test(32'sd123456, 32'sd123456, 32'sd0);
    sub_test(-32'sd123456, -32'sd123456, 32'sd0);

    // Borrow propagation across bit boundaries
    sub_test(32'sd0, 32'sd1, -32'sd1);
    sub_test(32'sd1, 32'sd2, -32'sd1);
    sub_test(32'sd256, 32'sd1, 32'sd255);
    sub_test(32'sd65536, 32'sd1, 32'sd65535);
    sub_test(32'sd1073741824, 32'sd1, 32'sd1073741823);  // 2^30 - 1

    // Boundary values (no overflow)
    sub_test(32'sd2147483647, 32'sd0, 32'sd2147483647);  // INT_MAX - 0
    sub_test(32'sd2147483647, 32'sd2147483647, 32'sd0);  // INT_MAX - INT_MAX
    sub_test(-32'sd2147483648, -32'sd2147483648, 32'sd0);  // INT_MIN - INT_MIN
    sub_test(-32'sd2147483648, -32'sd1, -32'sd2147483647);  // INT_MIN - (-1)
    sub_test(32'sd2147483647, 32'sd1, 32'sd2147483646);  // INT_MAX - 1

    // Signed overflow and underflow (32-bit two's complement wrap-around)
    sub_test(32'sd2147483647, -32'sd1,
             -32'sd2147483648);  // Positive overflow: INT_MAX - (-1) = INT_MIN
    sub_test(-32'sd2147483648, 32'sd1,
             32'sd2147483647);  // Negative overflow: INT_MIN - 1 = INT_MAX
    sub_test(32'sd0, -32'sd2147483648, -32'sd2147483648);  // 0 - INT_MIN wraps to INT_MIN
    sub_test(32'sd2147483647, -32'sd2147483648, -32'sd1);  // INT_MAX - INT_MIN = -1
    sub_test(-32'sd2147483648, 32'sd2147483647, 32'sd1);  // INT_MIN - INT_MAX = 1

    // Alternating bit patterns (checks carry/borrow chain integrity)
    sub_test(32'sh5555_5555, 32'sh2AAA_AAAA, 32'sh2AAA_AAAB);
    sub_test(32'shAAAA_AAAA, 32'sh5555_5555, 32'sh5555_5555);

    if (test_fail_count != 0) begin
      $error("xx %d tests FAILED xx", test_fail_count);
    end else begin
      $display("-- All tests PASSED -- ");
    end
    $finish;
  end
endmodule
