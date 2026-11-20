// Created by prof. Mingu Kang @VVIP Lab in UCSD ECE department
// Please do not spread this code without permission 

module mac_tile (clk, out_s, in_w, out_e, in_n, inst_w, inst_e, reset, clear_weight);

        parameter bw = 4;
        parameter psum_bw = 16;

        output [psum_bw-1:0] out_s;
        input  [bw-1:0] in_w; // inst[1]:execute, inst[0]: kernel loading
        output [bw-1:0] out_e; 
        input  [1:0] inst_w;
        output [1:0] inst_e;
        input  [psum_bw-1:0] in_n;
        input  clk;
        input  reset, clear_weight;

        reg [bw-1:0] a_q, b_q;
        reg [psum_bw-1:0] c_q;
        reg load_ready_q;
        reg [1:0] inst_q;
        wire [psum_bw-1:0] mac_out;

        assign out_e = a_q;
        assign out_s = mac_out;

        assign inst_e = inst_q;

        mac #(.bw(bw), .psum_bw(psum_bw)) mac_instance (
                .a(a_q), 
                .b(b_q),
                .c(c_q),
                .out(mac_out)
        ); 

        always @(posedge clk) begin
                if(reset)begin
                        a_q <= 0;
                        b_q <= 0;
                        c_q <= 0;
                        inst_q <= 0;
                        load_ready_q <= 1;
                end else begin
                        if(inst_w[0] | inst_w[1]) a_q <= in_w; 
                        if (clear_weight) begin
                                b_q <= 0;
                                load_ready_q <= 1;
                        end else if(inst_w[0] & load_ready_q) begin
                                b_q <= in_w;
                                load_ready_q <= 0;
                        end
                        c_q <= in_n;
                        inst_q <= (load_ready_q == 0) ? inst_w : {inst_w[1], inst_q[0]};
                end
        end
endmodule
