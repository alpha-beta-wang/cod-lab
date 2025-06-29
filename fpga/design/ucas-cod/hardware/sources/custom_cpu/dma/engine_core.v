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

    wire [31:0] burst_len; // 单次缓冲区传输需要的突发数量
    wire [4:0] last_burst_len; // 最后一次突发的长度

    reg fifo_rden_sig_delay;

	// 读引擎信号寄存器
	reg [4:0] rd_state;
    reg [4:0] rd_next_state;
    reg [31:0] rd_addr;
    // reg [31:0] rd_count;// 总共读取的数据计数
    // reg [4:0] rd_burst_len;
    reg [31:0] rd_burst_cnt;// 突发计数

	// 写引擎信号寄存器
	reg [4:0] wr_state;
    reg [4:0] wr_next_state;
    reg [31:0] wr_addr;
    // reg [31:0] wr_count;
    // reg [4:0] wr_burst_len;
    reg [31:0] wr_burst_cnt;
    reg [8:0] wr_last_cnt;// 生成last信号用的计数器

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
    assign rd_req_len = ((|dma_size_reg[4:0]) && (rd_burst_cnt == burst_len - 1)) ? last_burst_len : 5'd7;
    assign rd_req_valid = (rd_state == `RD_REQ) & !fifo_is_full & (rd_burst_cnt != burst_len - 1);
    assign rd_ready = ((rd_state == `RD_DATA) && !fifo_is_full);

    // 写引擎输出
    assign wr_req_addr = wr_addr;
    assign wr_req_len = ((|dma_size_reg[4:0]) && (wr_burst_cnt == burst_len - 1)) ? last_burst_len : 5'd7;// (?)
    assign wr_req_valid = (wr_state == `WR_REQ) & !fifo_is_empty & (wr_burst_cnt != burst_len);
    assign wr_data = fifo_rdata;
    // assign wr_valid = (wr_state == `WR_DATA);//(?)
    assign wr_valid = fifo_rden_sig_delay; // 使用延迟的fifo_rden信号来对齐wr_valid，处理背压
    // assign wr_last = (wr_state == `WR_DATA) && (wr_burst_cnt == 1);// (?)
    assign wr_last = wr_last_cnt[0];
    assign fifo_rden = ((wr_state == `WR_DATA) && wr_ready && !fifo_is_empty);

    // 计算突发长度
    // assign burst_len = (dma_size_reg >> 5) + {32{31'b0 , |dma_size_reg[4:0]}};
	assign burst_len = {5'b00000, dma_size_reg[31:5]} + {31'b0 , (|dma_size_reg[4:0])};
    // 最后一次突发特殊处理
    assign last_burst_len = {2'b0, dma_size_reg[4:2]} + {4'b0, (|dma_size_reg[1:0])} - 1; // 最后一次突发长度，此处-1是因为下标从0开始

	// 测试用代码
	// reg transfer_done;
	// always @(posedge clk) begin
	// 	if (rst) begin
	// 		transfer_done <= 0;
	// 	end else begin
	// 		// 当最后一次写突发完成且是最后一个beat时
	// 		if (wr_state == `WR_DATA && wr_ready && wr_valid && wr_last && 
	// 			(wr_burst_cnt == burst_len - 1)) begin
	// 			transfer_done <= 1'b1;
	// 		end else if (reg_wr_en[2] || reg_wr_en[5]) begin // 寄存器更新时清除
	// 			transfer_done <= 1'b0;
	// 		end
	// 	end
	// end

	
    // 控制寄存器写入
    always @(posedge clk) begin

        if (rst) begin
            src_base_reg <= 32'h0;
            dest_base_reg <= 32'h0;
            tail_ptr_reg <= 32'h0;
            head_ptr_reg <= 32'h0;
            dma_size_reg <= 32'h0;
            ctrl_stat_reg <= 32'h0;
			// ctrl_stat_reg[31] <= 1'b0; // 清除中断标志
			// ctrl_stat_reg[1] <= 1'b0; // 清除使能标志
        end else if(ctrl_stat_reg[0] & wr_state[3] & (rd_burst_cnt == burst_len) & (wr_burst_cnt == burst_len)) begin
		// end else if (transfer_done) begin
			tail_ptr_reg  <= tail_ptr_reg + dma_size_reg;
			ctrl_stat_reg[31]  <= 1'b1; 
        end else begin
            if (reg_wr_en[0]) src_base_reg <= reg_wr_data;
            else if (reg_wr_en[1]) dest_base_reg <= reg_wr_data;
            else if (reg_wr_en[2]) tail_ptr_reg <= reg_wr_data;
            else if (reg_wr_en[3]) head_ptr_reg <= reg_wr_data;
            else if (reg_wr_en[4]) dma_size_reg <= reg_wr_data;
            else if (reg_wr_en[5]) ctrl_stat_reg <= reg_wr_data;
        end
    end

    // 读状态机
    always @(posedge clk) begin
		if(rst)
			rd_state <= `IDLE;
		else
			rd_state <= rd_next_state;
	end

    always @(*) begin
		case(rd_state)
			`IDLE: begin
				if(ctrl_stat_reg[0] && wr_state[0] && (head_ptr_reg != tail_ptr_reg) && !fifo_is_full)// (& !fifo_is_full)
					rd_next_state = `RD_REQ;
				else
					rd_next_state = `IDLE;
			end
			`RD_REQ: begin
				if(rd_req_ready && rd_req_valid)		//consider RD burst cnt != burst time
					rd_next_state = `RD_DATA;
				else if(rd_burst_cnt == burst_len)     //after last_burst
					rd_next_state = `IDLE;
				else
					rd_next_state = `RD_REQ;
			end
			`RD_DATA: begin
				if(rd_ready && rd_valid && rd_last && !fifo_is_full)
					rd_next_state = `RD_REQ;
				else
					rd_next_state = `RD_DATA;
			end
			default:
				rd_next_state = `IDLE;
		endcase
	end

    // 写状态机
    always @(posedge clk) begin
		if(rst)
			wr_state <= `IDLE;
		else
			wr_state <= wr_next_state;		
	end

	always @(*) begin
		case(wr_state)
			`IDLE: begin
				if(ctrl_stat_reg[0] && (head_ptr_reg != tail_ptr_reg) && !fifo_is_empty)
					wr_next_state = `WR_REQ;
				else	
					wr_next_state = `IDLE;
			end
			`WR_REQ: begin
				if(wr_req_ready && wr_req_valid)
					wr_next_state = `WR_DATA;
				else if(wr_burst_cnt == burst_len)
					wr_next_state = `IDLE;
				else
					wr_next_state = `WR_REQ;
			end
			`WR_DATA: begin
				if(wr_ready && wr_valid && wr_last)
					wr_next_state = `WR_REQ;
				else
					wr_next_state = `WR_DATA;
			end
			default:
				wr_next_state = `IDLE;
		endcase
	end

    // 读写突发计数更新
    always @(posedge clk) begin
		if(rst)
			rd_burst_cnt <= 32'b0;
		else if(rd_state[0] && wr_state[0])
			rd_burst_cnt <= 32'b0;
		else begin
			if(rd_state[2] & rd_ready & rd_valid & rd_last)	// 一次突发结束
				rd_burst_cnt <= rd_burst_cnt + 32'b1;
			else
				rd_burst_cnt <= rd_burst_cnt;
		end

        // if(rst)
		// 	wr_burst_cnt <= 32'b0;
		// else if(wr_state[0] && rd_state[0])
		// 	wr_burst_cnt <= 32'b0;
		// else begin
		// 	if(wr_state[4] && wr_ready && wr_valid && wr_last)
		// 		wr_burst_cnt <= wr_burst_cnt + 32'b1;
		// 	else
		// 		wr_burst_cnt <= wr_burst_cnt;
		// end
	end// 二合一

    always @(posedge clk) begin
        if(rst)
			wr_burst_cnt <= 32'b0;
		else if(wr_state[0] && rd_state[0])
			wr_burst_cnt <= 32'b0;
		else begin
			if(wr_state[4] && wr_ready && wr_valid && wr_last)
				wr_burst_cnt <= wr_burst_cnt + 32'b1;
			else
				wr_burst_cnt <= wr_burst_cnt;
		end
    end

    // 地址计算
    always @(posedge clk) begin
		if(rd_state[0] && wr_state[0] && (head_ptr_reg != tail_ptr_reg))
			rd_addr <= src_base_reg + tail_ptr_reg;
		else if(rd_state[2] && rd_ready && rd_valid && rd_last) begin
			if(rd_burst_cnt == burst_len - 1) // 最后一次突发
				rd_addr <= rd_addr + dma_size[4:0];
			else
				rd_addr <= rd_addr + 32'd32;
		end

        // if(rd_state[0] && wr_state[0] && (head_ptr_reg != tail_ptr_reg))
		// 	wr_addr <= dest_base_reg + tail_ptr_reg;
		// else if(wr_state[4] & wr_ready & wr_valid & wr_last) begin
		// 	if(wr_burst_cnt == burst_len - 1)
		// 		wr_addr <= wr_addr + dma_size[4:0];
		// 	else
		// 		wr_addr <= wr_addr + 32'd32;
		// end
	end

    always @(posedge clk) begin
        if(rd_state[0] && wr_state[0] && (head_ptr_reg != tail_ptr_reg))
			wr_addr <= dest_base_reg + tail_ptr_reg;
		else if(wr_state[4] & wr_ready & wr_valid & wr_last) begin
			if(wr_burst_cnt == burst_len - 1)
				wr_addr <= wr_addr + dma_size[4:0];
			else
				wr_addr <= wr_addr + 32'd32;
		end
    end

    // 延迟fifo_rden信号，用于对齐wr_valid，处理背压，确保在接收方无法处理数据时，发送方能正确保持数据直至接收方准备好
    always @(posedge clk) begin
        if (!wr_ready)  // 若写接口未就绪，保持当前值  // (!)
            fifo_rden_sig_delay <= fifo_rden_sig_delay;
        else            // 否则更新为当前fifo_rden值
            fifo_rden_sig_delay <= fifo_rden;
    end

    // 写突发结束标志逻辑，当1移动到计数器最低位时，表示最后一次传输
    always @(posedge clk) begin
		if(wr_req_ready && wr_req_valid)
			wr_last_cnt <= (9'b1 << (wr_req_len + 1));
		else if(fifo_rden)
			// wr_last_cnt <= wr_last_cnt >> 1; // 每次写入数据后，计数器右移一位
			wr_last_cnt <= {1'b0, wr_last_cnt[8:1]};
		else
			wr_last_cnt <= wr_last_cnt;
	end

    
endmodule