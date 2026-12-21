`timescale 1ns / 1ps
// Unit testbench for branch_predictor (10-bit gshare + 256-entry 4-way BHT/BTB)

module branch_predictor_tb;
  reg         clk;
  reg         rst;
  reg  [31:0] if_pc;
  reg         update_pht;
  reg         update_direction;
  reg  [ 9:0] update_gshare_index;
  reg         update_btb;
  reg         update_is_uncond;
  reg  [31:0] update_pc;
  reg  [31:0] update_target;
  wire        pred_taken;
  wire [31:0] pred_target;
  wire [ 9:0] gshare_index;

  branch_predictor uut (
      .clk                (clk),
      .rst                (rst),
      .if_pc              (if_pc),
      .update_pht         (update_pht),
      .update_direction   (update_direction),
      .update_gshare_index(update_gshare_index),
      .update_btb         (update_btb),
      .update_is_uncond   (update_is_uncond),
      .update_pc          (update_pc),
      .update_target      (update_target),
      .pred_taken         (pred_taken),
      .pred_target        (pred_target),
      .gshare_index       (gshare_index)
  );

  initial clk = 1'b0;
  always #5 clk = ~clk;

  integer errors = 0;

  task check_pred;
    input [31:0] pc;
    input        exp_taken;
    input [31:0] exp_target;
    input [127:0] label;
    begin
      if_pc = pc;
      #1;
      if (pred_taken !== exp_taken || (exp_taken && pred_target !== exp_target)) begin
        $display("FAIL [%0s]: pc=0x%08h got (taken=%b, tgt=0x%08h) exp (taken=%b, tgt=0x%08h)",
                 label, pc, pred_taken, pred_target, exp_taken, exp_target);
        errors = errors + 1;
      end
      if_pc = 32'hFFFF_FFFC;
    end
  endtask

  task do_update;
    input        pht_en;
    input        btb_en;
    input        is_uncond;
    input        dir;
    input [ 9:0] idx;
    input [31:0] pc;
    input [31:0] tgt;
    begin
      @(negedge clk);
      if_pc               = 32'hFFFF_FFFC;
      update_pht          = pht_en;
      update_btb          = btb_en;
      update_is_uncond    = is_uncond;
      update_direction    = dir;
      update_gshare_index = idx;
      update_pc           = pc;
      update_target       = tgt;
      @(posedge clk);
      #1;
      update_pht          = 1'b0;
      update_btb          = 1'b0;
      update_is_uncond    = 1'b0;
      update_direction    = 1'b0;
    end
  endtask

  task check_lru_perm;
    input [5:0] set_idx;
    input [127:0] label;
    reg [3:0] seen;
    integer ww;
    begin
      seen = 4'b0000;
      for (ww = 0; ww < 4; ww = ww + 1) begin
        seen[uut.bht.lru_cnt[ww][set_idx]] = 1'b1;
      end
      if (seen !== 4'b1111) begin
        $display("FAIL [%0s]: set %0d LRU ages not a permutation: {%0d,%0d,%0d,%0d}",
                 label, set_idx,
                 uut.bht.lru_cnt[0][set_idx], uut.bht.lru_cnt[1][set_idx],
                 uut.bht.lru_cnt[2][set_idx], uut.bht.lru_cnt[3][set_idx]);
        errors = errors + 1;
      end
    end
  endtask

  task do_lookup_touch;
    input [31:0] pc;
    begin
      @(negedge clk);
      update_pht = 1'b0;
      update_btb = 1'b0;
      if_pc      = pc;
      @(posedge clk);
      #1;
    end
  endtask

  reg [9:0] idx_a, idx_b, idx_hist0, idx_hist1;

  initial begin
    rst                 = 1'b1;
    if_pc               = 32'd0;
    update_pht          = 1'b0;
    update_direction    = 1'b0;
    update_gshare_index = 10'd0;
    update_btb          = 1'b0;
    update_is_uncond    = 1'b0;
    update_pc           = 32'd0;
    update_target       = 32'd0;

    repeat (3) @(posedge clk);
    rst = 1'b0;
    #1;

    // 1. Reset state: miss on all PCs, GBHR = 0
    check_pred(32'h0000_0040, 1'b0, 32'd0, "rst_miss");
    if (gshare_index !== 10'h010) begin
      $display("FAIL [rst_gshare_idx]: got 0x%03h exp 0x010", gshare_index);
      errors = errors + 1;
    end

    // 2. Unconditional jump allocate + target update (does not modify GBHR)
    do_update(1'b0, 1'b1, 1'b1, 1'b1, 10'd0, 32'h0000_0040, 32'h0000_0200);
    check_pred(32'h0000_0040, 1'b1, 32'h0000_0200, "uncond_hit");
    if (uut.gbhr.branch_history !== 10'd0) begin
      $display("FAIL [uncond_gbhr]: GBHR changed on unconditional jump: 0x%03h", uut.gbhr.branch_history);
      errors = errors + 1;
    end
    do_update(1'b0, 1'b1, 1'b1, 1'b1, 10'd0, 32'h0000_0040, 32'h0000_0300);
    check_pred(32'h0000_0040, 1'b1, 32'h0000_0300, "jr_tgt_upd");

    // 3. 4-way set associativity + true LRU eviction (all map to set 16 = 0x40 >> 2)
    // Way 0 already has 0x0000_0040 (A, uncond -> 0x300). Add B, C, D to ways 1, 2, 3.
    check_lru_perm(6'd16, "lru_perm_init");
    do_update(1'b0, 1'b1, 1'b1, 1'b1, 10'd0, 32'h0000_0140, 32'h0000_1110); // B -> way 1
    check_lru_perm(6'd16, "lru_perm_B");
    do_update(1'b0, 1'b1, 1'b1, 1'b1, 10'd0, 32'h0000_0240, 32'h0000_2220); // C -> way 2
    check_lru_perm(6'd16, "lru_perm_C");
    do_update(1'b0, 1'b1, 1'b1, 1'b1, 10'd0, 32'h0000_0340, 32'h0000_3330); // D -> way 3
    check_lru_perm(6'd16, "lru_perm_D");
    // Ages now: A=3 (LRU), B=2, C=1, D=0 (MRU)

    // Touch A (way 0) -> A becomes MRU (0), B becomes LRU (3); ages: A=0, B=3, C=2, D=1
    do_update(1'b0, 1'b1, 1'b1, 1'b1, 10'd0, 32'h0000_0040, 32'h0000_0304);
    check_lru_perm(6'd16, "lru_perm_hitA");

    // All 4 ways must hit
    check_pred(32'h0000_0040, 1'b1, 32'h0000_0304, "set_way0_A");
    check_pred(32'h0000_0140, 1'b1, 32'h0000_1110, "set_way1_B");
    check_pred(32'h0000_0240, 1'b1, 32'h0000_2220, "set_way2_C");
    check_pred(32'h0000_0340, 1'b1, 32'h0000_3330, "set_way3_D");

    // 5th entry E must evict B (LRU), NOT A (FIFO would have evicted A!)
    // Ages after E: A=1, E=0, C=3 (LRU), D=2
    do_update(1'b0, 1'b1, 1'b1, 1'b1, 10'd0, 32'h0000_0440, 32'h0000_4440);
    check_lru_perm(6'd16, "lru_perm_E");
    check_pred(32'h0000_0140, 1'b0, 32'd0,         "lru_evict_B");
    check_pred(32'h0000_0040, 1'b1, 32'h0000_0304, "lru_keep_A");
    check_pred(32'h0000_0240, 1'b1, 32'h0000_2220, "lru_keep_C");
    check_pred(32'h0000_0340, 1'b1, 32'h0000_3330, "lru_keep_D");
    check_pred(32'h0000_0440, 1'b1, 32'h0000_4440, "lru_new_E");

    // Touch C (way 2, age 3 -> 0): ages become A=2, E=1, C=0, D=3 (LRU)
    do_update(1'b0, 1'b1, 1'b1, 1'b1, 10'd0, 32'h0000_0240, 32'h0000_2224);
    check_lru_perm(6'd16, "lru_perm_hitC");

    // 6th entry F must evict D (LRU)
    do_update(1'b0, 1'b1, 1'b1, 1'b1, 10'd0, 32'h0000_0540, 32'h0000_5550);
    check_lru_perm(6'd16, "lru_perm_F");
    check_pred(32'h0000_0340, 1'b0, 32'd0,         "lru_evict_D");
    check_pred(32'h0000_0040, 1'b1, 32'h0000_0304, "lru_keep_A2");
    check_pred(32'h0000_0240, 1'b1, 32'h0000_2224, "lru_keep_C2");
    check_pred(32'h0000_0440, 1'b1, 32'h0000_4440, "lru_keep_E2");
    check_pred(32'h0000_0540, 1'b1, 32'h0000_5550, "lru_new_F");

    // 4. Conditional branch PHT learning (weakly not taken 01 -> 10 -> 11 -> 10 -> 01 -> 00)
    if_pc = 32'h0000_0080; #1;
    idx_a = gshare_index;
    // Taken once: PHT[idx_a] 01 -> 10 (weakly taken), BTB allocates
    do_update(1'b1, 1'b1, 1'b0, 1'b1, idx_a, 32'h0000_0080, 32'h0000_0500);
    // Notice GBHR is now 10'b00_0000_0001; force same index check via PHT directly:
    if (uut.pht.pht[idx_a] !== 2'b10) begin
      $display("FAIL [pht_inc1]: got %b exp 10", uut.pht.pht[idx_a]);
      errors = errors + 1;
    end
    do_update(1'b1, 1'b0, 1'b0, 1'b1, idx_a, 32'h0000_0080, 32'h0000_0500);
    if (uut.pht.pht[idx_a] !== 2'b11) begin
      $display("FAIL [pht_inc2]: got %b exp 11", uut.pht.pht[idx_a]);
      errors = errors + 1;
    end
    // Saturate at 11
    do_update(1'b1, 1'b0, 1'b0, 1'b1, idx_a, 32'h0000_0080, 32'h0000_0500);
    if (uut.pht.pht[idx_a] !== 2'b11) begin
      $display("FAIL [pht_sat_hi]: got %b exp 11", uut.pht.pht[idx_a]);
      errors = errors + 1;
    end
    // Decrement down to 00 and saturate
    do_update(1'b1, 1'b0, 1'b0, 1'b0, idx_a, 32'h0000_0080, 32'h0000_0500);
    do_update(1'b1, 1'b0, 1'b0, 1'b0, idx_a, 32'h0000_0080, 32'h0000_0500);
    do_update(1'b1, 1'b0, 1'b0, 1'b0, idx_a, 32'h0000_0080, 32'h0000_0500);
    do_update(1'b1, 1'b0, 1'b0, 1'b0, idx_a, 32'h0000_0080, 32'h0000_0500);
    if (uut.pht.pht[idx_a] !== 2'b00) begin
      $display("FAIL [pht_sat_lo]: got %b exp 00", uut.pht.pht[idx_a]);
      errors = errors + 1;
    end
    // Check GBHR shifted {1,1,1,0,0,0,0}
    if (uut.gbhr.branch_history !== 10'b0001110000) begin
      $display("FAIL [gbhr_shift]: got %b exp 0001110000", uut.gbhr.branch_history);
      errors = errors + 1;
    end

    // 5. gshare correlation: same PC (0x0000_00C0), two histories -> opposite predictions
    rst = 1'b1; @(posedge clk); #1; rst = 1'b0;
    // History = 0 -> train taken
    idx_hist0 = 10'h030 ^ 10'h000;
    do_update(1'b1, 1'b1, 1'b0, 1'b1, idx_hist0, 32'h0000_00C0, 32'h0000_0600); // PHT[idx_hist0]=10, GBHR=1
    // History = 1 -> train not taken (remains 00)
    idx_hist1 = 10'h030 ^ 10'h001;
    do_update(1'b1, 1'b0, 1'b0, 1'b0, idx_hist1, 32'h0000_00C0, 32'h0000_0600); // PHT[idx_hist1]=00, GBHR=2
    // Verify with GBHR=0: shift in 10 zeros
    repeat (10) do_update(1'b1, 1'b0, 1'b0, 1'b0, 10'h3FF, 32'h0000_0000, 32'd0);
    check_pred(32'h0000_00C0, 1'b1, 32'h0000_0600, "gshare_h0_T");
    // Shift in a 1 -> GBHR=1 -> must predict NOT taken
    do_update(1'b1, 1'b0, 1'b0, 1'b1, 10'h3FF, 32'h0000_0000, 32'd0);
    check_pred(32'h0000_00C0, 1'b0, 32'd0,         "gshare_h1_NT");

    // 6. Verify 0x0000_00C0 prediction did not corrupt an unrelated PC in another set
    check_pred(32'h0000_00C4, 1'b0, 32'd0, "unrel_miss");

    // 7. Lookup-hit LRU touch (no update_btb!) + simultaneous lookup/update tests
    rst = 1'b1; @(posedge clk); #1; rst = 1'b0;
    // Fill set 16 (0x40 >> 2) with A(way0), B(way1), C(way2), D(way3)
    do_update(1'b0, 1'b1, 1'b1, 1'b1, 10'd0, 32'h0000_0040, 32'h0000_0100);
    do_update(1'b0, 1'b1, 1'b1, 1'b1, 10'd0, 32'h0000_0140, 32'h0000_0200);
    do_update(1'b0, 1'b1, 1'b1, 1'b1, 10'd0, 32'h0000_0240, 32'h0000_0300);
    do_update(1'b0, 1'b1, 1'b1, 1'b1, 10'd0, 32'h0000_0340, 32'h0000_0400);
    // Ages: A=3 (LRU), B=2, C=1, D=0 (MRU). Touch A via lookup only.
    do_lookup_touch(32'h0000_0040);
    check_lru_perm(6'd16, "if_touch_A_perm");
    if (uut.bht.lru_cnt[0][16] !== 2'd0 || uut.bht.lru_cnt[1][16] !== 2'd3) begin
      $display("FAIL [if_touch_A_ages]: got A=%0d B=%0d exp A=0 B=3",
               uut.bht.lru_cnt[0][16], uut.bht.lru_cnt[1][16]);
      errors = errors + 1;
    end
    // Allocate E -> must evict B (way 1), preserving A
    do_update(1'b0, 1'b1, 1'b1, 1'b1, 10'd0, 32'h0000_0440, 32'h0000_0500);
    check_lru_perm(6'd16, "if_touch_evict_perm");
    check_pred(32'h0000_0140, 1'b0, 32'd0,         "if_touch_evict_B");
    check_pred(32'h0000_0040, 1'b1, 32'h0000_0100, "if_touch_keep_A");

    // 7b. Simultaneous lookup hit (set 16, A) + update (set 20, X): both apply
    do_lookup_touch(32'h0000_0440); // Ensure A age > 0 (E -> MRU)
    @(negedge clk);
    if_pc            = 32'h0000_0040; // set 16 (A)
    update_btb       = 1'b1;
    update_is_uncond = 1'b1;
    update_pc        = 32'h0000_0050; // set 20 (X)
    update_target    = 32'h0000_7770;
    @(posedge clk);
    #1;
    update_btb = 1'b0;
    check_lru_perm(6'd16, "sim_diff_s16");
    check_lru_perm(6'd20, "sim_diff_s20");
    if (uut.bht.lru_cnt[0][16] !== 2'd0) begin
      $display("FAIL [sim_diff_A_mru]: got %0d exp 0", uut.bht.lru_cnt[0][16]);
      errors = errors + 1;
    end
    check_pred(32'h0000_0050, 1'b1, 32'h0000_7770, "sim_diff_X_hit");

    // 7c. Simultaneous lookup hit (set 16, E) + update (set 16, D): update wins
    @(negedge clk);
    if_pc            = 32'h0000_0440; // set 16 (E)
    update_btb       = 1'b1;
    update_is_uncond = 1'b1;
    update_pc        = 32'h0000_0340; // set 16 (D)
    update_target    = 32'h0000_0404;
    @(posedge clk);
    #1;
    update_btb = 1'b0;
    check_lru_perm(6'd16, "sim_same_s16");
    if (uut.bht.lru_cnt[3][16] !== 2'd0) begin
      $display("FAIL [sim_same_D_mru]: got %0d exp 0", uut.bht.lru_cnt[3][16]);
      errors = errors + 1;
    end
    check_pred(32'h0000_0340, 1'b1, 32'h0000_0404, "sim_same_D_tgt");

    if (errors == 0) begin
      $display("-- branch_predictor_tb: ALL TESTS PASSED --");
    end else begin
      $error("xxx branch_predictor_tb: %0d FAILED xxx", errors);
    end
    $finish;
  end
endmodule
