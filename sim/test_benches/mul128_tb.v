`timescale 1ns / 1ps

module mul128_tb;
  reg clk, rst, start;
  reg  [127:0] multiplicand;
  reg  [127:0] multiplier;

  wire [127:0] lo;
  wire [127:0] hi;
  wire busy, done;
  fast_booth_multiplier128 uut (
      .clk         (clk),
      .rst         (rst),
      .start       (start),
      .multiplicand(multiplicand),
      .multiplier  (multiplier),
      .lo          (lo),
      .hi          (hi),
      .busy        (busy),
      .done        (done)
  );

  integer test_pass_count = 0;
  integer test_fail_count = 0;

  initial begin
    clk = 1'b0;
    rst = 1'b0;
    start = 1'b0;
    multiplicand = 128'd0;
    multiplier = 128'd0;
  end

  always #5 clk = ~clk;

  // Task for testing multiplication
  // multiplication requires:
  //    * start = 1'b1;
  //    * multiplicand
  //    * multiplier
  task mul_test;
    input signed [127:0] m;
    input signed [127:0] q;
    input signed [127:0] l;
    begin
      @(negedge clk);
      multiplicand = m;
      multiplier = q;
      start = 1'b1;
      @(posedge clk);
      #5;
      start = 1'b0;
      wait (busy == 1'd0 && done == 1'b1);
      if (lo == l) begin
        $display("[PASS]: %h * %h = %h", m, q, l);
        test_pass_count = test_pass_count + 1;
      end else begin
        $error("[FAIL]: %h * %h = %h not %h", m, q, l, lo);
        test_fail_count = test_fail_count + 1;
      end
    end
  endtask

  initial begin
    $dumpfile("mul128.vcd");
    $dumpvars(0, mul128_tb);
    rst = 1'b1;
    #50;
    rst = 1'b0;
    #50;

    // Zero cases - {Lane 3, Lane 2, Lane 1, Lane 0}
    mul_test({32'sd0, 32'sd0, 32'sd123456, -32'sd123456}, {32'sd0, 32'sd123456, 32'sd0, 32'sd0}, {
             32'h0000_0000, 32'h0000_0000, 32'h0000_0000, 32'h0000_0000});
    mul_test({32'sd0, 32'sd7, 32'sd0, -32'sd9}, {-32'sd123456, 32'sd0, 32'shFFFF_FFFF, 32'sd0}, {
             32'h0000_0000, 32'h0000_0000, 32'h0000_0000, 32'h0000_0000});

    // Identity and negation (1 and -1)
    mul_test({32'sd1, 32'sd42, -32'sd1, -32'sd1}, {32'sd42, 32'sd1, 32'sd42, -32'sd1}, {
             32'h0000_002A, 32'h0000_002A, 32'hFFFF_FFD6, 32'h0000_0001});

    // All four sign quadrants
    mul_test({32'sd7, -32'sd7, 32'sd7, -32'sd7}, {32'sd6, 32'sd6, -32'sd6, -32'sd6}, {
             32'sd42, -32'sd42, -32'sd42, 32'sd42});

    // Distinct lanes (checks lane wiring & independence)
    mul_test({32'sd10, 32'sd20, 32'sd30, 32'sd40}, {32'sd2, 32'sd3, 32'sd4, 32'sd5}, {
             32'sd20, 32'sd60, 32'sd120, 32'sd200});

    // 32-bit truncation & lane isolation (hi bits must be dropped, not leaked across lanes)
    mul_test({32'sh0001_0000, 32'sh0001_0000, 32'sh1234_5678, 32'sh0001_0001}, {
             32'sh0001_0000, -32'sh0001_0000, 32'sh0001_0001, 32'sh0001_0001}, {
             32'h0000_0000, 32'h0000_0000, 32'h68AC_5678, 32'h0002_0001});

    // Booth encoding stress patterns (alternating bits & all 1s in q)
    mul_test({32'sd3, -32'sd3, 32'sd3, 32'sh1234_5678}, {
             32'sh5555_5555, 32'sh5555_5555, 32'shAAAA_AAAA, 32'shFFFF_FFFF}, {
             32'hFFFF_FFFF, 32'h0000_0001, 32'hFFFF_FFFE, 32'hEDCB_A988});

    // INT_MAX and INT_MIN corners
    mul_test({32'sh8000_0000, 32'sh8000_0000, 32'sh8000_0000, 32'sh7FFF_FFFF}, {
             32'sd1, -32'sd1, 32'sd2, 32'sh7FFF_FFFF}, {
             32'h8000_0000, 32'h8000_0000, 32'h0000_0000, 32'h0000_0001});
    mul_test({32'sh8000_0000, 32'sh7FFF_FFFF, 32'sh8000_0000, 32'sh7FFF_FFFF}, {
             32'sh8000_0000, 32'sh8000_0000, 32'sh7FFF_FFFF, -32'sd1}, {
             32'h0000_0000, 32'h8000_0000, 32'h8000_0000, 32'h8000_0001});

    if (test_fail_count != 0) begin
      $error("xx %d testes FAILED xx", test_fail_count);
    end else begin
      $display("-- All tests PASSED --");
    end
    $finish;
  end
endmodule

