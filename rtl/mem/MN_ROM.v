module MN_ROM(
    input [3:0] addr // 13 entries
    output [`M_bw+`N_bw-1:0] MN // {M, N}
);
always @(*) begin
    case(addr)
        0: MN = {`M_bw'd, `N_bw'd }; // M = MN[N_bw +: M_bw], N = MN[0 +: N_bw]
        1: MN = {`M_bw'd, `N_bw'd };
        ...
        13: MN = {`M_bw'd, `N_bw'd };
        default = 0;
    endcase
end


endmodule