module sram_ctrl(
    input state;
    // psum
    input [psum_bw*col-1 : 0] psum_a;
    input [psum_bw*col-1 : 0] psum_b;

    output [psum_addr_bw-1 : 0] addr_a;
    output [psum_addr_bw-1 : 0] addr_b;
    
    // weight
    input [w_line_bw-1 : 0] i_w;
    output [w_line_bw-1 : 0] o_w;
    output [w_addr_bw-1 : 0] addr_w;

    input [psum_bw*col-1 : 0] psum_fifo;

    output [psum_bw*col-1 : 0] psum;
);

always @(*)begin

end

always @(posedge clk or negedge rst_n)begin
    if (!rst_n)begin

    end else begin

    end
end
endmodule