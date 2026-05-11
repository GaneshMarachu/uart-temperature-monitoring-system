module temp_uart_top(
    input clk,          // 50 MHz
    input rst,
    input vauxp7,
    input vauxn7,
    output tx,
    output reg lcd_e,
    output reg lcd_rs,
    output reg [7:0] data
);

//==================== XADC ====================//
wire [15:0] data_adc_wire;
reg [6:0] addr_in = 7'b0010111;
wire ready;

reg [7:0] temp = 0;

xadc_wiz_0 xadc1 (
.daddr_in(addr_in),
.den_in(1'b1),
.di_in(16'b0),
.dwe_in(1'b0),
.do_out(data_adc_wire),
.drdy_out(ready),
.dclk_in(clk),

.vauxp7(vauxp7),
.vauxn7(vauxn7),

.vp_in(1'b0),
.vn_in(1'b0),

.busy_out(),
.channel_out(),
.eoc_out(),
.eos_out(),
.alarm_out()
);

always @(posedge clk) begin
    if (ready)
        temp <= (data_adc_wire[15:4] * 330) / 4096;
end

//================ ASCII CONVERSION =================//
reg [7:0] d1, d2, d3;

always @(posedge clk) begin
    d1 <= (temp / 100) + 48;
    d2 <= ((temp / 10) % 10) + 48;
    d3 <= (temp % 10) + 48;
end

//================ UART =================//
reg [7:0] tx_data;
reg start = 0;
wire busy;

uart_tx uart_inst (
    .clk(clk),
    .rst(rst),
    .data_in(tx_data),
    .start(start),
    .baud_sel(1'b1),   // 9600 baud
    .tx(tx),
    .busy(busy)
);

//================ UART FSM =================//
reg [3:0] state = 0;
reg [31:0] delay = 0;

always @(posedge clk) begin
    start <= 0;

    // delay for readability (~0.2 sec)
    if (delay < 10_000_000)
        delay <= delay + 1;
    else begin
        delay <= 0;

        if (!busy) begin
            case(state)
                0: tx_data <= "T";
                1: tx_data <= "E";
                2: tx_data <= "M";
                3: tx_data <= "P";
                4: tx_data <= ":";
                5: tx_data <= d1;
                6: tx_data <= d2;
                7: tx_data <= d3;
                8: tx_data <= "\n";
            endcase

            start <= 1;
            state <= (state == 8) ? 0 : state + 1;
        end
    end
end

//================ LCD =================//
reg [7:0] datas [1:20];
integer i = 0;
integer j = 1;

initial begin
 datas[1] = 8'h38;
 datas[2] = 8'h0c;
 datas[3] = 8'h06;
 datas[4] = 8'h01;
 datas[5] = 8'h81;

 datas[6]  = "T";
 datas[7]  = "E";
 datas[8]  = "M";
 datas[9]  = "P";
 datas[10] = "E";
 datas[11] = "R";
 datas[12] = "A";
 datas[13] = "T";
 datas[14] = "U";
 datas[15] = "R";
 datas[16] = "E";
 datas[17] = ":";
 datas[18] = ":";
 datas[19] = ":";
end

always @(posedge clk) begin

 if (i <= 1000000) begin
  i <= i + 1;
  lcd_e <= 1;

  if (j < 18)
   data <= datas[j];
  else if (j == 18)
   data <= d1;
  else if (j == 19)
   data <= d2;
  else if (j == 20)
   data <= d3;

 end
 else if (i < 2000000) begin
  i <= i + 1;
  lcd_e <= 0;
 end
 else begin
  i <= 0;
  j <= j + 1;
 end

 lcd_rs <= (j > 5);

 if (j == 21)
  j <= 5;

end

endmodule


module uart_tx (
    input clk,
    input rst,
    input [7:0] data_in,
    input start,
    input baud_sel,
    output reg tx,
    output reg busy
);

    reg [15:0] baud_div;
    reg [15:0] baud_cnt = 0;
    reg baud_tick;

always @(*) begin
    case (baud_sel)
        1'b0: baud_div = 5208;  
        1'b1: baud_div = 434;   
    endcase
end 

always @(posedge clk) begin
    if (baud_cnt >= baud_div) begin
        baud_cnt <= 0;
        baud_tick <= 1;
    end else begin
        baud_cnt <= baud_cnt + 1;
        baud_tick <= 0;
    end
end

reg [3:0] bit_idx = 0;
reg [9:0] shift_reg;

always @(posedge clk or posedge rst) begin
    if (rst) begin
        tx <= 1;
        busy <= 0;
        bit_idx <= 0;
    end else if (start && !busy) begin
        shift_reg <= {1'b1, data_in, 1'b0};
        busy <= 1;
        bit_idx <= 0;
    end else if (baud_tick && busy) begin
        tx <= shift_reg[0];
        shift_reg <= shift_reg >> 1;
        bit_idx <= bit_idx + 1;

        if (bit_idx == 9) begin
            busy <= 0;
            tx <= 1;
        end
    end
end

endmodule
