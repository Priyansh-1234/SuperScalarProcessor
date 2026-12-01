`timescale 1ns / 1ps

module mul32_tb;
  reg clk, rst, start;
  reg  [31:0] multiplicand;
  reg  [31:0] multiplier;

  wire [31:0] lo;
  wire [31:0] hi;
  wire busy, done;
  fast_booth_multiplier32 uut (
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
    multiplicand = 32'd0;
    multiplier = 32'd0;
  end

  always #5 clk = ~clk;

  // Task for testing multiplication
  // multiplication requires:
  //    * start = 1'b1;
  //    * multiplicand
  //    * multiplier
  task mul_test;
    input signed [31:0] m;
    input signed [31:0] q;
    input signed [31:0] h;
    input signed [31:0] l;
    begin
      @(negedge clk);
      multiplicand = m;
      multiplier = q;
      start = 1'b1;
      @(posedge clk);
      #5;
      start = 1'b0;
      wait (busy == 1'd0 && done == 1'b1);
      if (lo == l && hi == h) begin
        $display("[PASS]: %h * %h = %h%h", m, q, hi, lo);
        test_pass_count = test_pass_count + 1;
      end else begin
        $error("[FAIL]: %h * %h = %h%h not %h%h", m, q, h, l, hi, lo);
        test_fail_count = test_fail_count + 1;
      end
    end
  endtask

  initial begin
    $dumpfile("mul32.vcd");
    $dumpvars(0, mul32_tb);
    rst = 1'b1;
    #50;
    rst = 1'b0;
    #50;

    // Zero cases
    mul_test(32'sd0, 32'sd0, 32'h0000_0000, 32'h0000_0000);
    mul_test(32'sd0, 32'sd123456, 32'h0000_0000, 32'h0000_0000);
    mul_test(32'sd123456, 32'sd0, 32'h0000_0000, 32'h0000_0000);
    mul_test(32'sd0, -32'sd123456, 32'h0000_0000, 32'h0000_0000);
    mul_test(-32'sd123456, 32'sd0, 32'h0000_0000, 32'h0000_0000);

    // Identity and negation (1 and -1)
    mul_test(32'sd1, 32'sd42, 32'h0000_0000, 32'h0000_002A);
    mul_test(32'sd42, 32'sd1, 32'h0000_0000, 32'h0000_002A);
    mul_test(-32'sd1, 32'sd42, 32'hFFFF_FFFF, 32'hFFFF_FFD6);
    mul_test(32'sd42, -32'sd1, 32'hFFFF_FFFF, 32'hFFFF_FFD6);
    mul_test(-32'sd1, -32'sd1, 32'h0000_0000, 32'h0000_0001);

    // All four sign quadrants
    mul_test(32'sd7, 32'sd6, 32'h0000_0000, 32'h0000_002A);  // (+) * (+)
    mul_test(-32'sd7, 32'sd6, 32'hFFFF_FFFF, 32'hFFFF_FFD6);  // (-) * (+)
    mul_test(32'sd7, -32'sd6, 32'hFFFF_FFFF, 32'hFFFF_FFD6);  // (+) * (-)
    mul_test(-32'sd7, -32'sd6, 32'h0000_0000, 32'h0000_002A);  // (-) * (-)

    // 32-bit to 64-bit boundary (carry into hi)
    mul_test(32'sh0001_0000, 32'sh0001_0000, 32'h0000_0001, 32'h0000_0000);  // 2^16 * 2^16 = 2^32
    mul_test(32'sh0001_0000, -32'sh0001_0000, 32'hFFFF_FFFF, 32'h0000_0000);  // -2^32
    mul_test(32'sh1234_5678, 32'sh0001_0001, 32'h0000_1234, 32'h68AC_5678);

    // Booth encoding stress patterns (alternating bits & long runs of 1s in q)
    mul_test(32'sd3, 32'sh5555_5555, 32'h0000_0000,
             32'hFFFF_FFFF);  // Worst-case alternating 0101...
    mul_test(-32'sd3, 32'sh5555_5555, 32'hFFFF_FFFF, 32'h0000_0001);
    mul_test(32'sd3, 32'shAAAA_AAAA, 32'hFFFF_FFFE,
             32'hFFFF_FFFE);  // Worst-case alternating 1010...
    mul_test(32'sh5555_5555, 32'sh0003_0003, 32'h0001_0000, 32'hFFFE_FFFF);
    mul_test(32'sh1234_5678, 32'shFFFF_FFFF, 32'hFFFF_FFFF, 32'hEDCB_A988);  // All 1s in q

    // INT_MAX and INT_MIN corners (critical for Booth -M / 2M sign extension)
    mul_test(32'sh8000_0000, 32'sd1, 32'hFFFF_FFFF, 32'h8000_0000);  // INT_MIN * 1
    mul_test(32'sh8000_0000, -32'sd1, 32'h0000_0000, 32'h8000_0000);  // INT_MIN * -1 = +2^31
    mul_test(32'sh8000_0000, 32'sd2, 32'hFFFF_FFFF, 32'h0000_0000);  // INT_MIN * 2 = -2^32
    mul_test(32'sh7FFF_FFFF, 32'sh7FFF_FFFF, 32'h3FFF_FFFF, 32'h0000_0001);  // INT_MAX * INT_MAX
    mul_test(32'sh8000_0000, 32'sh8000_0000, 32'h4000_0000,
             32'h0000_0000);  // INT_MIN * INT_MIN = 2^62
    mul_test(32'sh7FFF_FFFF, 32'sh8000_0000, 32'hC000_0000, 32'h8000_0000);  // INT_MAX * INT_MIN
    mul_test(32'sh8000_0000, 32'sh7FFF_FFFF, 32'hC000_0000, 32'h8000_0000);  // INT_MIN * INT_MAX

    if (test_fail_count != 0) begin
      $error("xx %d testes FAILED xx", test_fail_count);
    end else begin
      $display("-- All tests PASSED --");
    end
    $finish;
  end
endmodule
