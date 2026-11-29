module synch (
  input  logic clk,
  input  logic d,
  output logic q
);
  logic meta;

  always_ff @(posedge clk) begin
    meta <= d;
    q <= meta;
  end
endmodule

module seg7_decoder (
  input  logic [3:0] a,
  output logic [6:0] y
);
  logic [6:0] seg_on;

  always_comb begin
    case (a)
      4'd0:    seg_on = 7'b0111111;
      4'd1:    seg_on = 7'b0000110;
      4'd2:    seg_on = 7'b1011011;
      4'd3:    seg_on = 7'b1001111;
      4'd4:    seg_on = 7'b1100110;
      4'd5:    seg_on = 7'b1101101;
      4'd6:    seg_on = 7'b1111101;
      4'd7:    seg_on = 7'b0000111;
      4'd8:    seg_on = 7'b1111111;
      4'd9:    seg_on = 7'b1101111;
      default: seg_on = 7'b0000000;
    endcase
  end

  assign y = ~seg_on;
endmodule

module clk_div (
  input  logic clk,
  input  logic rst,
  output logic tick_1s
);
  logic [25:0] counter;

  assign tick_1s = (counter == 49_999_999);

  always_ff @(posedge clk) begin
    if (rst || counter == 49_999_999) 
	 counter <= 0;
    else                              
	 counter <= counter + 1;
  end
endmodule

module uart_tx #(
  parameter int CLK_FREQ = 50_000_000,
  parameter int BAUD_RATE = 115_200
)
  (
  input logic clk,
  input logic rst,
  input logic send,
  input logic [7:0] data,
  output logic tx,
  output logic busy
);
  
  localparam int CLK_PER_BIT = CLK_FREQ / BAUD_RATE;
  
  typedef enum logic [1:0] {
    IDLE,
    START,
    DATA,
    STOP
  }state_t;
  state_t state;
  
  logic [15:0] baud_cnt;
  logic [2:0]  bit_idx; 
  logic [7:0]  data_reg;
  
  wire bit_done = (baud_cnt == CLK_PER_BIT - 1);
  
  always_ff @(posedge clk) begin
    if (rst) begin
      state <= IDLE;
      baud_cnt <= 0;
      bit_idx <= 0;
      data_reg <= 0;
  end else begin
    case (state)
      IDLE: if (send) begin
        data_reg <= data;
        baud_cnt <= 0;
        state <= START;
      end
      START: if (bit_done) begin
        baud_cnt <= 0;
        bit_idx <= 0;
        state <= DATA;
      end else 
        baud_cnt <= baud_cnt + 1;
      DATA: if (bit_done) begin
        baud_cnt <= 0;
        if (bit_idx == 7)
          state <= STOP;
        else 
          bit_idx <= bit_idx + 1;
      end else 
        baud_cnt <= baud_cnt + 1;
      STOP: if (bit_done) begin
        baud_cnt <= 0;
        state <= IDLE;
      end else 
        baud_cnt <= baud_cnt + 1;
    endcase
  end
  end
  
  always_comb begin
    case(state)
      START: tx = 0;
      DATA: tx = data_reg[bit_idx];
      default: tx = 1;
    endcase
  end
  
    assign busy = (state != IDLE);
  
endmodule

module uart_rx # (
  parameter int CLK_FREQ = 50_000_000,
  parameter int BAUD_RATE = 115_200
) 
  (
  input logic clk,
  input logic rst,
  input logic rx,
  output logic [7:0] rx_data,
  output logic rx_valid
  );
  
  localparam int CLK_PER_BIT = CLK_FREQ / BAUD_RATE;
  
  typedef enum logic [1:0] {
    IDLE,
    START,
    DATA,
    STOP
  } state_t;
  state_t state;
  
  logic [15:0] baud_cnt;
  logic [2:0]  bit_idx;
  logic [7:0]  shift;
  
  always_ff @(posedge clk) begin
    if (rst) begin
      state    <= IDLE;
      baud_cnt <= 0;
      bit_idx  <= 0;
      shift    <= 0;
      rx_data  <= 0;
      rx_valid <= 0;
    end else begin
      rx_valid <= 0;
      case (state)
        IDLE: if (rx == 0) begin
          baud_cnt <= 0;
          state    <= START;
        end
        START: if (baud_cnt == CLK_PER_BIT / 2 - 1) begin
          baud_cnt <= 0;
          if (rx == 0) begin
            bit_idx <= 0;
            state   <= DATA;
          end else
            state <= IDLE;
        end else
          baud_cnt <= baud_cnt + 1;
        DATA: if (baud_cnt == CLK_PER_BIT - 1) begin
          baud_cnt <= 0;
          shift    <= {rx, shift[7:1]};
          if (bit_idx == 7) state <= STOP;
          else              bit_idx <= bit_idx + 1;
        end else
          baud_cnt <= baud_cnt + 1;
        STOP: if (baud_cnt == CLK_PER_BIT - 1) begin
          baud_cnt <= 0;
          if (rx == 1) begin
            rx_data  <= shift;
            rx_valid <= 1;
          end
          state <= IDLE;
        end else
          baud_cnt <= baud_cnt + 1;
      endcase
    end
  end

endmodule
  

module uart (
  input logic clk,
  input logic rx,
  output logic tx,
  output logic [6:0] seg
);
  logic [3:0] por_cnt = 4'd0;
  logic rst;

  always_ff @(posedge clk) begin
    if (por_cnt != 4'hF) 
	 por_cnt <= por_cnt + 1;
  end
  assign rst = (por_cnt != 4'hF);

  logic tick_1s;
  clk_div u_div (
  .clk(clk),
  .rst(rst),
  .tick_1s(tick_1s)
  );

  logic busy;
  logic send;
  logic [7:0] data;
  
  uart_tx u_tx (
    .clk(clk),
    .rst(rst),
    .send(send),
    .data(data),
    .tx(tx),
    .busy(busy)
   );
  
  assign send = tick_1s;    
  
  logic rx_sync;
  
  synch u_rx_sync (
    .clk(clk),
    .d(rx),
    .q(rx_sync)
  );
  
  logic [7:0] rx_data;
  logic rx_valid;
  
  uart_rx u_rx (
    .clk(clk),
    .rst(rst),
    .rx(rx_sync),
    .rx_data(rx_data),
    .rx_valid(rx_valid)
  );
//// Приймач
  logic [3:0] digit;

always_ff @(posedge clk) begin
  if (rst)
    digit <= 0;
  else if (rx_valid)
    digit <= rx_data[3:0];
end
  
  seg7_decoder u_seg (
    .a(digit),
    .y(seg)
  );
//// Приймач
  
//// Передавач
  
  logic [3:0] idx;
  
  always_ff @(posedge clk) begin
  if (rst)
    idx <= 0;
  else if (tick_1s) begin
    if (idx == 12) // Межа для символів
      idx <= 0;
    else          
      idx <= idx + 1;
  end
end
  
  always_comb begin
    data = 8'h00;
  case (idx)
    0: data = 8'h48;
    1: data = 8'h45;
    2: data = 8'h4C;
    3: data = 8'h4C;
    4: data = 8'h4F;
    5: data = 8'h20;
    6: data = 8'h57;
    7: data = 8'h4F;
    8: data = 8'h52;
    9: data = 8'h4C;
    10: data = 8'h44;
    11: data = 8'h0D; // \r, курсор повертається на початок поточного рядка
    12: data = 8'h0A; // \n, курсор переходить на наступний рядок
  endcase
end
  
//// Передавач
  
endmodule