//this code is generate automatically by https://www.ghsi.de/CRC/index.php?
//for compare.
// (verbatim copy of tb/crc_7.v from the OpenCores / freecores configurable_crc_core repository; used here as the
//  author's golden reference for datw=8, coff=8'b1000_1001, i.e. CRC-7 = x7 + x3 + 1)
module crc_7(
    input    clk, rst,
    input    crc_en,
    input    sda_i,
    output   reg [ 6: 0] crc_o
    );

    wire  inv = sda_i ^ crc_o[6];
    //CRC-7	= x7 + x3 + 1 
    always @(posedge clk or posedge rst)  begin
        if (rst) begin
            crc_o <= 0;           
        end
        else begin
            if (crc_en == 1)  begin
                crc_o[6] <= crc_o[5];
                crc_o[5] <= crc_o[4];
                crc_o[4] <= crc_o[3];
                crc_o[3] <= crc_o[2] ^ inv;
                crc_o[2] <= crc_o[1];
                crc_o[1] <= crc_o[0];
                crc_o[0] <= inv;
            end
        end
     end
   
endmodule
