// Adapted from the author's divider_tb.v (freecores/signed_integer_divider).
// Only changes: file dumps removed, match/mismatch counters and $finish added.
module divider_tb();
reg clk=0,rst=0;
always #1 clk=~clk;
initial #10 rst=1;

reg [31:0] dividend=0,divisor=0;
reg start=0;
wire ready;
reg state_driver=0;
always@(posedge clk)
  if(rst)begin
    case(state_driver)
      0:begin start<=1; state_driver<=1; dividend<=$random; divisor<=$random; end
      1:if(ready)begin start<=0; state_driver<=0; end
    endcase
  end

wire [31:0] quotient,remainder;
wire sign_q,sign_r;
assign sign_q=dividend[31]^divisor[31];
assign sign_r=dividend[31];
reg [62:0] PR=0;
wire [31:0] absdd;
assign absdd = dividend[31] ? (~dividend)+32'd1 : dividend;
wire [31:0] DR;
assign DR=divisor[31]?(~divisor)+32'd1:divisor;
reg [31:0] q_tb=0,r_tb=0;
integer i;
always@* begin
  PR={31'd0,absdd};
  for(i=31;i>=0;i=i-1)begin
    if(PR[62:31]>=DR)begin
      PR[62:31]=PR[62:31]-DR;
      if(i!=0)PR=PR<<1;
      q_tb[i]=1;
    end
    else begin
      q_tb[i]=0;
      if(i!=0)PR=PR<<1;
    end
  end
  q_tb=sign_q?(~q_tb)+32'd1:q_tb;
  r_tb=sign_r?(~PR[62:31])+32'd1:PR[62:31];
end

integer nq_ok=0,nq_bad=0,nr_ok=0,nr_bad=0,ndiv=0;
always@(posedge clk)
  if(rst && ready)begin
    ndiv=ndiv+1;
    if(quotient==q_tb) nq_ok=nq_ok+1; else begin nq_bad=nq_bad+1;
      if(nq_bad<=3) $display("q mismatch: %0d / %0d got q=%0d exp q=%0d (r got %0d exp %0d)", $signed(dividend),$signed(divisor),$signed(quotient),$signed(q_tb),$signed(remainder),$signed(r_tb)); end
    if(remainder==r_tb) nr_ok=nr_ok+1; else nr_bad=nr_bad+1;
  end
initial begin #200000; $display("divisions=%0d  quotient ok=%0d bad=%0d | remainder ok=%0d bad=%0d", ndiv,nq_ok,nq_bad,nr_ok,nr_bad); $finish; end

divider_dshift divider_0(clk,rst,dividend,divisor,start,ready,quotient,remainder);
endmodule
