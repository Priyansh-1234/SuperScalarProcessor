`timescale 1ns / 1ps
// This testbench is for the /sim/test_programs/test_all.asm

module processor_tb;
  reg  clk;
  reg  rst;
  wire halt;
  processor uut (
      .clk (clk),
      .rst (rst),
      .halt(halt)
  );

  initial begin
    clk = 1'b0;
    rst = 1'b1;
  end

  always #5 clk = ~clk;

  localparam signed [31:0] EXPECTED_PASSES = 32'sd111;
  localparam integer       TIMEOUT_NS      = 200000;

  initial begin
    $dumpfile("processor.vcd");
    $dumpvars(0, processor_tb);
    rst = 1'b1;
    #50;
    rst = 1'b0;
    wait (halt == 1'b1);

    if (uut.datapath.rf32.registers[12] != 32'd0 ||
        uut.datapath.rf32.registers[14] != EXPECTED_PASSES) begin
      $error("xxx TEST FAILED (passed=%0d/%0d, missing/failed=%0d) xxx",
             uut.datapath.rf32.registers[14],
             EXPECTED_PASSES,
             EXPECTED_PASSES - uut.datapath.rf32.registers[14]);
      $error("r12 (fail mask) = 0x%08h", uut.datapath.rf32.registers[12]);
    end else begin
      $display("-- ALL %0d tests PASSED --", uut.datapath.rf32.registers[14]);
    end
    $finish;
  end

  initial begin
    #(TIMEOUT_NS);
    if (halt !== 1'b1) begin
      $error("xxx TIMEOUT waiting for halt after %0d ns (pc=0x%08h) xxx",
             TIMEOUT_NS, uut.datapath.pcu.curr_pc);
      $error("r12 = 0x%08h, r14 = %0d/%0d",
             uut.datapath.rf32.registers[12],
             uut.datapath.rf32.registers[14],
             EXPECTED_PASSES);
      $finish;
    end
  end
endmodule
