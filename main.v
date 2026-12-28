//------------------------------------------------------------------
//-- Verilog template
//-- Top entity
//-- Board: Nandland go-board
//------------------------------------------------------------------
`default_nettype none

//-- Template for the top entity
module top (
    input wire CLK,
    input wire [3:0] SW,
    input wire RX,
    output wire TX,  // uart pins
    output wire [3:0] LED,
    output wire [6:0] SEG1,
    SEG2
);

  // debounce all btns
  wire [3:0] w_debounced_btn;
  btn_debounce debounce_btn1 (
      .i_clk(CLK),
      .i_btn(SW[0]),
      .o_btn(w_debounced_btn[0])
  );
  btn_debounce debounce_btn2 (
      .i_clk(CLK),
      .i_btn(SW[1]),
      .o_btn(w_debounced_btn[1])
  );
  btn_debounce debounce_btn3 (
      .i_clk(CLK),
      .i_btn(SW[2]),
      .o_btn(w_debounced_btn[2])
  );
  btn_debounce debounce_btn4 (
      .i_clk(CLK),
      .i_btn(SW[3]),
      .o_btn(w_debounced_btn[3])
  );


  // create UART rx block
  wire w_uart_rx_data_valid;
  wire [7:0] w_uart_rx_data;
  uart_rx u_rx (
      .i_clk(CLK),
      .i_data(RX),
      .i_reset(1'b0),
      .o_data_valid(w_uart_rx_data_valid),
      .o_data(w_uart_rx_data)
  );

  localparam WORD_SIZE = 8;
  localparam RAM_SIZE  = 5000;
  (* ram_style = "block" *)
  reg [WORD_SIZE-1:0] r_ram_data [RAM_SIZE-1:0];
  reg [WORD_SIZE-1:0] r_ram_read;
  reg [$clog2(RAM_SIZE):0] r_ram_data_index = '0, r_ram_data_print_index = '0;

  localparam ENTER_ASCII = 8'hd;

  reg [WORD_SIZE-1:0] r_SEG1_disp = '0, r_SEG2_disp = '0;

  localparam RX_STATE = 0, PRINT_STATE = 1;
  reg [3:0] r_state = RX_STATE;
  reg r_disp_zero = 0;

  always @(posedge CLK) begin
    case (r_state)
      RX_STATE: begin
        r_disp_zero = 0;
        w_reset_print_count <= 1;
        if (w_uart_rx_data_valid) begin

          if (w_uart_rx_data == ENTER_ASCII) begin
            if (r_ram_data_index > 0) begin
              r_state <= PRINT_STATE;
              if (r_forwards_print) begin
                r_ram_data_print_index <= r_ram_data_index;
                r_SEG1_disp <= r_SEG2_disp;
                r_SEG2_disp <= '0;
              end else begin
                r_ram_data_print_index <= '0;
                r_SEG1_disp <= '0;
                r_SEG2_disp <= '0;
              end
            end
          end else begin
            if (r_ram_data_index < RAM_SIZE - 1) begin
              r_ram_data[r_ram_data_index] <= w_uart_rx_data;
              r_ram_data_index <= r_ram_data_index + 1'b1;


              //latch in the seg data
              r_SEG2_disp <= w_uart_rx_data;
              r_SEG1_disp <= r_SEG2_disp;
            end
          end
        end
      end
      PRINT_STATE: begin
        w_en_print_count <= 1;
        w_reset_print_count <= 0;

        if (r_forwards_print) begin
          r_ram_read  <= r_ram_data[r_ram_data_print_index-1];
          r_SEG1_disp <= r_ram_read;

          if (r_ram_data_print_index > 0) begin
            if (w_print_count_hit) begin
              r_ram_data_print_index <= r_ram_data_print_index - 1'b1;
              w_reset_print_count <= 1;

              r_SEG2_disp <= r_SEG1_disp;
            end
          end else if (r_ram_data_print_index == 0 && !r_disp_zero) begin
            if (w_print_count_hit) begin
              w_reset_print_count <= 1;
              r_SEG2_disp <= r_SEG1_disp;
              r_disp_zero <= 1;
            end
          end else begin
            r_state <= RX_STATE;
            r_ram_data_index <= '0;
            r_ram_data_print_index <= '0;

            r_SEG2_disp <= '0;
            r_SEG1_disp <= '0;
          end
        end else begin
          r_ram_read  <= r_ram_data[r_ram_data_print_index];
          r_SEG2_disp <= r_ram_read;

          if (r_ram_data_print_index < r_ram_data_index) begin
            if (w_print_count_hit) begin
              r_ram_data_print_index <= r_ram_data_print_index + 1'b1;
              w_reset_print_count <= 1;

              r_SEG1_disp <= r_SEG2_disp;
            end
          end else if (r_ram_data_print_index == r_ram_data_index && !r_disp_zero) begin
            if (w_print_count_hit) begin
              w_reset_print_count <= 1;
              r_SEG1_disp <= '0;
              r_disp_zero <= 1;
            end
          end else begin
            r_state <= RX_STATE;
            r_ram_data_index <= '0;
            r_ram_data_print_index <= '0;
            r_SEG1_disp <= '0;
            r_SEG2_disp <= '0;
          end
        end

      end
    endcase
  end

  reg r_forwards_print = 0;
  always @(posedge CLK)
    r_forwards_print <= (w_debounced_btn[2] && r_state == RX_STATE) ? ~r_forwards_print : r_forwards_print;

  reg w_reset_print_count = 0, w_en_print_count = 0;
  wire w_print_count_hit;
  count_to print_count (
      .clk(CLK),
      .reset(w_reset_print_count),
      .enable(w_en_print_count | w_print_count_hit),
      .count_to(10_500_000),
      .count_hit(w_print_count_hit)
  );

  wire w_tx_send = (r_state == PRINT_STATE) && w_print_count_hit;
  wire [WORD_SIZE-1:0] w_uart_tx_data = r_forwards_print ? r_SEG1_disp : r_SEG2_disp;

  // create uart tx
  uart_tx u_tx (
      .i_clk(CLK),
      .i_reset(1'b0),
      .i_send(w_tx_send),
      .i_data(w_uart_tx_data),
      .o_data(TX)
  );


  reg r_mute_SEG1 = 0, r_mute_SEG2 = 0;
  // write the segs
  ascii_to_7seg ascii_seg1 (
      .i_clk(CLK),
      .i_code(r_SEG1_disp),
      .i_mute_seg(r_mute_SEG1),
      .o_seg(SEG1)
  );

  ascii_to_7seg ascii_seg2 (
      .i_clk(CLK),
      .i_code(r_SEG2_disp),
      .i_mute_seg(r_mute_SEG2),
      .o_seg(SEG2)
  );

  assign LED = r_ram_data_index[3:0] - r_ram_data_print_index[3:0];

endmodule
