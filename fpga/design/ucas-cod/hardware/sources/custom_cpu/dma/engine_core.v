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
	
	output [31:0]       src_base,
	output [31:0]       dest_base,
	output [31:0]       tail_ptr,
	output [31:0]       head_ptr,
	output [31:0]       dma_size,
	output [31:0]       ctrl_stat,

	input  [31:0]	    reg_wr_data,
	input  [ 5:0]       reg_wr_en,
  
	output              intr,
  
	output [31:0]       rd_req_addr,
	output [ 4:0]       rd_req_len,
	output              rd_req_valid,
	
	input               rd_req_ready,
	input  [31:0]       rd_rdata,
	input               rd_last,
	input               rd_valid,
	output              rd_ready,
	
	output [31:0]       wr_req_addr,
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
	// 处理器信号寄存器
	reg [31:0] src_base_reg;
    reg [31:0] dest_base_reg;
    reg [31:0] tail_ptr_reg;
    reg [31:0] head_ptr_reg;
    reg [31:0] dma_size_reg;
    reg [31:0] ctrl_stat_reg;

	`define IDLE 5'b00001
	`define RD_REQ 5'b00010
	`define RD_DATA 5'b00100
	`define WR_REQ 5'b01000
	`define WR_DATA 5'b10000

	// 读引擎信号寄存器
	reg [4:0] rd_state;
    reg [31:0] rd_addr;
    reg [31:0] rd_count;// 总共读取的数据计数
    reg [4:0] rd_burst_len;
    reg [31:0] rd_burst_count;// 当前突发剩余数据计数

	// 写引擎信号寄存器
	reg [4:0] wr_state;
    reg [31:0] wr_addr;
    reg [31:0] wr_count;
    reg [4:0] wr_burst_len;
    reg [31:0] wr_burst_count;

    // tail_ptr完成标志
    reg tail_ptr_done;

	// FIFO写控制
	assign fifo_wen = rd_ready && rd_valid;
	assign fifo_wdata = rd_rdata;

	// 寄存器输出
	assign   src_base = src_base_reg;
	assign   dest_base = dest_base_reg;
	assign   tail_ptr = tail_ptr_reg;
	assign   head_ptr = head_ptr_reg;
	assign   dma_size = dma_size_reg;
	assign   ctrl_stat = ctrl_stat_reg;
	assign   intr = ctrl_stat_reg[31];

	// 读引擎输出
	assign rd_req_addr = rd_addr;
    assign rd_req_len = rd_burst_len;
    assign rd_req_valid = (rd_state == `RD_REQ);
    assign rd_ready = (rd_state == `RD_DATA) && !fifo_is_full;

    // 写引擎输出
    assign wr_req_addr = wr_addr;
    assign wr_req_len = wr_burst_len;
    assign wr_req_valid = (wr_state == `WR_REQ);
    assign wr_data = fifo_rdata;
    assign wr_valid = (wr_state == `WR_DATA);
    assign wr_last = (wr_state == `WR_DATA) && (wr_burst_count == 1);
    assign fifo_rden = (wr_state == `WR_DATA) && wr_ready && !fifo_is_empty;

	
    // 控制寄存器写入
    always @(posedge clk) begin

        if (rst) begin
            src_base_reg <= 32'h0;
            dest_base_reg <= 32'h0;
            tail_ptr_reg <= 32'h0;
            head_ptr_reg <= 32'h0;
            dma_size_reg <= 32'h0;
            // ctrl_stat_reg <= 32'h0;
			ctrl_stat_reg[31] <= 1'b0; // 清除中断标志
			ctrl_stat_reg[1] <= 1'b0; // 清除使能标志
        end else begin
            if (reg_wr_en[0]) src_base_reg <= reg_wr_data;
            if (reg_wr_en[1]) dest_base_reg <= reg_wr_data;
            if (reg_wr_en[2]) begin
                tail_ptr_reg <= reg_wr_data;
            end else if (tail_ptr_done) begin
                tail_ptr_reg <= tail_ptr_reg + dma_size_reg;//(?)
            end
            if (reg_wr_en[3]) head_ptr_reg <= reg_wr_data;
            if (reg_wr_en[4]) dma_size_reg <= reg_wr_data;
            if (reg_wr_en[5]) begin
                // 写INTR位：写0清除中断，写1无效
                if (reg_wr_data[31] == 1'b0)
                    ctrl_stat_reg[31] <= 1'b0;//（改）
                // 写EN位
                ctrl_stat_reg[0] <= reg_wr_data[0];//（？）
            end else if (tail_ptr_done) begin
                // 如果当前DMA操作完成，设置中断标志
                ctrl_stat_reg[31] <= 1'b1;
            end
        end
    end

	 // DMA核心控制逻辑
    always @(posedge clk) begin
        tail_ptr_done <= 1'b0;
        
        if (rst) begin
            rd_state <= `IDLE;
            wr_state <= `IDLE;
            rd_addr <= 32'h0;
            wr_addr <= 32'h0;
            rd_count <= 32'h0;
            wr_count <= 32'h0;
            rd_burst_len <= 5'h0;
            wr_burst_len <= 5'h0;
            rd_burst_count <= 32'h0;
            wr_burst_count <= 32'h0;
            // ctrl_stat_reg[31] <= 1'b0; // 清除中断标志
        end else begin
            // 读引擎状态机
            case (rd_state)
                `IDLE: begin
                    if (ctrl_stat_reg[0] && (tail_ptr_reg != head_ptr_reg) && 
                        (rd_count < dma_size_reg) && !fifo_is_full) begin
                        // 计算突发长度（最大8个32位字）
                        rd_burst_len = (dma_size_reg - rd_count) >> 2; // 字节数转字数
                        if (rd_burst_len > 8) rd_burst_len = 5'd8;
                        rd_addr <= src_base_reg + tail_ptr_reg + rd_count;
                        rd_burst_count <= rd_burst_len;
                        rd_state <= `RD_REQ;
                    end
                end
                
                `RD_REQ: begin
                    if (rd_req_ready) begin
                        rd_state <= `RD_DATA;
                    end
                end
                
                `RD_DATA: begin
                    if (rd_valid && rd_ready) begin
                        rd_burst_count <= rd_burst_count - 1;
                        if (rd_burst_count == 1) begin
                            rd_count <= rd_count + (rd_burst_len << 2); // 更新已读字节数
                            rd_state <= `IDLE;
                        end
                    end
                end
            endcase
            
            // 写引擎状态机
            case (wr_state)
                `IDLE: begin
                    if (ctrl_stat_reg[0] && (tail_ptr_reg != head_ptr_reg) && 
                        (wr_count < dma_size_reg) && !fifo_is_empty) begin
                        // 计算突发长度（最大8个32位字）
                        wr_burst_len = (dma_size_reg - wr_count) >> 2; // 字节数转字数
                        if (wr_burst_len > 8) wr_burst_len = 5'd8;
                        wr_addr <= dest_base_reg + tail_ptr_reg + wr_count;
                        wr_burst_count <= wr_burst_len;
                        wr_state <= `WR_REQ;
                    end
                end
                
                `WR_REQ: begin
                    if (wr_req_ready) begin
                        wr_state <= `WR_DATA;
                    end
                end
                
                `WR_DATA: begin
                    if (wr_valid && wr_ready) begin
                        wr_burst_count <= wr_burst_count - 1;
                        if (wr_burst_count == 1) begin
                            wr_count <= wr_count + (wr_burst_len << 2); // 更新已写字节数
                            wr_state <= `IDLE;
                        end
                    end
                end
            endcase
            
            // 子缓冲区完成检测
            if ((rd_count == dma_size_reg) && (wr_count == dma_size_reg)) begin
                // 更新当前缓冲区完成标志
                tail_ptr_done <= 1'b1;
                // 重置计数器
                rd_count <= 32'h0;
                wr_count <= 32'h0;
                // 设置中断标志
                // ctrl_stat_reg[31] <= 1'b1;
            end
        end
    end
endmodule

