// TESTBENCH SELF-TEST FIXTURE ONLY. Not team RTL or FPGA implementation.
// Independent small integer convolution model. It reads actual initialized
// input/W/MN SRAM and computes outputs; it never reads golden files.
`timescale 1ns/1ps
module alpha_fixture_mem32;
  reg [31:0] mem[0:8191];
endmodule
module alpha_fixture_weights;
  reg [31:0] mem[0:294911];
endmodule
module alpha_fixture_mn;
  reg [255:0] mem[0:63];
endmodule
module core(input clk,input rst_n,input start,output reg done,
  input [2:0] cfg_in_ch,input [2:0] cfg_on_ch,input [5:0] cfg_width,input cfg_pool_en);
  alpha_fixture_mem32 sram_act_inst();
  alpha_fixture_weights sram_w_inst();
  alpha_fixture_mn sram_mn_inst();
  reg busy=0,corrupted=0;
  integer ci,co,wid,pool_enable,layers_started=0;
  integer activation[0:63][0:15],quantized[0:63][0:15];
  function automatic integer channels(input [2:0] code);
    case(code)
      0:channels=8;1:channels=64;2:channels=128;3:channels=256;4:channels=512;
      default:channels=0;
    endcase
  endfunction
  initial if(!$test$plusargs("TB_SELF_TEST")) $fatal(1,"REFERENCE_FIXTURE requires explicit TB_SELF_TEST labelling");
  task automatic calculate;
    integer ch,o,y,x,ky,kx,yy,xx,addr,code,a,b,out_w,limit,vec;
    reg [31:0] packed_word;
    reg [255:0] mn;
    longint signed sum,m,n,value,best;
    begin
      if(ci>64 || co>64 || wid>4) $fatal(1,"REFERENCE_FIXTURE supports only small synthetic cases");
      for(ch=0;ch<ci;ch=ch+1)
        for(y=0;y<wid;y=y+1) for(x=0;x<wid;x=x+1) begin
          packed_word=sram_act_inst.mem[(ch/8)*wid*wid+y*wid+x];
          activation[ch][y*wid+x]=(packed_word>>((ch%8)*4))&15;
        end
      for(o=0;o<co;o=o+1) begin
        mn=sram_mn_inst.mem[o/8];
        if($test$plusargs("TB_UNSIGNED_M")) m=mn[(o%8)*32+18 +: 14];
        else m=$signed(mn[(o%8)*32+18 +: 14]);
        n=$signed(mn[(o%8)*32 +: 18]);
        for(y=0;y<wid;y=y+1) for(x=0;x<wid;x=x+1) begin
          sum=0;limit=$test$plusargs("TB_SKIP_INPUT_TILES")?8:ci;
          for(ch=0;ch<limit;ch=ch+1)
            for(ky=0;ky<3;ky=ky+1) for(kx=0;kx<3;kx=kx+1) begin
              yy=y+ky-1;xx=x+kx-1;
              if(yy>=0 && yy<wid && xx>=0 && xx<wid) begin
                a=activation[ch][yy*wid+xx];
                addr=(((ky*3+kx)*(co/8)+o/8)*(ci/8)+ch/8)*8+o%8;
                packed_word=sram_w_inst.mem[addr];code=(packed_word>>((ch%8)*4))&15;
                b=(code>=8)?code-16:code;sum=sum+a*b;
              end
            end
          if($test$plusargs("TB_IGNORE_MN")) value=sum;
          else value=(m*sum+n+($test$plusargs("TB_NO_ROUND")?64'sd0:64'sd2048))>>>12;
          if(value<0) value=0;else if(value>15) value=15;
          quantized[o][y*wid+x]=value;
        end
      end
      out_w=pool_enable?wid/2:wid;
      limit=$test$plusargs("TB_SKIP_OUTPUT_TILES")?8:co;
      for(o=0;o<limit;o=o+8)
        for(y=0;y<out_w;y=y+1) for(x=0;x<out_w;x=x+1) begin
          packed_word=0;
          for(ch=0;ch<8;ch=ch+1) begin
            if(!pool_enable) best=quantized[o+ch][y*wid+x];
            else begin
              best=quantized[o+ch][(2*y)*wid+2*x];
              if(!$test$plusargs("TB_BAD_POOL"))
                for(yy=0;yy<2;yy=yy+1) for(xx=0;xx<2;xx=xx+1)
                  if(quantized[o+ch][(2*y+yy)*wid+2*x+xx]>best)
                    best=quantized[o+ch][(2*y+yy)*wid+2*x+xx];
            end
            packed_word[ch*4 +: 4]=best[3:0];
          end
          sram_act_inst.mem[(o/8)*out_w*out_w+y*out_w+x]=packed_word;
        end
    end
  endtask
  always @(posedge clk) begin
    if(!rst_n) begin done<=0;busy<=0;end
    else begin
      done<=0;
      if(start) begin
        if(busy) $fatal(1,"FIXTURE_START_BUSY");
        ci=channels(cfg_in_ch);co=channels(cfg_on_ch);wid=cfg_width;pool_enable=cfg_pool_en;
        busy<=1;layers_started=layers_started+1;
      end else if(busy) begin
        calculate();busy<=0;
        if($test$plusargs("TB_UNKNOWN_DONE")) done<=1'bx;
        else if(!$test$plusargs("TB_STALL_DONE")) done<=1;
      end
    end
  end
  always @(negedge clk) if(done && layers_started==1 && !corrupted && $test$plusargs("TB_BREAK_CHAIN")) begin
    // Corrupt AFTER the first output check, before the next input check.
    sram_act_inst.mem[0]=sram_act_inst.mem[0]^32'd1;corrupted=1;
  end
endmodule
