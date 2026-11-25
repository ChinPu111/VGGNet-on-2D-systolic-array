module fifo #(
    parameter DATA_WIDTH = 4,
    parameter DEPTH      = 32*32
)(clk, rst_n, in, out, rd, wr, o_full, o_empty);
    input clk;
    input rst_n;

    input [DATA_WIDTH-1:0] in;
    output reg [DATA_WIDTH-1:0] out;

    input rd;
    input wr;

    output o_full;
    output o_empty;

    reg [$clog2(DEPTH):0] w_ptr;
    reg [$clog2(DEPTH):0] r_ptr;
    reg [DATA_WIDTH-1:0] data [0:DEPTH-1];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            w_ptr <= 0;
            r_ptr <= 0;
        end
        else begin
            if (wr & !o_full) begin
                data[w_ptr[DEPTH-1:0]] <= in;
                w_ptr <= w_ptr + 1'b1;
                end
            if (rd & !o_empty) begin
                out <= data[r_ptr[DEPTH-1:0]];
                r_ptr <= r_ptr + 1'b1;
                end
        end
    end

    assign o_empty = (w_ptr == r_ptr);
    assign o_full = (w_ptr[DEPTH] != r_ptr[DEPTH]) && (w_ptr[DEPTH-1:0] == r_ptr[DEPTH-1:0]);

endmodule