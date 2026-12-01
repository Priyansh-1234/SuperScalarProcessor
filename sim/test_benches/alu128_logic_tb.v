`timescale 1ns / 1ps
// Testbench for checking the functionality of the ALU
// Testcases are generated as I couldn't sit here and think of numbers
// Rest all is handwritten

module alu128_logic_tb;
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
  //      * func_class = 2'b11
  //      * logic_func
  task logic_test;
    input [1:0] func;
    input signed [127:0] a;
    input signed [127:0] b;
    input signed [127:0] expected;
    begin
      @(negedge clk);
      input1 = a;
      input2 = b;
      logic_func = func;
      func_class = 2'b11;
      @(posedge clk);
      if (result === expected) begin
        $display(
            "[PASS]: %h %s %h = %h", a,
            logic_func == 2'b00 ? "&" : logic_func == 2'b01 ? "|" : logic_func == 2'b10 ? "^" : "~|",
            b, expected);
        test_pass_count = test_pass_count + 1;
      end else begin
        $error(
            "[FAIL]: %h %s %h = %h not %h", a,
            logic_func == 2'b00 ? "&" : logic_func == 2'b01 ? "|" : logic_func == 2'b10 ? "^" : "~|",
            b, expected, result);
        test_fail_count = test_fail_count + 1;
      end
    end
  endtask

  initial begin
    $dumpfile("alu128_logic.vcd");
    $dumpvars(0, alu128_logic_tb);

    // =========================================================================
    // AND (2'b00) - {Lane 3, Lane 2, Lane 1, Lane 0}
    // =========================================================================
    logic_test(2'b00, {32'h0000_0000, 32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'h0000_0000}, {
               32'h0000_0000, 32'hFFFF_FFFF, 32'h0000_0000, 32'hFFFF_FFFF}, {
               32'h0000_0000, 32'hFFFF_FFFF, 32'h0000_0000, 32'h0000_0000});
    logic_test(2'b00, {32'hAAAA_AAAA, 32'hF0F0_F0F0, 32'h1234_5678, 32'h8000_0001}, {
               32'h5555_5555, 32'h3C3C_3C3C, 32'hFFFF_0000, 32'h8000_0001}, {
               32'h0000_0000, 32'h3030_3030, 32'h1234_0000, 32'h8000_0001});
    logic_test(2'b00, {32'hDEAD_BEEF, 32'hCAFE_BABE, 32'h0123_4567, 32'h89AB_CDEF}, {
               32'h00FF_FF00, 32'hFF00_00FF, 32'hF0F0_F0F0, 32'h0F0F_0F0F}, {
               32'h00AD_BE00, 32'hCA00_00BE, 32'h0020_4060, 32'h090B_0D0F});

    // =========================================================================
    // OR (2'b01) - {Lane 3, Lane 2, Lane 1, Lane 0}
    // =========================================================================
    logic_test(2'b01, {32'h0000_0000, 32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'h0000_0000}, {
               32'h0000_0000, 32'hFFFF_FFFF, 32'h0000_0000, 32'hFFFF_FFFF}, {
               32'h0000_0000, 32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'hFFFF_FFFF});
    logic_test(2'b01, {32'hAAAA_AAAA, 32'hF0F0_F0F0, 32'h1234_0000, 32'h8000_0000}, {
               32'h5555_5555, 32'h0F0F_0F0F, 32'h0000_5678, 32'h0000_0001}, {
               32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'h1234_5678, 32'h8000_0001});
    logic_test(2'b01, {32'h1111_1111, 32'h2222_2222, 32'h4444_4444, 32'h8888_8888}, {
               32'h2222_2222, 32'h4444_4444, 32'h8888_8888, 32'h1111_1111}, {
               32'h3333_3333, 32'h6666_6666, 32'hCCCC_CCCC, 32'h9999_9999});

    // =========================================================================
    // XOR (2'b10) - {Lane 3, Lane 2, Lane 1, Lane 0}
    // =========================================================================
    logic_test(2'b10, {32'h0000_0000, 32'hFFFF_FFFF, 32'h1234_5678, 32'hDEAD_BEEF}, {
               32'h0000_0000, 32'hFFFF_FFFF, 32'h1234_5678, 32'h0000_0000}, {
               32'h0000_0000, 32'h0000_0000, 32'h0000_0000, 32'hDEAD_BEEF});
    logic_test(2'b10, {32'hAAAA_AAAA, 32'h1234_5678, 32'hF0F0_F0F0, 32'h8000_0001}, {
               32'h5555_5555, 32'hFFFF_FFFF, 32'h3C3C_3C3C, 32'hFFFF_FFFF}, {
               32'hFFFF_FFFF, 32'hEDCB_A987, 32'hCCCC_CCCC, 32'h7FFF_FFFE});
    logic_test(2'b10, {32'h0F0F_0F0F, 32'h5A5A_5A5A, 32'hA5A5_A5A5, 32'hFFFF_0000}, {
               32'hFF00_FF00, 32'hA5A5_A5A5, 32'h00FF_00FF, 32'h00FF_FF00}, {
               32'hF00F_F00F, 32'hFFFF_FFFF, 32'hA55A_A55A, 32'hFF00_FF00});

    // =========================================================================
    // NOR (2'b11) - {Lane 3, Lane 2, Lane 1, Lane 0}
    // =========================================================================
    logic_test(2'b11, {32'h0000_0000, 32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'h0000_0000}, {
               32'h0000_0000, 32'hFFFF_FFFF, 32'h0000_0000, 32'hFFFF_FFFF}, {
               32'hFFFF_FFFF, 32'h0000_0000, 32'h0000_0000, 32'h0000_0000});
    logic_test(2'b11, {32'hAAAA_AAAA, 32'hAAAA_AAAA, 32'hF0F0_F0F0, 32'h8000_0000}, {
               32'h5555_5555, 32'h0000_0000, 32'h00FF_00FF, 32'h0000_0001}, {
               32'h0000_0000, 32'h5555_5555, 32'h0F00_0F00, 32'h7FFF_FFFE});
    logic_test(2'b11, {32'h1234_5678, 32'h00FF_00FF, 32'h5555_0000, 32'h0000_AAAA}, {
               32'h0000_0000, 32'h0F0F_0F0F, 32'h0000_AAAA, 32'h5555_0000}, {
               32'hEDCB_A987, 32'hF000_F000, 32'hAAAA_5555, 32'hAAAA_5555});

    if (test_fail_count != 0) begin
      $error("xx %d tests FAILED xx", test_fail_count);
    end else begin
      $display("-- All tests PASSED -- ");
    end
    $finish;
  end
endmodule


