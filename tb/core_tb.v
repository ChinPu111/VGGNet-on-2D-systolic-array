`timescale 1ns/1ps

module core_tb;
    parameter TIMEOUT_CYCLES = 10000000;
    localparam CH8=3'd0, CH64=3'd1, CH128=3'd2, CH256=3'd3, CH512=3'd4;

    reg clk = 0;
    reg rst_n = 0;
    reg start = 0;
    wire done;
    reg [2:0] cfg_in_ch, cfg_on_ch;
    reg [5:0] cfg_width;
    reg cfg_pool_en;
    reg [31:0] golden [0:8191];
    reg [8*512-1:0] data_dir, path;
    integer layer, addr, cycles, out_words;

    core dut (.clk(clk), .rst_n(rst_n), .start(start), .done(done),
              .cfg_in_ch(cfg_in_ch), .cfg_on_ch(cfg_on_ch),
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
        input [5:0] width;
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
        // Run from the repository root or pass +DATA_DIR=<path> to the simulator.
        if (!$value$plusargs("DATA_DIR=%s", data_dir)) data_dir = "tb/data";
        repeat (2) @(negedge clk);
        rst_n = 1;
        // Conv0 is skipped. After reset, preload its recorded output as layer 1 input.
        // Each 32-bit SRAM word holds eight 4-bit activations, so 32 x 32 x 64
        // activations occupy 8192 words. Later layers consume the output left here by the core.
        $sformat(path, "%0s/act_layer1_in.txt", data_dir);
        require_file;
        $readmemb(path, dut.sram_act_inst.mem, 0, 8191);

        for (layer = 1; layer <= 12; layer = layer + 1) begin
            // README layer table. Arguments are input channel code, output channel code,
            // input width in pixels, and whether to apply 2 x 2 max pooling.
            case (layer)
                1:      configure(CH64,  CH64,  32, 1);
                2:      configure(CH64,  CH128, 16, 0);
                3:      configure(CH128, CH128, 16, 1);
                4:      configure(CH128, CH256,  8, 0);
                5:      configure(CH256, CH256,  8, 0);
                6:      configure(CH256, CH256,  8, 1);
                7:      configure(CH256, CH8,    4, 0);
                8:      configure(CH8,   CH8,    4, 0);
                9:      configure(CH8,   CH512,  4, 1);
                10, 11: configure(CH512, CH512,  2, 0);
                12:     configure(CH512, CH512,  2, 1);
            endcase
            // Each input/output channel pair has nine weights (a 3 x 3 kernel).
            // Eight weights fit in one word. The last $readmemb address is inclusive.
            $sformat(path, "%0s/weight_layer%0d.txt", data_dir, layer);
            require_file;
            $readmemb(path, dut.sram_w_inst.mem, 0,
                      9 * channels(cfg_in_ch) * channels(cfg_on_ch) / 8 - 1);
            // Each MN word packs the scale and offset pairs for eight output channels.
            $sformat(path, "%0s/mn_layer%0d.txt", data_dir, layer);
            require_file;
            $readmemb(path, dut.sram_mn_inst.mem, 0, channels(cfg_on_ch)/8 - 1);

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
            if (done !== 1'b1) $fatal(1, "Layer %0d timed out", layer);

            // Convolution preserves width and height. Pooling halves both dimensions,
            // so a pooled output occupies one quarter as many words.
            out_words = channels(cfg_on_ch) * cfg_width * cfg_width / 8;
            if (cfg_pool_en) out_words = out_words / 4;
            // Each intermediate output is the following layer's input. Load that file
            // into the separate golden array so the computed SRAM data survives the check.
            if (layer == 12) $sformat(path, "%0s/act_layer12_out.txt", data_dir);
            else $sformat(path, "%0s/act_layer%0d_in.txt", data_dir, layer+1);
            require_file;
            // Fill expected words with X first so a short file leaves a detectable hole.
            for (addr = 0; addr < out_words; addr = addr + 1)
                golden[addr] = 32'bx;
            $readmemb(path, golden, 0, out_words-1);
            for (addr = 0; addr < out_words; addr = addr + 1) begin
                // Reduction XOR yields X if any expected bit is unknown. Case inequality
                // also flags an unknown SRAM bit when the expected word is known.
                if ((^golden[addr] === 1'bx) ||
                    dut.sram_act_inst.mem[addr] !== golden[addr])
                    $fatal(1, "Layer %0d address %0d expected %h got %h",
                           layer, addr, golden[addr], dut.sram_act_inst.mem[addr]);
            end
            $display("Layer %0d passed (%0d words)", layer, out_words);
            @(negedge clk);
        end
        $finish;
    end
endmodule
