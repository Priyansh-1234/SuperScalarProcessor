`timescale 1ns / 1ps
// Testbench for checking the functionality of the ALU
// Testcases are generated as I couldn't sit here and think of numbers
// Rest all is handwritten

module alu128_reduction_tb;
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

  // Task for testing reduction using sum
  // reds requires:
  //      * input1
  //      * func_class = 2'b10
  //      * add_bar_sub = 1'b0;
  //      * reduction = 1'b1;
  task sum_reduction_test;
    input signed [127:0] a;
    input signed [31:0] expected;
    begin
      @(negedge clk);
      input1 = a;
      add_bar_sub = 1'b0;
      reduction = 1'b1;
      func_class = 2'b10;
      @(posedge clk);
      if (reduction_result === expected) begin
        $display("[PASS]: +(%h) = %h", a, expected);
        test_pass_count = test_pass_count + 1;
      end else begin
        $error("[FAIL]: +(%h) = %h not %h", a, expected, reduction_result);
        test_fail_count = test_fail_count + 1;
      end
    end
  endtask

  // Task for testing reduction using logical operations
  // logical reduction requires:
  //      * input1
  //      * func_class = 2'b11
  //      * logic_func
  //      * reduction = 1'b1;
  task logic_reduction_test;
    input [1:0] func;
    input signed [127:0] a;
    input signed [31:0] expected;
    begin
      @(negedge clk);
      input1 = a;
      reduction = 1'b1;
      logic_func = func;
      func_class = 2'b11;
      @(posedge clk);
      if (reduction_result === expected) begin
        $display("[PASS]: %s(%h) = %h",
                 func == 2'b00 ? "&" : func == 2'b01 ? "|" : func == 2'b10 ? "^" : "~|", a,
                 expected);
        test_pass_count = test_pass_count + 1;
      end else begin
        $error("[FAIL]: %s(%h) = %h not %h",
               func == 2'b00 ? "&" : func == 2'b01 ? "|" : func == 2'b10 ? "^" : "~|", a, expected,
               reduction_result);
        test_fail_count = test_fail_count + 1;
      end
    end
  endtask
  initial begin
    $dumpfile("alu128_reduction.vcd");
    $dumpvars(0, alu128_reduction_tb);

    // =========================================================================
    // SUM REDUCTION - expected = lane3 + lane2 + lane1 + lane0 (32-bit wrap)
    // =========================================================================

    // Basic and zero cases
    sum_reduction_test({32'sd0, 32'sd0, 32'sd0, 32'sd0}, 32'sd0);
    sum_reduction_test({32'sd1, 32'sd2, 32'sd3, 32'sd4}, 32'sd10);
    sum_reduction_test({32'sd10, 32'sd20, 32'sd30, 32'sd40}, 32'sd100);

    // Single active lane (verifies all 4 lanes are wired into the reduction tree)
    sum_reduction_test({32'sd0, 32'sd0, 32'sd0, 32'sd7}, 32'sd7);
    sum_reduction_test({32'sd0, 32'sd0, 32'sd7, 32'sd0}, 32'sd7);
    sum_reduction_test({32'sd0, 32'sd7, 32'sd0, 32'sd0}, 32'sd7);
    sum_reduction_test({32'sd7, 32'sd0, 32'sd0, 32'sd0}, 32'sd7);

    // Negative values and cancellation
    sum_reduction_test({32'sd10, -32'sd10, 32'sd25, -32'sd25}, 32'sd0);
    sum_reduction_test({-32'sd5, -32'sd10, -32'sd15, -32'sd20}, -32'sd50);
    sum_reduction_test({32'sd100, -32'sd30, -32'sd20, 32'sd5}, 32'sd55);

    // 32-bit overflow / wrap-around across reduction stages
    sum_reduction_test({32'h7FFF_FFFF, 32'h0000_0001, 32'h0000_0000, 32'h0000_0000}, 32'h8000_0000);
    sum_reduction_test({32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'hFFFF_FFFF}, 32'hFFFF_FFFC);
    sum_reduction_test({32'h8000_0000, 32'h8000_0000, 32'h8000_0000, 32'h8000_0000}, 32'h0000_0000);
    sum_reduction_test({32'h4000_0000, 32'h4000_0000, 32'h4000_0000, 32'h4000_0000}, 32'h0000_0000);
    sum_reduction_test({32'h5555_5555, 32'hAAAA_AAAA, 32'h0000_0001, 32'h0000_0002}, 32'h0000_0002);

    // =========================================================================
    // LOGIC REDUCTION - AND (2'b00)
    // =========================================================================
    logic_reduction_test(2'b00, {32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'hFFFF_FFFF},
                         32'hFFFF_FFFF);
    logic_reduction_test(2'b00, {32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'h0000_0000},
                         32'h0000_0000);
    logic_reduction_test(2'b00, {32'h0000_0000, 32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'hFFFF_FFFF},
                         32'h0000_0000);
    logic_reduction_test(2'b00, {32'hFFFF_FFFF, 32'h0FFF_FFFF, 32'h00FF_FFFF, 32'h000F_FFFF},
                         32'h000F_FFFF);
    logic_reduction_test(2'b00, {32'hF0F0_F0F0, 32'h3C3C_3C3C, 32'hFF00_FF00, 32'hFFFF_00FF},
                         32'h3000_0000);
    logic_reduction_test(2'b00, {32'hAAAA_AAAA, 32'h5555_5555, 32'hFFFF_FFFF, 32'hFFFF_FFFF},
                         32'h0000_0000);

    // =========================================================================
    // LOGIC REDUCTION - OR (2'b01)
    // =========================================================================
    logic_reduction_test(2'b01, {32'h0000_0000, 32'h0000_0000, 32'h0000_0000, 32'h0000_0000},
                         32'h0000_0000);
    logic_reduction_test(2'b01, {32'h0000_0000, 32'h0000_0000, 32'h0000_0000, 32'hFFFF_FFFF},
                         32'hFFFF_FFFF);
    logic_reduction_test(2'b01, {32'hFF00_0000, 32'h00FF_0000, 32'h0000_FF00, 32'h0000_00FF},
                         32'hFFFF_FFFF);
    logic_reduction_test(2'b01, {32'h1000_0000, 32'h0200_0000, 32'h0030_0000, 32'h0004_0000},
                         32'h1234_0000);
    logic_reduction_test(2'b01, {32'h8000_0000, 32'h0000_0001, 32'h0000_0000, 32'h0000_0000},
                         32'h8000_0001);

    // =========================================================================
    // LOGIC REDUCTION - XOR (2'b10)
    // =========================================================================
    logic_reduction_test(2'b10, {32'h0000_0000, 32'h0000_0000, 32'h0000_0000, 32'h0000_0000},
                         32'h0000_0000);
    logic_reduction_test(2'b10, {32'hDEAD_BEEF, 32'hDEAD_BEEF, 32'hDEAD_BEEF, 32'hDEAD_BEEF},
                         32'h0000_0000);  // Even count cancels
    logic_reduction_test(2'b10, {32'h1234_5678, 32'h1234_5678, 32'h1234_5678, 32'h0000_0000},
                         32'h1234_5678);  // Odd count preserves
    logic_reduction_test(2'b10, {32'hAA00_0000, 32'h00BB_0000, 32'h0000_CC00, 32'h0000_00DD},
                         32'hAABB_CCDD);
    logic_reduction_test(2'b10, {32'hFFFF_0000, 32'h00FF_FF00, 32'h0000_FFFF, 32'hFFFF_FFFF},
                         32'h00FF_FF00);

    if (test_fail_count != 0) begin
      $error("xx %d tests FAILED xx", test_fail_count);
    end else begin
      $display("-- All tests PASSED -- ");
    end
    $finish;
  end
endmodule


