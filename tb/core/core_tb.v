`timescale 1ns/1ns
`timescale 1ns/1ns

module core_tb;
    parameter integer START_LAYER = 1;
    parameter integer END_LAYER = 12;
    parameter TIMEOUT_CYCLES = 10000000;
    localparam CH8=3'd0, CH64=3'd1, CH128=3'd2, CH256=3'd3, CH512=3'd4;

    reg clk = 0;
    reg rst_n = 0;
    reg start = 0;
    wire done;
    reg [2:0] cfg_in_ch, cfg_on_ch;
    reg [10:0] cfg_width;
    reg cfg_pool_en;
    `include "param.vh"
    reg [31:0] legacy [0:294911];
    reg [255:0] legacy_mn [0:63];
    integer g,x,k,o,c,ci,co,ti,to_;
    reg [act_line_bw-1:0] golden [0:8191];
    reg [8*512-1:0] data_dir, path;
    integer layer, addr, cycles, out_words;
    integer result_fd;

    core dut (.clk(clk), .rst_n(rst_n), .start(start), .done(done),
              .cfg_i_ch(cfg_in_ch), .cfg_o_ch(cfg_on_ch),
              .cfg_width(cfg_width), .cfg_pool_en(cfg_pool_en));
    always #5 clk = ~clk;

    // The core receives a 3-bit channel code. Decode it to size the SRAM transfers.
    function integer channels;
        input [2:0] code;
        case (code)
            CH8: channels = 8;
            CH64: channels = 64;
            CH128: channels = 128;
            CH256: channels = 256;
            CH512: channels = 512;
            default: channels = 0;
        endcase
    endfunction

    task configure;
        input [2:0] cin, cout;
        input [10:0] width;
        input pool;
        begin
            cfg_in_ch = cin;
            cfg_on_ch = cout;
            cfg_width = width;
            cfg_pool_en = pool;
        end
    endtask

    task require_file;
        integer fd;
        begin
            fd = $fopen(path, "r");
            if (!fd) $fatal(1, "Cannot open %0s", path);
            $fclose(fd);
        end
    endtask

    initial begin
        // Save printed results in the simulator's working directory.
        // "w" overwrites the file on each run.
        result_fd = $fopen("core_results.txt", "w");
        if (!result_fd)
            $fatal(1, "Cannot open core_results.txt");

        // Run from the repository root or pass +DATA_DIR=<path> to the simulator.
        if (!$value$plusargs("DATA_DIR=%s", data_dir))
            data_dir = "tb/core/data";

        repeat (2) @(negedge clk);
        rst_n = 1;

        if (START_LAYER < 1 || START_LAYER > END_LAYER || END_LAYER > 12)
            $fatal(1, "Expected 1 <= START_LAYER <= END_LAYER <= 12, got %0d..%0d",
                   START_LAYER, END_LAYER);

        for (layer = START_LAYER; layer <= END_LAYER; layer = layer + 1) begin
            // Input channels, output channels, spatial pixel count, pooling.
            case (layer)
                1:      configure(CH64,  CH64,  1024, 1);
                2:      configure(CH64,  CH128,  256, 0);
                3:      configure(CH128, CH128,  256, 1);
                4:      configure(CH128, CH256,   64, 0);
                5:      configure(CH256, CH256,   64, 0);
                6:      configure(CH256, CH256,   64, 1);
                7:      configure(CH256, CH8,     16, 0);
                8:      configure(CH8,   CH8,     16, 0);
                9:      configure(CH8,   CH512,   16, 1);
                10, 11: configure(CH512, CH512,    4, 0);
                12:     configure(CH512, CH512,    4, 1);
            endcase
            ci = channels(cfg_in_ch)/8;
            co = channels(cfg_on_ch)/8;
            ti = (ci+3)/4;
            to_ = (co+3)/4;
            if (layer == START_LAYER) begin
                $sformat(path, "%0s/act_layer%0d_in.txt", data_dir, layer);
                require_file;
                $readmemb(path, legacy, 0,
                          cfg_width * channels(cfg_in_ch) / 8 - 1);
                for (x=0;x<ti*cfg_width;x=x+1) dut.sram_act_inst.mem[x]=0;
                for (g=0;g<ci;g=g+1)
                    for (x=0;x<cfg_width;x=x+1)
                        dut.sram_act_inst.mem[(g/4)*cfg_width+x][32*(g%4)+:32]=legacy[g*cfg_width+x];
            end

            // Each input/output channel pair has nine weights (a 3 x 3 kernel).
            // Eight weights fit in one word. The last $readmemb address is inclusive.
            $sformat(path, "%0s/weight_layer%0d.txt", data_dir, layer);
            require_file;
            $readmemb(path, legacy, 0,
                      9 * channels(cfg_in_ch) * channels(cfg_on_ch) / 8 - 1);
            for (x=0;x<9*to_*ti*col;x=x+1) dut.sram_w_inst.mem[x]=0;
            for (k=0;k<9;k=k+1)
                for (o=0;o<co*8;o=o+1)
                    for (c=0;c<ci;c=c+1)
                        dut.sram_w_inst.mem[((k*to_+o/col)*ti+c/4)*col+o%col][32*(c%4)+:32]
                            =legacy[((k*co+o/8)*ci+c)*8+o%8];
            // Each MN word packs the scale and offset pairs for eight output channels.
            $sformat(path, "%0s/mn_layer%0d.txt", data_dir, layer);
            require_file;
            $readmemb(path, legacy_mn, 0, channels(cfg_on_ch)/8 - 1);

            for (x=0;x<to_;x=x+1) dut.sram_mn_inst.mem[x]=0;
            for (g=0;g<co;g=g+1) dut.sram_mn_inst.mem[g/4][256*(g%4)+:256]=legacy_mn[g];

            // Drive start from one falling edge to the next so the core samples it
            // on one rising edge with the layer configuration already stable.
            start = 1;
            @(negedge clk);
            start = 0;
            cycles = 0;

            // Sample on falling edges, after rising-edge updates. Only a known 1
            // means completion. The timeout also catches an undriven done signal.
            while (done !== 1'b1 && cycles < TIMEOUT_CYCLES) begin
                @(negedge clk);
                cycles = cycles + 1;
            end

            if (done !== 1'b1)
                $fatal(1, "Layer %0d timed out", layer);

            // Eight output channels share a word; pooling quarters the pixel count.
            out_words = cfg_width * channels(cfg_on_ch) / 8;
            if (cfg_pool_en)
                out_words = out_words / 4;

            if (layer == 12)
                $sformat(path, "%0s/act_layer12_out.txt", data_dir);
            else
                $sformat(path, "%0s/act_layer%0d_in.txt", data_dir, layer + 1);

            require_file;

            // Fill expected words with X first so a short file leaves a detectable hole.
            for (addr = 0; addr < out_words; addr = addr + 1)
                legacy[addr] = 32'bx;
            $readmemb(path, legacy, 0, out_words-1);
            x = out_words/co;
            out_words = x*to_;
            for (addr=0;addr<out_words;addr=addr+1) golden[addr]=0;
            for (g=0;g<co;g=g+1)
                for (c=0;c<x;c=c+1)
                    golden[(g/4)*x+c][32*(g%4)+:32]=legacy[g*x+c];
            for (addr = 0; addr < out_words; addr = addr + 1) begin
                // Reduction XOR yields X if any expected bit is unknown. Case inequality
                // also flags an unknown SRAM bit when the expected word is known.
                if ((^golden[addr] === 1'bx) ||
                    dut.sram_act_inst.mem[addr] !== golden[addr])
                    $fatal(1, "Layer %0d address %0d expected %h got %h",
                           layer, addr, golden[addr], dut.sram_act_inst.mem[addr]);
            end
            $display("Layer %0d passed (%0d words, %0d cycles)", layer, out_words, cycles);
        end

        $fclose(result_fd);
        $finish;
    end
endmodule