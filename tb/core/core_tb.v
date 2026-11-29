`timescale 1ns/10ps
module core_tb;
    `include "param.vh"
    parameter integer START_LAYER = 12;
    parameter integer END_LAYER = 12;
    parameter TIMEOUT_CYCLES = 1000000000;
    localparam CH8=3'd0, CH64=3'd1;
`ifdef COMPRESSED
    localparam CH24=3'd2, CH40=3'd3, CH48=3'd4;
    localparam integer FC_IN_CH = 48;
    localparam integer L0_OUT_CH = 24;
`else
    localparam CH128=3'd2, CH256=3'd3, CH512=3'd4;
    localparam integer FC_IN_CH = 512;
    localparam integer L0_OUT_CH = 64;
`endif

    reg clk = 0;
    reg rst_n = 0;
    reg start = 0;
    wire done;
    reg [2:0] cfg_in_ch, cfg_on_ch;
    reg [cfg_size_bw-1:0] cfg_size;
    reg cfg_pool_en;
    reg [31:0] golden [0:act_depth-1];
    reg [8*512-1:0] data_dir, path;
    integer layer, addr, cycles, out_words;
`ifdef INFERENCE
    localparam inference = 1'b1;
`else
    localparam inference = 1'b0;
`endif
    localparam integer first_layer = inference ? 1 : START_LAYER;
    localparam integer last_layer = inference ? 12 : END_LAYER;
    integer result_fd;

    reg signed [31:0] fc_w [0:10*FC_IN_CH-1];
    reg signed [31:0] fc_b [0:9];
    reg signed [63:0] fc_score;
    reg signed [63:0] max_score;
    reg signed [4:0]  act_val_signed;
    integer cls, ch, pred_class;

    reg [31:0]  l0_act_mem [0:1023];
    reg [31:0]  l0_w_mem   [0:9*L0_OUT_CH-1];
    reg [255:0] l0_mn_mem  [0:(L0_OUT_CH/8)-1];
    reg signed [4:0]  l0_a_s;
    reg signed [3:0]  l0_w_s;
    reg signed [14:0] l0_m_s;
    reg signed [16:0] l0_n_s;
    reg signed [63:0] l0_psum, l0_acc, l0_shifted;
    reg [3:0]         l0_q;
    integer oc, ic, h, w, kh, kw, ih, iw;

    core dut (.clk(clk), .rst_n(rst_n), .start(start), .done(done),
              .cfg_i_ch(cfg_in_ch), .cfg_o_ch(cfg_on_ch),
              .cfg_size(cfg_size), .cfg_pool_en(cfg_pool_en));
    always #5 clk = ~clk;

    // The core receives a 3-bit channel code. Decode it to size the SRAM transfers.
    function integer channels;
        input [2:0] code;
        case (code)
            CH8: channels = 8;
            CH64: channels = 64;
`ifdef COMPRESSED
            CH24: channels = 24;
            CH40: channels = 40;
            CH48: channels = 48;
`else
            CH128: channels = 128;
            CH256: channels = 256;
            CH512: channels = 512;
`endif
            default: channels = 0;
        endcase
    endfunction

    task configure;
        input [2:0] cin, cout;
        input [10:0] size;
        input pool;
        begin
            cfg_in_ch = cin;
            cfg_on_ch = cout;
            cfg_size = size;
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
        if (!inference) begin
            $display();
            $display("===========Simulation Start=============");
            $display();
            result_fd = $fopen("core_results.txt", "w");
            if (!result_fd)
                $fatal(1, "Cannot open core_results.txt");
        end

        // Run from the repository root or pass +DATA_DIR=<path> to the simulator.
        if (!$value$plusargs("DATA_DIR=%s", data_dir))
`ifdef COMPRESSED
            data_dir = "tb/core/data_compressed";
`else
            data_dir = "tb/core/data";
`endif

        repeat (2) @(negedge clk);
        rst_n = 1;

        if (first_layer < 1 || first_layer > last_layer || last_layer > 12)
            $fatal(1, "Expected 1 <= START_LAYER <= END_LAYER <= 12, got %0d..%0d",
                   START_LAYER, END_LAYER);

        if (inference) begin
            path = "tb/core/input/act_layer0_in.txt";
            require_file;
            $readmemb(path, l0_act_mem, 0, 1023);

            $sformat(path, "%0s/weight_layer0.txt", data_dir);
            require_file;
            $readmemb(path, l0_w_mem, 0, 9 * L0_OUT_CH - 1);

            $sformat(path, "%0s/mn_layer0.txt", data_dir);
            require_file;
            $readmemb(path, l0_mn_mem, 0, (L0_OUT_CH / 8) - 1);

            for (oc = 0; oc < L0_OUT_CH; oc = oc + 1) begin
                l0_m_s = l0_mn_mem[oc >> 3][(oc & 7) * 32 + 17 +: 15];
                l0_n_s = l0_mn_mem[oc >> 3][(oc & 7) * 32 +: 17];
                for (h = 0; h < 32; h = h + 1) begin
                    for (w = 0; w < 32; w = w + 1) begin
                        l0_psum = 0;
                        for (kh = 0; kh < 3; kh = kh + 1) begin
                            for (kw = 0; kw < 3; kw = kw + 1) begin
                                ih = h + kh - 1;
                                iw = w + kw - 1;
                                if (ih >= 0 && ih < 32 && iw >= 0 && iw < 32) begin
                                    for (ic = 0; ic < 3; ic = ic + 1) begin
                                        l0_a_s = {1'b0, l0_act_mem[ih * 32 + iw][ic * 4 +: 4]};
                                        l0_w_s = l0_w_mem[(kh * 3 + kw) * L0_OUT_CH + oc][ic * 4 +: 4];
                                        l0_psum = l0_psum + l0_a_s * l0_w_s;
                                    end
                                end
                            end
                        end
                        l0_acc = l0_psum * l0_m_s + l0_n_s;
                        l0_shifted = l0_acc >>> F;
                        if (l0_shifted <= 0)
                            l0_q = 4'd0;
                        else if (l0_shifted >= 15)
                            l0_q = 4'd15;
                        else
                            l0_q = l0_shifted[3:0];

                        dut.sram_act_inst.mem[(oc >> 3) * 1024 + h * 32 + w][(oc & 7) * 4 +: 4] = l0_q;
                    end
                end
            end
        end

        for (layer = first_layer; layer <= last_layer; layer = layer + 1) begin
            // Input channels, output channels, spatial pixel count, pooling.
            case (layer)
`ifdef COMPRESSED
                1:      configure(CH24, CH40, 1024, 1);
                2:      configure(CH40, CH40,  256, 0);
                3:      configure(CH40, CH64,  256, 1);
                4:      configure(CH64, CH64,   64, 0);
                5:      configure(CH64, CH64,   64, 0);
                6:      configure(CH64, CH24,   64, 1);
                7:      configure(CH24, CH8,    16, 0);
                8:      configure(CH8,  CH8,    16, 0);
                9:      configure(CH8,  CH24,   16, 1);
                10, 11: configure(CH24, CH24,    4, 0);
                12:     configure(CH24, CH48,    4, 1);
`else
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
`endif
            endcase

            if (layer == first_layer && !inference) begin
                $sformat(path, "%0s/act_layer%0d_in.txt", data_dir, layer);
                require_file;
                $readmemb(path, dut.sram_act_inst.mem, 0,
                          cfg_size * channels(cfg_in_ch) / 8 - 1);
            end

            // Each input/output channel pair has nine weights (a 3 x 3 kernel).
            // Eight weights fit in one word. The last $readmemb address is inclusive.
            $sformat(path, "%0s/weight_layer%0d.txt", data_dir, layer);
            require_file;
            $readmemb(path, dut.sram_w_inst.mem, 0,
                      9 * channels(cfg_in_ch) * channels(cfg_on_ch) / 8 - 1);

            // Each MN word packs the scale and offset pairs for eight output channels.
            $sformat(path, "%0s/mn_layer%0d.txt", data_dir, layer);
            require_file;
            $readmemb(path, dut.sram_mn_inst.mem, 0,
                      channels(cfg_on_ch) / 8 - 1);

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

            if (!inference) begin
                // Eight output channels share a word; pooling quarters the pixel count.
                out_words = cfg_size * channels(cfg_on_ch) / 8;
                if (cfg_pool_en)
                    out_words = out_words / 4;

                if (layer == 12)
                    $sformat(path, "%0s/act_layer12_out.txt", data_dir);
                else
                    $sformat(path, "%0s/act_layer%0d_in.txt", data_dir, layer + 1);

                require_file;

                // Fill expected words with X first so a short file leaves a detectable hole.
                for (addr = 0; addr < out_words; addr = addr + 1)
                    golden[addr] = 32'bx;

                $readmemb(path, golden, 0, out_words - 1);

                for (addr = 0; addr < out_words; addr = addr + 1) begin
                    // Reduction XOR yields X if any expected bit is unknown. Case inequality
                    // also flags an unknown SRAM bit when the expected word is known.
                    if ((^golden[addr] === 1'bx) ||
                        dut.sram_act_inst.mem[addr] !== golden[addr])
                        $fatal(1, "Layer %0d address %0d expected %h got %h",
                               layer, addr, golden[addr], dut.sram_act_inst.mem[addr]);
                end

                // Print to the terminal and save the same message to the text file.
                $display("Layer %0d passed (%0d words, cycle = %0d)",
                         layer, out_words, cycles);

                $fdisplay(result_fd, "Layer %0d passed (%0d words, cycle = %0d)",
                          layer, out_words, cycles);
                $fflush(result_fd);
            end
        end

        if (last_layer == 12) begin
            $sformat(path, "%0s/fc_weight.txt", data_dir);
            require_file;
            $readmemh(path, fc_w, 0, 10 * FC_IN_CH - 1);

            $sformat(path, "%0s/fc_bias.txt", data_dir);
            require_file;
            $readmemh(path, fc_b, 0, 9);

            pred_class = 0;
            max_score = 0;
            // $display("############ FC Classification Result ############");
            // $fdisplay(result_fd, "############ FC Classification Result ############");
            for (cls = 0; cls < 10; cls = cls + 1) begin
                fc_score = {{32{fc_b[cls][31]}}, fc_b[cls]}; // sign-extend 32b -> 64b
                for (ch = 0; ch < FC_IN_CH; ch = ch + 1) begin
                    // sram_act is 32-bit wide (8 channels per word)
                    act_val_signed = {1'b0, dut.sram_act_inst.mem[ch >> 3][(ch & 7)*4 +: 4]};
                    fc_score = fc_score + act_val_signed * fc_w[cls * FC_IN_CH + ch];
                end
                // $display("Class %0d score: %f", cls, $itor(fc_score) / 65536.0);
                // $fdisplay(result_fd, "Class %0d score: %f", cls, $itor(fc_score) / 65536.0);
                if (cls == 0 || fc_score > max_score) begin
                    max_score = fc_score;
                    pred_class = cls;
                end
            end
            // $display("Predicted Class = %0d", pred_class);
            // $fdisplay(result_fd, "Predicted Class = %0d", pred_class);
            if (!inference) $display();
            $write("Predicted class : ");
            case(pred_class) 
                4'd0: $display("airplane");
                4'd1: $display("car");
                4'd2: $display("bird");
                4'd3: $display("cat");
                4'd4: $display("deer");
                4'd5: $display("dog");
                4'd6: $display("frog");
                4'd7: $display("horse");
                4'd8: $display("ship");
                4'd9: $display("truck");
            endcase
        end
        if (!inference) begin
            $display();
            $display("===========Simulation End===============");
            $display();
            $fclose(result_fd);
        end
        $finish;
    end
endmodule