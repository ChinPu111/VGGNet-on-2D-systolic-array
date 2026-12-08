module fifo #(
    parameter DATA_WIDTH = 4,
    parameter DEPTH      = 32*32
)(clk, rst_n, in, out, rd, wr, o_full, o_empty);
    input clk;
    input rst_n;

    input [DATA_WIDTH-1:0] in;
    output [DATA_WIDTH-1:0] out;

    input rd;
    input wr;

    output o_full;
    output o_empty;

    localparam ADDR_WIDTH = $clog2(DEPTH);
    reg [ADDR_WIDTH:0] w_ptr;
    reg [ADDR_WIDTH:0] r_ptr;
    reg [DATA_WIDTH-1:0] data [0:DEPTH-1];

    assign out = data[r_ptr[ADDR_WIDTH-1:0]];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            w_ptr <= 0;
            r_ptr <= 0;
        end
        else begin
            if (wr & !o_full) begin
                data[w_ptr[ADDR_WIDTH-1:0]] <= in;
                w_ptr <= w_ptr + 1'b1;
                end
            if (rd & !o_empty) begin
                r_ptr <= r_ptr + 1'b1;
                end
        end
    end

    assign o_empty = (w_ptr == r_ptr);
    assign o_full = (w_ptr[ADDR_WIDTH] != r_ptr[ADDR_WIDTH]) && (w_ptr[ADDR_WIDTH-1:0] == r_ptr[ADDR_WIDTH-1:0]);

endmodule