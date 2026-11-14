module MN_param(
    input [3:0] addr // 13 entries
    output [31:0] MN // {M, N}
);
always @(*) begin
    case(addr)
        0: MN = 32'h;
        1: MN = 32'h;
        ...
        13: MN = 32'h;
        default = 0;
    endcase
end


endmodule