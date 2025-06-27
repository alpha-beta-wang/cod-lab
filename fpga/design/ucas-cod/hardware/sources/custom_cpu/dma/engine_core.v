`timescale 1ns / 1ps

module engine_core #(
    parameter integer DATA_WIDTH = 32
)(
    input clk,
    input rst,
    
    output [31:0] src_base,
    output [31:0] dest_base,
    output [31:0] tail_ptr,
    output [31:0] head_ptr,
    output [31:0] dma_size,
    output [31:0] ctrl_stat,

    input  [31:0] reg_wr_data,
    input  [5:0]  reg_wr_en,
  
    output intr,
  
    output [31:0] rd_req_addr,
    output [4:0]  rd_req_len,
    output        rd_req_valid,
    
    input         rd_req_ready,
    input  [31:0] rd_rdata,
    input         rd_last,
    input         rd_valid,
    output        rd_ready,
    
    output [31:0] wr_req_addr,
    output [4:0]  wr_req_len,
    output        wr_req_valid,
    input         wr_req_ready,
    output [31:0] wr_data,
    output        wr_valid,
    input         wr_ready,
    output        wr_last,
    
    output        fifo_rden,
    output [31:0] fifo_wdata,
    output        fifo_wen,
    
    input  [31:0] fifo_rdata,
    input         fifo_is_empty,
    input         fifo_is_full
);
    // 寄存器定义
    reg [31:0] src_base_reg;
    reg [31:0] dest_base_reg;
    reg [31:0] tail_ptr_reg;
    reg [31:0] head_ptr_reg;
    reg [31:0] dma_size_reg;
    reg [31:0] ctrl_stat_reg;

    // 状态定义
    `define IDLE    5'b00001
    `define RD_REQ  5'b00010
    `define RD_DATA 5'b00100
    `define WR_REQ  5'b01000
    `define WR_DATA 5'b10000

    // 内部信号
    wire [31:0] burst_len;
    wire [4:0] last_burst_len;
    reg transfer_done;
    reg [4:0] rd_state, rd_next_state;
    reg [4:0] wr_state, wr_next_state;
    reg [31:0] rd_addr, next_rd_addr;
    reg [31:0] wr_addr, next_wr_addr;
    reg [31:0] rd_burst_cnt;
    reg [31:0] wr_burst_cnt;
    reg [4:0]  wr_beat_count;
    reg [31:0] aligned_tail_ptr;
    reg rd_req_valid_reg;
    reg [31:0] rd_req_addr_reg;
    reg [4:0] rd_req_len_reg;

    // 地址对齐计算
    always @(posedge clk) begin
        if (rst) aligned_tail_ptr <= 0;
        else aligned_tail_ptr <= {tail_ptr_reg[31:2], 2'b00};
    end

    // 突发长度计算
    assign burst_len = (dma_size_reg + 31) >> 5;  // ceil(dma_size/32)
    assign last_burst_len = (dma_size_reg[4:0] == 0) ? 5'd7 : 
                           ((dma_size_reg[4:0] + 3) >> 2) - 1;

    // FIFO控制
    assign fifo_wen = rd_ready && rd_valid;
    assign fifo_wdata = rd_rdata;
    assign fifo_rden = (wr_state == `WR_DATA) && wr_ready && !fifo_is_empty;

    // 寄存器输出
    assign src_base = src_base_reg;
    assign dest_base = dest_base_reg;
    assign tail_ptr = tail_ptr_reg;
    assign head_ptr = head_ptr_reg;
    assign dma_size = dma_size_reg;
    assign ctrl_stat = ctrl_stat_reg;
    assign intr = ctrl_stat_reg[31];

    // 读引擎输出（带寄存器）
    always @(posedge clk) begin
        if (rst) begin
            rd_req_valid_reg <= 0;
            rd_req_addr_reg <= 0;
            rd_req_len_reg <= 0;
        end else begin
            rd_req_valid_reg <= (rd_state == `RD_REQ) && !fifo_is_full && 
                               (rd_burst_cnt < burst_len);
            if (rd_state == `RD_REQ) begin
                rd_req_addr_reg <= rd_addr;
                rd_req_len_reg <= (rd_burst_cnt == burst_len - 1) ? 
                                 last_burst_len : 5'd7;
            end
        end
    end
    
    assign rd_req_valid = rd_req_valid_reg;
    assign rd_req_addr = rd_req_addr_reg;
    assign rd_req_len = rd_req_len_reg;
    assign rd_ready = (rd_state == `RD_DATA) && !fifo_is_full;

    // 写引擎输出（带寄存器）
    reg wr_req_valid_reg;
    reg [31:0] wr_req_addr_reg;
    reg [4:0] wr_req_len_reg;
    reg wr_valid_reg;
    
    always @(posedge clk) begin
        if (rst) begin
            wr_req_valid_reg <= 0;
            wr_req_addr_reg <= 0;
            wr_req_len_reg <= 0;
            wr_valid_reg <= 0;
        end else begin
            wr_req_valid_reg <= (wr_state == `WR_REQ) && !fifo_is_empty && 
                               (wr_burst_cnt < burst_len);
            wr_valid_reg <= fifo_rden && (wr_state == `WR_DATA);
            
            if (wr_state == `WR_REQ) begin
                wr_req_addr_reg <= wr_addr;
                wr_req_len_reg <= (wr_burst_cnt == burst_len - 1) ? 
                                 last_burst_len : 5'd7;
            end
        end
    end
    
    assign wr_req_valid = wr_req_valid_reg;
    assign wr_req_addr = wr_req_addr_reg;
    assign wr_req_len = wr_req_len_reg;
    assign wr_data = fifo_rdata;
    assign wr_valid = wr_valid_reg;
    assign wr_last = (wr_beat_count == 0) && wr_valid;

    // 控制寄存器更新
    always @(posedge clk) begin
        if (rst) begin
            src_base_reg <= 32'h0;
            dest_base_reg <= 32'h0;
            tail_ptr_reg <= 32'h0;
            head_ptr_reg <= 32'h0;
            dma_size_reg <= 32'h0;
            ctrl_stat_reg <= 32'h0;
            transfer_done <= 0;
        end else begin
            // 传输完成检测
            if (!transfer_done && wr_state == `WR_DATA && 
                wr_ready && wr_valid && wr_last && 
                (wr_burst_cnt == burst_len - 1)) begin
                tail_ptr_reg <= tail_ptr_reg + dma_size_reg;
                ctrl_stat_reg[31] <= 1'b1; // 设置中断
                transfer_done <= 1'b1;
            end
            
            // 寄存器写入
            if (reg_wr_en[0]) src_base_reg <= reg_wr_data;
            if (reg_wr_en[1]) dest_base_reg <= reg_wr_data;
            if (reg_wr_en[2]) begin 
                tail_ptr_reg <= reg_wr_data;
                transfer_done <= 0; // 清除完成标志
            end
            if (reg_wr_en[3]) head_ptr_reg <= reg_wr_data;
            if (reg_wr_en[4]) dma_size_reg <= reg_wr_data;
            if (reg_wr_en[5]) begin
                // 写1清除中断标志
                if (reg_wr_data[31]) ctrl_stat_reg[31] <= 1'b0;
                // 更新其他控制位
                ctrl_stat_reg[30:0] <= reg_wr_data[30:0];
            end
        end
    end

    // 读状态机
    always @(posedge clk) begin
        if (rst) rd_state <= `IDLE;
        else rd_state <= rd_next_state;
    end

    always @(*) begin
        rd_next_state = rd_state;
        case (rd_state)
            `IDLE: begin
                if (ctrl_stat_reg[0] && (head_ptr != tail_ptr) && !fifo_is_full)
                    rd_next_state = `RD_REQ;
            end
            `RD_REQ: begin
                if (rd_req_ready && rd_req_valid)
                    rd_next_state = `RD_DATA;
                else if (rd_burst_cnt == burst_len)
                    rd_next_state = `IDLE;
            end
            `RD_DATA: begin
                if (rd_ready && rd_valid && rd_last)
                    rd_next_state = (rd_burst_cnt < burst_len) ? `RD_REQ : `IDLE;
            end
        endcase
    end

    // 写状态机
    always @(posedge clk) begin
        if (rst) wr_state <= `IDLE;
        else wr_state <= wr_next_state;
    end

    always @(*) begin
        wr_next_state = wr_state;
        case (wr_state)
            `IDLE: begin
                if (ctrl_stat_reg[0] && (head_ptr != tail_ptr) && !fifo_is_empty)
                    wr_next_state = `WR_REQ;
            end
            `WR_REQ: begin
                if (wr_req_ready && wr_req_valid)
                    wr_next_state = `WR_DATA;
                else if (wr_burst_cnt == burst_len)
                    wr_next_state = `IDLE;
            end
            `WR_DATA: begin
                if (wr_ready && wr_valid && wr_last)
                    wr_next_state = (wr_burst_cnt < burst_len) ? `WR_REQ : `IDLE;
            end
        endcase
    end

    // 地址计算
    always @(posedge clk) begin
        if (rst) begin
            rd_addr <= 0;
            wr_addr <= 0;
        end else begin
            if (rd_state == `IDLE && wr_state == `IDLE && 
                head_ptr_reg != tail_ptr_reg) begin
                rd_addr <= src_base_reg + aligned_tail_ptr;
                wr_addr <= dest_base_reg + aligned_tail_ptr;
            end else if (rd_state == `RD_REQ && rd_req_ready && rd_req_valid) begin
                rd_addr <= rd_addr + 32;
            end else if (wr_state == `WR_REQ && wr_req_ready && wr_req_valid) begin
                wr_addr <= wr_addr + 32;
            end
        end
    end

    // 突发计数
    always @(posedge clk) begin
        if (rst) begin
            rd_burst_cnt <= 0;
            wr_burst_cnt <= 0;
        end else begin
            // 读突发计数
            if (rd_state == `IDLE) rd_burst_cnt <= 0;
            else if (rd_state == `RD_DATA && rd_ready && rd_valid && rd_last)
                rd_burst_cnt <= rd_burst_cnt + 1;
                
            // 写突发计数
            if (wr_state == `IDLE) wr_burst_cnt <= 0;
            else if (wr_state == `WR_DATA && wr_ready && wr_valid && wr_last)
                wr_burst_cnt <= wr_burst_cnt + 1;
        end
    end

    // 写beat计数
    always @(posedge clk) begin
        if (rst) begin
            wr_beat_count <= 0;
        end else if (wr_req_ready && wr_req_valid) begin
            wr_beat_count <= wr_req_len;
        end else if (wr_valid && wr_ready) begin
            wr_beat_count <= wr_beat_count - 1;
        end
    end

    // 保护机制：地址范围检查
    parameter DDR_BASE = 32'h8000_0000;
    parameter DDR_END  = 32'h8FFF_FFFF;
    
    always @(posedge clk) begin
        if (!rst) begin
            // 读地址检查
            if (rd_req_valid && rd_req_ready && 
               (rd_req_addr < DDR_BASE || rd_req_addr > DDR_END)) begin
                $display("ERROR: Read address out of range: 0x%h", rd_req_addr);
                ctrl_stat_reg[30] <= 1'b1;
            end
            
            // 写地址检查
            if (wr_req_valid && wr_req_ready && 
               (wr_req_addr < DDR_BASE || wr_req_addr > DDR_END)) begin
                $display("ERROR: Write address out of range: 0x%h", wr_req_addr);
                ctrl_stat_reg[29] <= 1'b1;
            end
        end
    end

endmodule
