`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: Xu Zhang (zhangxu415@mails.ucas.ac.cn)
// 
// Create Date: 06/14/2018 11:39:09 AM
// Design Name: 
// Module Name: dma_core
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module engine_core #(
	parameter integer  DATA_WIDTH       = 32
)
(
	input    clk,
	input    rst,
	
	output reg [31:0]       src_base,
	output reg [31:0]       dest_base,
	output reg [31:0]       tail_ptr,
	output reg [31:0]       head_ptr,
	output reg [31:0]       dma_size,
	output reg [31:0]       ctrl_stat,

	input  [31:0]	    reg_wr_data,
	input  [ 5:0]       reg_wr_en,
  
	output              intr,
  
	output reg [31:0]   rd_req_addr,
	output [ 4:0]       rd_req_len,
	output              rd_req_valid,
	
	input               rd_req_ready,
	input  [31:0]       rd_rdata,
	input               rd_last,
	input               rd_valid,
	output              rd_ready,
	
	output reg [31:0]   wr_req_addr,
	output [ 4:0]       wr_req_len,
	output              wr_req_valid,
	input               wr_req_ready,
	output [31:0]       wr_data,
	output              wr_valid,
	input               wr_ready,
	output              wr_last,
	
	output              fifo_rden,
	output [31:0]       fifo_wdata,
	output              fifo_wen,
	
	input  [31:0]       fifo_rdata,
	input               fifo_is_empty,
	input               fifo_is_full
);
	// TODO: Please add your logic design here
  wire EN;
  assign EN   = ctrl_stat[0];
  assign intr = ctrl_stat[31];
//处理cpu的输入
  always @(posedge clk) begin
	if(rst) begin
		src_base  <= 32'b0;
		dest_base <= 32'b0;
		tail_ptr  <= 32'b0;
		head_ptr  <= 32'b0;
		dma_size  <= 32'b0;
		ctrl_stat <= 32'b0;
	end
	else if(EN & (WR_current==WR_req) & RD_brust_cnt==brust_count & WR_brust_cnt==brust_count) begin
		tail_ptr <= tail_ptr + dma_size;
		ctrl_stat[31] <= 1'b1;
	end
	else begin
		if(reg_wr_en[0]) src_base <= reg_wr_data;
		else if(reg_wr_en[1]) dest_base <= reg_wr_data;
		else if(reg_wr_en[2]) tail_ptr  <= reg_wr_data;
		else if(reg_wr_en[3]) head_ptr  <= reg_wr_data;
		else if(reg_wr_en[4]) dma_size  <= reg_wr_data;
		else if(reg_wr_en[5]) ctrl_stat <= reg_wr_data;
	end
  end

//读引擎
  localparam RD_idle = 3'b001,
             RD_req  = 3'b010,
			 RD_work = 3'b100;

  reg [2:0] RD_current;
  reg [2:0] RD_next;

 //第一段
  always @(posedge clk) begin
	if(rst)
	  RD_current <= RD_idle;
	else
	  RD_current <= RD_next;
  end
 //第二段
  always @(*) begin
	case(RD_current)
	  RD_idle:begin
		if(EN & (WR_current == WR_idle) & (head_ptr!=tail_ptr))
		  RD_next = RD_req;
		else 
		  RD_next = RD_idle;
	  end 
	  RD_req:begin
		if(rd_req_ready & rd_req_valid)
		  RD_next = RD_work;
		else if(RD_brust_cnt == brust_count)
		  RD_next = RD_idle;
		else
		  RD_next = RD_req;
	  end
	  RD_work:begin
		if(rd_ready & rd_valid & (fifo_is_full!=1) & rd_last)
		  RD_next = RD_req;
		else
		  RD_next = RD_work;
	  end
	  default:
	      RD_next = RD_idle;
	endcase
  end
 //第三段
  assign rd_req_valid = RD_current[1] & RD_brust_cnt!=brust_count & ~fifo_is_full;
  assign rd_ready     = RD_current[2] & ~fifo_is_full;
  always @(posedge clk)begin 
	if(RD_current[0] & WR_current[0] & head_ptr!=tail_ptr)
	  rd_req_addr <= src_base + tail_ptr;
	else if(RD_current[2] & rd_ready & rd_valid & rd_last)begin
		if(RD_brust_cnt==last_brust_cnt)
		  rd_req_addr <= rd_req_addr + dma_size[4:0];
		else
		  rd_req_addr <= rd_req_addr + 32'd32;
	end
  end
  always @(posedge clk)begin
	if(rst)
	  RD_brust_cnt <= 32'b0;
	else if(RD_current[0] & WR_current[0])
	  RD_brust_cnt <= 32'b0;
	else begin
		if(RD_current[2] & rd_ready & rd_valid & rd_last)
		  RD_brust_cnt <= RD_brust_cnt + 32'b1;
		else
		  RD_brust_cnt <= RD_brust_cnt;
	end
  end
//写引擎
  localparam WR_idle = 3'b001,
             WR_req  = 3'b010,
			 WR_work = 3'b100;

  reg [2:0] WR_current;
  reg [2:0] WR_next;

//第一段
  always @(posedge clk) begin
	if(rst)
	  WR_current <= WR_idle;
	else
	  WR_current <= WR_next;
  end
//第二段
  always @(*) begin
    case(WR_current) 
	  WR_idle:begin
		if(EN & head_ptr!=tail_ptr & ~fifo_is_empty)
		  WR_next = WR_req;
		else
		  WR_next = WR_idle;
	  end
	  WR_req:begin
		if(wr_req_valid & wr_req_ready)
		  WR_next = WR_work;
		else if(WR_brust_cnt==brust_count)   //完成所有的brust处理
		  WR_next = WR_idle;
		else
		  WR_next = WR_req;
	  end
	  WR_work:begin
		if(wr_ready & wr_valid & wr_last)
		  WR_next = WR_req;
		else
		  WR_next = WR_work;
	  end
	  default:
	      WR_next = WR_idle;
    endcase
  end
//第三段
 reg fifo_rden_one_clk_delay;
 assign wr_req_valid = WR_current[1] & WR_brust_cnt!=brust_count & ~fifo_is_empty;
 assign wr_valid = fifo_rden_one_clk_delay; 
 assign wr_data = fifo_rdata;
 always @ (posedge clk) begin
		if(~wr_ready)
			fifo_rden_one_clk_delay <= fifo_rden_one_clk_delay;
		else
			fifo_rden_one_clk_delay <= fifo_rden;
	end
 always @(posedge clk)begin
	if(RD_current[0] & WR_current[0] & head_ptr!=tail_ptr)
	  wr_req_addr <= dest_base + tail_ptr;
	else if(WR_current[2] & wr_ready & wr_valid & wr_last)begin
		if(WR_brust_cnt==last_brust_cnt)
		  wr_req_addr <= wr_req_addr + dma_size[4:0];
		else
		  wr_req_addr <= wr_req_addr + 32'd32;
	end
 end
 always @(posedge clk)begin
	if(rst)
	  WR_brust_cnt <= 32'b0;
	else if(WR_current[0] & RD_current[0])
	  WR_brust_cnt <= 32'b0;
	else begin
		if(WR_current[2] & wr_ready & wr_valid & wr_last)
		  WR_brust_cnt <= WR_brust_cnt + 1;
		else
		  WR_brust_cnt <= WR_brust_cnt;
	end
 end
reg [8:0] last_shift;
always @(posedge clk)begin
	if(wr_req_ready & wr_req_valid)
	  last_shift <= (9'b1<<(wr_req_len+1));
	else if(fifo_rden)
	  last_shift <= {1'b0,last_shift[8:1]};
	else
	  last_shift <= last_shift;
 end
 assign wr_last = last_shift[0];

//brust信号
wire [31:0] brust_count;
wire [31:0] brust_count_1;
wire [31:0] brust_count_2;
wire [4:0]  last_brust_len;
wire [4:0]  last_brust_len_1;
wire [4:0]  last_brust_len_2;
reg  [31:0] RD_brust_cnt;
reg  [31:0] WR_brust_cnt;

assign brust_count_1[26:0] = dma_size[31:5];
assign brust_count_1[31:27]= 5'b0;
assign brust_count_2[0]    = |dma_size[4:0];
assign brust_count_2[31:1] = 31'b0;
assign brust_count = brust_count_1 + brust_count_2;
assign last_brust_cnt = brust_count - 1;

//last_brust信号
assign last_brust_len_1[2:0] = dma_size[4:2];
assign last_brust_len_1[4:3] = 2'b0;
assign last_brust_len_2[0]   = |dma_size[1:0];
assign last_brust_len_2[4:1] = 4'b0;
assign last_brust_len = last_brust_len_1 + last_brust_len_2 - 1;
assign rd_req_len = (brust_count_2[0] & RD_brust_cnt==last_brust_cnt) ? last_brust_len : 5'd7;
assign wr_req_len = (brust_count_2[0] & WR_brust_cnt==last_brust_cnt) ? last_brust_len : 5'd7;
//fifo
assign fifo_wen = rd_ready & rd_valid;
assign fifo_wdata = rd_rdata;
assign fifo_rden = WR_current[2] & ~fifo_is_empty & wr_ready;
endmodule

