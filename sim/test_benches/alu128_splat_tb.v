`timescale 1ns / 1ps
// Testbench for checking the functionality of the ALU
// Testcases are generated as I couldn't sit here and think of numbers
// Rest all is handwritten

module alu128_splat_tb;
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

  // Task for testing splat
  // splat requires:
  //      * splat_src
  //      * imm_data
  //      * rs_data
  //      * func_class = 2'b00
  task splat_test;
    input src;
    input signed [31:0] imm;
    input signed [31:0] rs;
    input signed [127:0] expected;
    begin
      @(negedge clk);
      func_class = 2'b00;
      imm_data = imm;
      rs_data = rs;
      splat_src = src;
      @(posedge clk);
      if (result === expected) begin
        $display("[PASS]: splat(%h) = %h", src == 1'b0 ? imm : rs, expected);
        test_pass_count = test_pass_count + 1;
      end else begin
        $error("[FAIL]: splat(%h) = %h not %h", src == 1'b0 ? imm : rs, expected, result);
        test_fail_count = test_fail_count + 1;
      end
    end
  endtask

  initial begin
    $dumpfile("alu128_splat.vcd");
    $dumpvars(0, alu128_splat_tb);

    // =========================================================================
    // SPLAT from imm_data (src = 1'b0) - non-zero rs_data verifies mux isolation
    // =========================================================================
    splat_test(1'b0, 32'h0000_0000, 32'hFFFF_FFFF, {4{32'h0000_0000}});
    splat_test(1'b0, 32'hFFFF_FFFF, 32'h0000_0000, {4{32'hFFFF_FFFF}});
    splat_test(1'b0, 32'h0000_0001, 32'hDEAD_BEEF, {4{32'h0000_0001}});
    splat_test(1'b0, 32'h8000_0000, 32'h7FFF_FFFF, {4{32'h8000_0000}});  // MSB set
    splat_test(1'b0, 32'h1234_5678, 32'h8765_4321, {4{32'h1234_5678}});
    splat_test(1'b0, 32'hAAAA_5555, 32'h5555_AAAA, {4{32'hAAAA_5555}});
    splat_test(1'b0, -32'sd42, 32'sd99, {4{-32'sd42}});

    // =========================================================================
    // SPLAT from rs_data (src = 1'b1) - non-zero imm_data verifies mux isolation
    // =========================================================================
    splat_test(1'b1, 32'hFFFF_FFFF, 32'h0000_0000, {4{32'h0000_0000}});
    splat_test(1'b1, 32'h0000_0000, 32'hFFFF_FFFF, {4{32'hFFFF_FFFF}});
    splat_test(1'b1, 32'hDEAD_BEEF, 32'h0000_0001, {4{32'h0000_0001}});
    splat_test(1'b1, 32'h7FFF_FFFF, 32'h8000_0000, {4{32'h8000_0000}});  // MSB set
    splat_test(1'b1, 32'h1234_5678, 32'hCAFE_BABE, {4{32'hCAFE_BABE}});
    splat_test(1'b1, 32'hAAAA_5555, 32'h5555_AAAA, {4{32'h5555_AAAA}});
    splat_test(1'b1, 32'sd99, -32'sd12345, {4{-32'sd12345}});
    if (test_fail_count != 0) begin
      $error("xx %d tests FAILED xx", test_fail_count);
    end else begin
      $display("-- All tests PASSED -- ");
    end
    $finish;
  end
endmodule


