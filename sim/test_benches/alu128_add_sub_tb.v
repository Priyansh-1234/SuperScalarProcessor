`timescale 1ns / 1ps
// Testbench for checking the functionality of the ALU
// Testcases are generated as I couldn't sit here and think of numbers
// Rest all is handwritten

module alu128_add_sub_tb;
  reg clk;
  reg reduction, add_bar_sub, splat_src;
  reg  [  1:0] func_class;
  reg  [  1:0] logic_func;
  reg  [ 31:0] rs_data;
  reg  [ 31:0] imm_data;
  reg  [127:0] input1;
  reg  [127:0] input2;

  wire [127:0] result;
  wire [ 31:0] reduction_result;
  alu128 uut (
      .func_class      (func_class),
      .reduction       (reduction),
      .logic_func      (logic_func),
      .add_bar_sub     (add_bar_sub),
      .splat_src       (splat_src),
      .rs_data         (rs_data),
      .imm_data        (imm_data),
      .input1          (input1),
      .input2          (input2),
      .result          (result),
      .reduction_result(reduction_result)
  );

  integer test_pass_count = 0;
  integer test_fail_count = 0;

  initial begin
    clk = 1'b0;
    reduction = 1'b0;
    add_bar_sub = 1'b0;
    splat_src = 1'b0;
    func_class = 2'd0;
    logic_func = 2'd0;
    rs_data = 32'd0;
    imm_data = 32'd0;
    input1 = 128'd0;
    input2 = 128'd0;
  end

  always #5 clk = ~clk;

  // Task for testing addition
  // add requires:
  //      * input1
  //      * input2
  //      * func_class = 2'b10
  //      * add_bar_sub = 1'b0;
  task arithmetic_test;
    input add_or_sub;
    input signed [127:0] a;
    input signed [127:0] b;
    input signed [127:0] expected;
    begin
      @(negedge clk);
      input1 = a;
      input2 = b;
      add_bar_sub = add_or_sub;
      func_class = 2'b10;
      @(posedge clk);
      if (result === expected) begin
        $display("[PASS]: %h %s %h = %h", a, add_bar_sub == 1'b0 ? "+" : "-", b, expected);
        test_pass_count = test_pass_count + 1;
      end else begin
        $error("[FAIL]: %h %s %h = %h not %h", a, add_bar_sub == 1'b0 ? "+" : "-", b, expected,
               result);
        test_fail_count = test_fail_count + 1;
      end
    end
  endtask

  initial begin
    $dumpfile("alu128_add_sub.vcd");
    $dumpvars(0, alu128_add_sub_tb);

    // =========================================================================
    // ADD (1'b0) - {Lane 3, Lane 2, Lane 1, Lane 0}
    // =========================================================================

    // Basic distinct lanes (checks lane wiring & independence)
    arithmetic_test(1'b0, {32'sd1, 32'sd2, 32'sd3, 32'sd4}, {32'sd10, 32'sd20, 32'sd30, 32'sd40}, {
                    32'sd11, 32'sd22, 32'sd33, 32'sd44});

    // Mixed signs across lanes
    arithmetic_test(1'b0, {32'sd5, -32'sd5, -32'sd10, 32'sd0}, {-32'sd3, 32'sd10, -32'sd20, 32'sd42
                    }, {32'sd2, 32'sd5, -32'sd30, 32'sd42});

    // Zero and self-cancellation
    arithmetic_test(1'b0, {32'sd0, 32'sd100, -32'sd50, 32'sd7}, {32'sd0, -32'sd100, 32'sd50, 32'sd0
                    }, {32'sd0, 32'sd0, 32'sd0, 32'sd7});

    // Carry isolation: carry-out from lower lanes must NOT leak into upper lanes
    arithmetic_test(1'b0, {32'h0000_0000, 32'h0000_0000, 32'h0000_0000, 32'hFFFF_FFFF}, {
                    32'h0000_0000, 32'h0000_0000, 32'h0000_0000, 32'h0000_0001}, {
                    32'h0000_0000, 32'h0000_0000, 32'h0000_0000, 32'h0000_0000});
    arithmetic_test(1'b0, {32'h0000_0000, 32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'hFFFF_FFFF}, {
                    32'h0000_0000, 32'h0000_0001, 32'h0000_0001, 32'h0000_0001}, {
                    32'h0000_0000, 32'h0000_0000, 32'h0000_0000, 32'h0000_0000});
    arithmetic_test(1'b0, {32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'hFFFF_FFFF}, {
                    32'h0000_0001, 32'h0000_0002, 32'h0000_0003, 32'h0000_0004}, {
                    32'h0000_0000, 32'h0000_0001, 32'h0000_0002, 32'h0000_0003});

    // Signed overflow & underflow per lane (32-bit wrap-around)
    arithmetic_test(1'b0, {32'h7FFF_FFFF, 32'h8000_0000, 32'h8000_0000, 32'h7FFF_FFFF}, {
                    32'h0000_0001, 32'hFFFF_FFFF, 32'h8000_0000, 32'h7FFF_FFFF}, {
                    32'h8000_0000, 32'h7FFF_FFFF, 32'h0000_0000, 32'hFFFF_FFFE});

    // Alternating bit patterns
    arithmetic_test(1'b0, {32'h5555_5555, 32'hAAAA_AAAA, 32'h5555_5555, 32'hAAAA_AAAA}, {
                    32'hAAAA_AAAA, 32'h5555_5555, 32'h2AAA_AAAA, 32'h5555_5556}, {
                    32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'h7FFF_FFFF, 32'h0000_0000});

    // =========================================================================
    // SUB (1'b1) - {Lane 3, Lane 2, Lane 1, Lane 0}
    // =========================================================================

    // Basic distinct lanes
    arithmetic_test(1'b1, {32'sd10, 32'sd20, 32'sd30, 32'sd40}, {32'sd1, 32'sd2, 32'sd3, 32'sd4}, {
                    32'sd9, 32'sd18, 32'sd27, 32'sd36});

    // Mixed signs across lanes
    arithmetic_test(1'b1, {32'sd2, -32'sd5, -32'sd3, 32'sd5}, {32'sd5, 32'sd3, -32'sd5, -32'sd3}, {
                    -32'sd3, -32'sd8, 32'sd2, 32'sd8});

    // Zero and identity
    arithmetic_test(1'b1, {32'sd0, 32'sd42, 32'sd0, 32'sd12345}, {
                    32'sd0, 32'sd0, 32'sd42, 32'sd12345}, {32'sd0, 32'sd42, -32'sd42, 32'sd0});

    // Borrow isolation: borrow from lower lanes must NOT leak into upper lanes
    arithmetic_test(1'b1, {32'h0000_0001, 32'h0000_0001, 32'h0000_0001, 32'h0000_0000}, {
                    32'h0000_0000, 32'h0000_0000, 32'h0000_0000, 32'h0000_0001}, {
                    32'h0000_0001, 32'h0000_0001, 32'h0000_0001, 32'hFFFF_FFFF});
    arithmetic_test(1'b1, {32'h0000_0005, 32'h0000_0000, 32'h0000_0000, 32'h0000_0000}, {
                    32'h0000_0000, 32'h0000_0001, 32'h0000_0002, 32'h0000_0003}, {
                    32'h0000_0005, 32'hFFFF_FFFF, 32'hFFFF_FFFE, 32'hFFFF_FFFD});
    arithmetic_test(1'b1, {32'h0000_0000, 32'h0000_0000, 32'h0000_0000, 32'h0000_0000}, {
                    32'h0000_0001, 32'h0000_0001, 32'h0000_0001, 32'h0000_0001}, {
                    32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'hFFFF_FFFF});

    // Signed overflow & underflow per lane
    arithmetic_test(1'b1, {32'h7FFF_FFFF, 32'h8000_0000, 32'h0000_0000, 32'h8000_0000}, {
                    32'hFFFF_FFFF, 32'h0000_0001, 32'h8000_0000, 32'h7FFF_FFFF}, {
                    32'h8000_0000, 32'h7FFF_FFFF, 32'h8000_0000, 32'h0000_0001});

    // Alternating bit patterns
    arithmetic_test(1'b1, {32'h5555_5555, 32'hAAAA_AAAA, 32'hFFFF_FFFF, 32'h0000_0000}, {
                    32'h2AAA_AAAA, 32'h5555_5555, 32'hAAAA_AAAA, 32'h5555_5555}, {
                    32'h2AAA_AAAB, 32'h5555_5555, 32'h5555_5555, 32'hAAAA_AAAB});

    if (test_fail_count != 0) begin
      $error("xx %d tests FAILED xx", test_fail_count);
    end else begin
      $display("-- All tests PASSED -- ");
    end
    $finish;
  end
endmodule

