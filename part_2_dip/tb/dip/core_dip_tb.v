// Part 2 DIP testbench: 3x3 conv (8 in-ch, 8 out-ch, pad 1) on frames X0..X3 (16x16).
// Per kij: reset + load W, 5 passes (X0_high, X0_low, dX1..dX3), SFU accumulates into the Y bank.
// End: Yi = Y0 + Di (raw). +COMPARE: also run frame-by-frame. +YOUT=<dir>: dump Y{i}_hw.txt.
// Scripts: sim/gen_dip.sh, sim/compile_dip.sh, sim/run_dip.sh, sim/wave_dip.sh
`timescale 1ns/1ps

module core_dip_tb;
  parameter bw = 4, psum_bw = 16, acc_bw = 20, col = 8, row = 8;
  parameter NPIX  = 256;   // output pixels
  parameter NPAD  = 324;   // 18 x 18 padded
  parameter PW    = 18;    // padded width
  parameter NKIJ  = 9;
  parameter CHUNK = 32;    // vectors per burst
  parameter DRAIN = 25;    // array drain cycles
  localparam YW = col*acc_bw;

  // xmem: stimulus s at s*NPAD, W at W_BASE + kij*8 + o.  pmem: pass s at s*256.
  // Y bank: Y0 at 0, Di at 256*i, Y1..Y3 at YO_BASE, conventional Yi at YC_BASE + 256*i.
  localparam W_BASE = 1664;
  localparam Y0_ACC = 0;
  localparam YO_BASE = 1024;
  localparam YC_BASE = 0;

  localparam DIFF = 0, CONV = 1;

  reg clk = 0;
  reg reset = 1;
  always #5 clk = ~clk;

  // ---- instruction ----
  reg acc = 0, CEN_pmem = 1, WEN_pmem = 1, CEN_xmem = 1, WEN_xmem = 1;
  reg [10:0] A_pmem = 0, A_xmem = 0;
  reg ofifo_rd = 0, l0_rd = 0, l0_wr = 0, execute = 0, load = 0;
  reg act_signed = 0, sfu_shift4 = 0, y0_sel = 0, sfu_clr = 0;
  reg [bw*row-1:0] D_xmem = 0;

  wire [37:0] inst_d = {sfu_clr, y0_sel, sfu_shift4, act_signed,
                        acc, CEN_pmem, WEN_pmem, A_pmem, CEN_xmem, WEN_xmem, A_xmem,
                        ofifo_rd, 2'b00, l0_rd, l0_wr, execute, load};
  reg [37:0] inst_q = 0;
  reg [bw*row-1:0] D_xmem_q = 0;
  always @(posedge clk) begin
    inst_q   <= inst_d;
    D_xmem_q <= D_xmem;
  end

  wire ofifo_valid;
  wire [col*psum_bw-1:0] sfp_out;

  core #(.bw(bw), .psum_bw(psum_bw), .acc_bw(acc_bw), .col(col), .row(row)) dut (
    .clk(clk), .reset(reset), .inst(inst_q), .D_xmem(D_xmem_q),
    .ofifo_valid(ofifo_valid), .sfp_out(sfp_out));

  // ---- data ----
  reg [bw*row-1:0] xh     [0:4*NPAD-1];
  reg [bw*row-1:0] xl     [0:4*NPAD-1];
  reg [bw*row-1:0] dx     [0:3*NPAD-1];
  reg [bw*row-1:0] w_rows [0:NKIJ*col-1];
  reg [YW-1:0] yd_gold [0:4*NPIX-1];      // Y0..Y3
  reg [YW-1:0] d_gold  [0:3*NPIX-1];      // D1..D3
  reg [YW-1:0] yr_gold [0:4*NPIX-1];      // Yref0..3

  reg [8*256-1:0] data_dir, yout_dir;
  integer t, p, i, m, k, errors, fd, compare;
  integer cycle = 0;
  always @(posedge clk) cycle = cycle + 1;

  integer n_pass [0:1], n_wload [0:1], n_wreload [0:1], n_reset_locked [0:1], n_w_changed [0:1];
  integer cyc_total [0:1], cyc_xfer [0:1], cyc_wld [0:1], cyc_pass [0:1], cyc_sfu [0:1];
  integer err_y [0:7];          // method*4 + frame
  integer err_d;

  // ---- W monitor ----
  reg w_locked = 0;
  integer cur = 0;
  always @(posedge clk) begin
    if (!reset && inst_q[0]) n_wload[cur] = n_wload[cur] + 1;
    if (w_locked && reset) n_reset_locked[cur] = n_reset_locked[cur] + 1;
  end
  reg [bw-1:0] w_snap [0:row*col-1];
  wire [bw-1:0] w_pe [0:row*col-1];
  wire [row*col-1:0] pe_load_ready;
  genvar gr, gc;
  generate
    for (gr = 1; gr <= row; gr = gr + 1) begin : g_r
      for (gc = 1; gc <= col; gc = gc + 1) begin : g_c
        assign w_pe[(gr-1)*col + gc-1] =
          dut.corelet_inst.mac_array_inst.row_num[gr].mac_row_instance.col_num[gc].mac_tile_instance.b_q;
        assign pe_load_ready[(gr-1)*col + gc-1] =
          dut.corelet_inst.mac_array_inst.row_num[gr].mac_row_instance.col_num[gc].mac_tile_instance.load_ready_q;
      end
    end
  endgenerate

  // ---- tasks ----
  task next;
    @(negedge clk);
  endtask

  task idle;
    begin
      acc = 0; CEN_pmem = 1; WEN_pmem = 1; CEN_xmem = 1; WEN_xmem = 1;
      ofifo_rd = 0; l0_rd = 0; l0_wr = 0; execute = 0; load = 0;
      act_signed = 0; sfu_shift4 = 0; y0_sel = 0; sfu_clr = 0;
    end
  endtask

  task idle_cycles(input integer n);
    integer j;
    for (j = 0; j < n; j = j + 1) begin next; idle; end
  endtask

  // host -> xmem. kind: 0 xh, 1 xl, 2 dx, 3 W
  task host_write(input [10:0] base, input integer kind, input integer off);
    integer j, n, st;
    begin
      st = cycle;
      n = (kind == 3) ? NKIJ*col : NPAD;
      for (j = 0; j < n; j = j + 1) begin
        next; idle; CEN_xmem = 0; WEN_xmem = 0; A_xmem = base + j;
        D_xmem = (kind == 0) ? xh[off + j] : (kind == 1) ? xl[off + j] :
                 (kind == 2) ? dx[off + j] : w_rows[j];
      end
      next; idle;
      cyc_xfer[cur] = cyc_xfer[cur] + (cycle - st);
    end
  endtask

  // xmem -> L0: CHUNK words for pixels p0.. of kij
  task gather_to_l0(input [10:0] base, input integer p0, input integer kij);
    integer j, pp;
    for (j = 0; j <= CHUNK; j = j + 1) begin
      next; idle;
      if (j < CHUNK) begin
        pp = p0 + j;
        CEN_xmem = 0; WEN_xmem = 1;
        A_xmem = base + ((pp / 16) + kij / 3) * PW + (pp % 16) + kij % 3;
      end
      l0_wr = (j > 0);
    end
  endtask

  // reset, W(kij) -> PEs, snapshot
  task load_w(input integer kij);
    integer j, st;
    begin
      st = cycle;
      w_locked = 0;
      idle; reset = 1;
      idle_cycles(10);
      next; reset = 0;
      idle_cycles(2);
      for (j = 0; j <= col; j = j + 1) begin
        next; idle;
        if (j < col) begin CEN_xmem = 0; WEN_xmem = 1; A_xmem = W_BASE + kij*col + j; end
        l0_wr = (j > 0);
      end
      for (j = 0; j < col; j = j + 1) begin next; idle; l0_rd = 1; load = 1; end
      idle_cycles(10);
      for (j = 0; j < 50 && pe_load_ready !== {row*col{1'b0}}; j = j + 1) begin next; idle; end
      if (pe_load_ready !== {row*col{1'b0}}) $fatal(1, "W did not reach all PEs");
      for (j = 0; j < row*col; j = j + 1) w_snap[j] = w_pe[j];
      w_locked = 1;
      n_wreload[cur] = n_wreload[cur] + 1;
      cyc_wld[cur] = cyc_wld[cur] + (cycle - st);
    end
  endtask

  // W unchanged since load_w
  task check_w;
    integer j;
    for (j = 0; j < row*col; j = j + 1)
      if (w_pe[j] !== w_snap[j] || ^w_snap[j] === 1'bx) n_w_changed[cur] = n_w_changed[cur] + 1;
  endtask

  // one pass: xmem[xbase..] (kij) -> pmem[pbase..]
  task run_pass(input [10:0] xbase, input [10:0] pbase, input is_signed, input integer kij);
    integer ch, j, st;
    begin
      st = cycle;
      for (ch = 0; ch < NPIX / CHUNK; ch = ch + 1) begin
        gather_to_l0(xbase, ch * CHUNK, kij);
        for (j = 0; j < CHUNK; j = j + 1) begin
          next; idle; l0_rd = 1; execute = 1; act_signed = is_signed;
        end
        idle_cycles(DRAIN);
        for (j = 0; j < CHUNK; j = j + 1) begin
          next; idle; ofifo_rd = 1; CEN_pmem = 0; WEN_pmem = 0; A_pmem = pbase + ch * CHUNK + j;
        end
      end
      next; idle;
      n_pass[cur] = n_pass[cur] + 1;
      cyc_pass[cur] = cyc_pass[cur] + (cycle - st);
    end
  endtask

  // Y[ybase] (+)= (P_high << 4) + P_low
  task sfu_acc_combine(input [10:0] hbase, input [10:0] lbase, input [10:0] ybase, input first);
    integer j, st;
    begin
      st = cycle;
      for (j = 0; j < NPIX; j = j + 1) begin
        if (first) begin
          next; idle; CEN_pmem = 0; A_pmem = hbase + j;                          // read P_high
          next; idle; CEN_pmem = 0; A_pmem = lbase + j;                          // read P_low
                      acc = 1; sfu_clr = 1; sfu_shift4 = 1;                      // load P_high << 4
        end else begin
          next; idle; CEN_pmem = 0; A_pmem = ybase + j; y0_sel = 1;              // read accumulator
          next; idle; CEN_pmem = 0; A_pmem = hbase + j; acc = 1; sfu_clr = 1;    // load it; read P_high
          next; idle; CEN_pmem = 0; A_pmem = lbase + j; acc = 1; sfu_shift4 = 1; // add P_high << 4; read P_low
        end
        next; idle; acc = 1;                                                     // add P_low
        next; idle; CEN_pmem = 0; WEN_pmem = 0; A_pmem = ybase + j; y0_sel = 1;  // write back
      end
      next; idle;
      cyc_sfu[cur] = cyc_sfu[cur] + (cycle - st);
    end
  endtask

  // Y[ybase] (+)= P
  task sfu_acc(input [10:0] dbase, input [10:0] ybase, input first);
    integer j, st;
    begin
      st = cycle;
      for (j = 0; j < NPIX; j = j + 1) begin
        if (first) begin
          next; idle; CEN_pmem = 0; A_pmem = dbase + j;                          // read psum
          next; idle; acc = 1; sfu_clr = 1;                                      // load it
        end else begin
          next; idle; CEN_pmem = 0; A_pmem = ybase + j; y0_sel = 1;              // read accumulator
          next; idle; CEN_pmem = 0; A_pmem = dbase + j; acc = 1; sfu_clr = 1;    // load it; read psum
          next; idle; acc = 1;                                                   // add psum
        end
        next; idle; CEN_pmem = 0; WEN_pmem = 0; A_pmem = ybase + j; y0_sel = 1;  // write back
      end
      next; idle;
      cyc_sfu[cur] = cyc_sfu[cur] + (cycle - st);
    end
  endtask

  // Y[ybase] = Y[abase] + Y[bbase]
  task sfu_add_y(input [10:0] abase, input [10:0] bbase, input [10:0] ybase);
    integer j, st;
    begin
      st = cycle;
      for (j = 0; j < NPIX; j = j + 1) begin
        next; idle; CEN_pmem = 0; A_pmem = abase + j; y0_sel = 1;                // read Y0
        next; idle; CEN_pmem = 0; A_pmem = bbase + j; y0_sel = 1;                // read Di
                    acc = 1; sfu_clr = 1;                                        // load Y0
        next; idle; acc = 1;                                                     // add Di
        next; idle; CEN_pmem = 0; WEN_pmem = 0; A_pmem = ybase + j; y0_sel = 1;  // store Yi (raw)
      end
      next; idle;
      cyc_sfu[cur] = cyc_sfu[cur] + (cycle - st);
    end
  endtask

  task begin_method(input integer method);
    begin
      cur = method;
      n_pass[cur] = 0; n_wload[cur] = 0; n_wreload[cur] = 0; n_reset_locked[cur] = 0; n_w_changed[cur] = 0;
      cyc_total[cur] = 0; cyc_xfer[cur] = 0; cyc_wld[cur] = 0; cyc_pass[cur] = 0; cyc_sfu[cur] = 0;
    end
  endtask

  function [YW-1:0] ybank(input integer a);
    ybank = dut.y0mem_inst.memory[a];
  endfunction

  // ---- main ----
  integer st0;
  initial begin
    if (!$value$plusargs("DATA_DIR=%s", data_dir)) data_dir = "tb/dip/data";
    $dumpfile("core_dip_tb.vcd");
    $dumpvars(0, core_dip_tb);
    compare = $test$plusargs("COMPARE") ? 1 : 0;

    $readmemb({data_dir, "/W.txt"}, w_rows);
    $readmemb({data_dir, "/X0_high.txt"}, xh, 0, NPAD-1);
    $readmemb({data_dir, "/X1_high.txt"}, xh, NPAD, 2*NPAD-1);
    $readmemb({data_dir, "/X2_high.txt"}, xh, 2*NPAD, 3*NPAD-1);
    $readmemb({data_dir, "/X3_high.txt"}, xh, 3*NPAD, 4*NPAD-1);
    $readmemb({data_dir, "/X0_low.txt"}, xl, 0, NPAD-1);
    $readmemb({data_dir, "/X1_low.txt"}, xl, NPAD, 2*NPAD-1);
    $readmemb({data_dir, "/X2_low.txt"}, xl, 2*NPAD, 3*NPAD-1);
    $readmemb({data_dir, "/X3_low.txt"}, xl, 3*NPAD, 4*NPAD-1);
    $readmemb({data_dir, "/dX1.txt"}, dx, 0, NPAD-1);
    $readmemb({data_dir, "/dX2.txt"}, dx, NPAD, 2*NPAD-1);
    $readmemb({data_dir, "/dX3.txt"}, dx, 2*NPAD, 3*NPAD-1);
    $readmemb({data_dir, "/Y0_golden.txt"}, yd_gold, 0, NPIX-1);
    $readmemb({data_dir, "/Y1_golden.txt"}, yd_gold, NPIX, 2*NPIX-1);
    $readmemb({data_dir, "/Y2_golden.txt"}, yd_gold, 2*NPIX, 3*NPIX-1);
    $readmemb({data_dir, "/Y3_golden.txt"}, yd_gold, 3*NPIX, 4*NPIX-1);
    $readmemb({data_dir, "/D1_golden.txt"}, d_gold, 0, NPIX-1);
    $readmemb({data_dir, "/D2_golden.txt"}, d_gold, NPIX, 2*NPIX-1);
    $readmemb({data_dir, "/D3_golden.txt"}, d_gold, 2*NPIX, 3*NPIX-1);
    $readmemb({data_dir, "/Yref0_golden.txt"}, yr_gold, 0, NPIX-1);
    $readmemb({data_dir, "/Yref1_golden.txt"}, yr_gold, NPIX, 2*NPIX-1);
    $readmemb({data_dir, "/Yref2_golden.txt"}, yr_gold, 2*NPIX, 3*NPIX-1);
    $readmemb({data_dir, "/Yref3_golden.txt"}, yr_gold, 3*NPIX, 4*NPIX-1);
    for (t = 0; t < NKIJ*col; t = t + 1)
      if (^w_rows[t] === 1'bx) $fatal(1, "W.txt missing data at row %0d", t);
    for (t = 0; t < 4*NPAD; t = t + 1)
      if (^xh[t] === 1'bx || ^xl[t] === 1'bx || (t < 3*NPAD && ^dx[t] === 1'bx))
        $fatal(1, "stimulus file missing data at entry %0d", t);
    for (t = 0; t < 4*NPIX; t = t + 1)
      if (^yd_gold[t] === 1'bx || ^yr_gold[t] === 1'bx || (t < 3*NPIX && ^d_gold[t] === 1'bx))
        $fatal(1, "golden file missing data at entry %0d", t);
    for (k = 0; k < 8; k = k + 1) err_y[k] = 0;
    err_d = 0;

    // ---- differential ----
    begin_method(DIFF);
    st0 = cycle;
    host_write(W_BASE, 3, 0);
    host_write(0 * NPAD, 0, 0);
    host_write(1 * NPAD, 1, 0);
    for (i = 1; i <= 3; i = i + 1) host_write((i+1) * NPAD, 2, (i-1)*NPAD);
    for (k = 0; k < NKIJ; k = k + 1) begin
      load_w(k);
      run_pass(0 * NPAD, 0 * 256, 1'b0, k);      // X0_high
      run_pass(1 * NPAD, 1 * 256, 1'b0, k);      // X0_low
      for (i = 1; i <= 3; i = i + 1)
        run_pass((i+1) * NPAD, (i+1) * 256, 1'b1, k);  // dXi, signed
      check_w;
      sfu_acc_combine(0, 256, Y0_ACC, k == 0);   // Y0
      for (i = 1; i <= 3; i = i + 1)
        sfu_acc((i+1) * 256, 256 * i, k == 0);   // Di
    end
    w_locked = 0;
    for (i = 1; i <= 3; i = i + 1)
      sfu_add_y(Y0_ACC, 256 * i, YO_BASE + 256 * (i-1));   // Yi
    cyc_total[DIFF] = cycle - st0;
    idle_cycles(2);

    // check before the conventional run reuses the Y bank
    for (i = 0; i < 4; i = i + 1)
      for (p = 0; p < NPIX; p = p + 1)
        if (ybank(i == 0 ? Y0_ACC + p : YO_BASE + 256*(i-1) + p) !== yd_gold[i*NPIX + p]) begin
          if (err_y[DIFF*4 + i] < 3) $display("DIFF Y%0d[%0d] expected %h got %h", i, p, yd_gold[i*NPIX + p],
                                              ybank(i == 0 ? Y0_ACC + p : YO_BASE + 256*(i-1) + p));
          err_y[DIFF*4 + i] = err_y[DIFF*4 + i] + 1;
        end
    for (i = 1; i <= 3; i = i + 1)
      for (p = 0; p < NPIX; p = p + 1)
        if (ybank(256*i + p) !== d_gold[(i-1)*NPIX + p]) err_d = err_d + 1;

    if ($value$plusargs("YOUT=%s", yout_dir))
      for (i = 0; i < 4; i = i + 1) begin
        case (i)
          0: fd = $fopen({yout_dir, "/Y0_hw.txt"}, "w");
          1: fd = $fopen({yout_dir, "/Y1_hw.txt"}, "w");
          2: fd = $fopen({yout_dir, "/Y2_hw.txt"}, "w");
          default: fd = $fopen({yout_dir, "/Y3_hw.txt"}, "w");
        endcase
        if (!fd) $fatal(1, "+YOUT: cannot write into %0s", yout_dir);
        $fdisplay(fd, "// hardware Y%0d of the differential method (3x3 conv), read from the Y bank (raw, no ReLU)", i);
        $fdisplay(fd, "// one output pixel per line, row-major, lane7..lane0, %0d-bit two's complement", acc_bw);
        for (p = 0; p < NPIX; p = p + 1)
          $fdisplay(fd, "%b", ybank(i == 0 ? Y0_ACC + p : YO_BASE + 256*(i-1) + p));
        $fclose(fd);
      end

    // ---- conventional (+COMPARE) ----
    if (compare) begin
      begin_method(CONV);
      st0 = cycle;
      host_write(W_BASE, 3, 0);
      for (i = 0; i < 4; i = i + 1) begin
        host_write(0 * NPAD, 0, i*NPAD);
        host_write(1 * NPAD, 1, i*NPAD);
        for (k = 0; k < NKIJ; k = k + 1) begin
          load_w(k);
          run_pass(0 * NPAD, 0, 1'b0, k);
          run_pass(1 * NPAD, 256, 1'b0, k);
          check_w;
          sfu_acc_combine(0, 256, YC_BASE + 256*i, k == 0);
        end
      end
      w_locked = 0;
      cyc_total[CONV] = cycle - st0;
      idle_cycles(2);
      for (i = 0; i < 4; i = i + 1)
        for (p = 0; p < NPIX; p = p + 1)
          if (ybank(YC_BASE + 256*i + p) !== yr_gold[i*NPIX + p]) begin
            if (err_y[CONV*4 + i] < 3) $display("CONV Y%0d[%0d] expected %h got %h", i, p,
                                                yr_gold[i*NPIX + p], ybank(YC_BASE + 256*i + p));
            err_y[CONV*4 + i] = err_y[CONV*4 + i] + 1;
          end
    end

    // internal checks: printed only on failure
    errors = err_d;
    if (err_d) $display("DIFF: accumulator D1..D3 errors %0d / %0d", err_d, 3*NPIX);
    for (m = 0; m <= compare; m = m + 1) begin
      errors = errors + n_reset_locked[m] + n_w_changed[m] + (n_wload[m] != n_wreload[m] * col);
      if (n_reset_locked[m] || n_w_changed[m] || n_wload[m] != n_wreload[m] * col)
        $display("%0s: W check failed (W loads %0d, kernel-load cycles %0d, resets during passes %0d, PE changes %0d)",
                 m == DIFF ? "DIFF" : "CONV", n_wreload[m], n_wload[m], n_reset_locked[m], n_w_changed[m]);
    end
    for (k = 0; k < 8; k = k + 1) errors = errors + err_y[k];

    $display("");
    $display("errors (differential vs Yi_golden, saturated dX):");
    for (i = 0; i < 4; i = i + 1) $display("  Y%0d : %0d / %0d", i, err_y[DIFF*4 + i], NPIX);

    if (compare) begin
      $display("");
      $display("conventional vs differential (+COMPARE), 3x3 conv, 4 frames:");
      $display("                              conventional   differential");
      $display(" array passes                 %12d   %12d", n_pass[CONV], n_pass[DIFF]);
      $display(" W loads                      %12d   %12d", n_wreload[CONV], n_wreload[DIFF]);
      $display(" cycles: host -> xmem         %12d   %12d", cyc_xfer[CONV], cyc_xfer[DIFF]);
      $display(" cycles: W load (incl. reset) %12d   %12d", cyc_wld[CONV], cyc_wld[DIFF]);
      $display(" cycles: array passes         %12d   %12d", cyc_pass[CONV], cyc_pass[DIFF]);
      $display(" cycles: SFU                  %12d   %12d", cyc_sfu[CONV], cyc_sfu[DIFF]);
      $display(" cycles: total                %12d   %12d", cyc_total[CONV], cyc_total[DIFF]);
      $display(" errors (conventional vs Yref_i = W (*) Xi, 8-bit):");
      for (i = 0; i < 4; i = i + 1) $display("  Y%0d : %0d / %0d", i, err_y[CONV*4 + i], NPIX);
    end

    if (errors == 0) $display("RESULT: PASS");
    else             $display("RESULT: FAIL (%0d errors)", errors);
    $finish;
  end
endmodule
