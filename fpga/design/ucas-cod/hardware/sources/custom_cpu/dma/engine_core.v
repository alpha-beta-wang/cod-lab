`timescale 1ns / 1ps

module engine_core #(
    parameter integer DATA_WIDTH = 32
)(
    input         clk,
    input         rst,
    
    output [31:0] src_base,
    output [31:0] dest_base,
    output [31:0] tail_ptr,
    output [31:0] head_ptr,
    output [31:0] dma_size,
    output [31:0] ctrl_stat,

    input  [31:0] reg_wr_data,
    input  [5:0]  reg_wr_en,
  
    output        intr,
  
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

    // 寄存器声明
    reg [31:0] src_base_reg;
    reg [31:0] dest_base_reg;
    reg [31:0] tail_ptr_reg;
    reg [31:0] head_ptr_reg;
    reg [31:0] dma_size_reg;
    reg [31:0] ctrl_stat_reg;

    // 状态定义
    `define IDLE     5'b00001
    `define RD_REQ   5'b00010
    `define RD_DATA  5'b00100
    `define WR_REQ   5'b01000
    `define WR_DATA  5'b10000

    // 状态寄存器
    reg [4:0] rd_state;
    reg [4:0] wr_state;

    // 地址和计数器
    reg [31:0] rd_addr;
    reg [31:0] wr_addr;
    reg [31:0] rd_burst_cnt;
    reg [31:0] wr_burst_cnt;
    reg [8:0]  wr_last_cnt;

    // 计算突发参数
    wire [31:0] burst_len = (dma_size_reg + 31) >> 5;
    wire [4:0] last_burst_len = (dma_size_reg[4:0] == 0) ? 5'd7 : 
                              ((dma_size_reg[4:0] + 3) >> 2) - 1;

    // 控制信号
    wire transfer_done;
    assign transfer_done = (wr_state == `WR_DATA) && wr_ready && wr_valid && wr_last && 
                          (wr_burst_cnt == burst_len - 1) && 
                          (rd_state == `IDLE) && 
                          fifo_is_empty;

    // 寄存器写入逻辑
    always @(posedge clk) begin
        if (rst) begin
            src_base_reg  <= 0;
            dest_base_reg <= 0;
            tail_ptr_reg  <= 0;
            head_ptr_reg  <= 0;
            dma_size_reg  <= 0;
            ctrl_stat_reg <= 0;
        end else if (transfer_done) begin
            tail_ptr_reg  <= tail_ptr_reg + dma_size_reg;
            ctrl_stat_reg[31] <= 1'b1; // 设置中断标志
        end else begin
            if (reg_wr_en[0]) src_base_reg  <= reg_wr_data;
            if (reg_wr_en[1]) dest_base_reg <= reg_wr_data;
            if (reg_wr_en[2]) tail_ptr_reg  <= reg_wr_data;
            if (reg_wr_en[3]) head_ptr_reg  <= reg_wr_data;
            if (reg_wr_en[4]) dma_size_reg  <= reg_wr_data;
            if (reg_wr_en[5]) ctrl_stat_reg <= reg_wr_data;
        end
    end

    // 读状态机
    reg [4:0] rd_next_state;
    always @(posedge clk) begin
        if (rst) rd_state <= `IDLE;
        else rd_state <= rd_next_state;
    end

    always @(*) begin
        rd_next_state = rd_state;
        case (rd_state)
            `IDLE: 
                if (ctrl_stat_reg[0] && (head_ptr_reg != tail_ptr_reg) && !fifo_is_full)
                    rd_next_state = `RD_REQ;
            `RD_REQ: 
                if (rd_req_ready && rd_req_valid)
                    rd_next_state = `RD_DATA;
                else if (rd_burst_cnt == burst_len)
                    rd_next_state = `IDLE;
            `RD_DATA: 
                if (rd_valid && rd_last && !fifo_is_full)
                    rd_next_state = `RD_REQ;
            default: rd_next_state = `IDLE;
        endcase
    end

    // 写状态机
    reg [4:0] wr_next_state;
    always @(posedge clk) begin
        if (rst) wr_state <= `IDLE;
        else wr_state <= wr_next_state;
    end

    always @(*) begin
        wr_next_state = wr_state;
        case (wr_state)
            `IDLE: 
                if (ctrl_stat_reg[0] && (head_ptr_reg != tail_ptr_reg) && !fifo_is_empty)
                    wr_next_state = `WR_REQ;
            `WR_REQ: 
                if (wr_req_ready && wr_req_valid)
                    wr_next_state = `WR_DATA;
                else if (wr_burst_cnt == burst_len)
                    wr_next_state = `IDLE;
            `WR_DATA: 
                if (wr_ready && wr_valid && wr_last)
                    wr_next_state = `WR_REQ;
            default: wr_next_state = `IDLE;
        endcase
    end

    // 突发计数器
    always @(posedge clk) begin
        if (rst) begin
            rd_burst_cnt <= 0;
            wr_burst_cnt <= 0;
        end else begin
            // 读突发计数
            if (rd_state == `IDLE) 
                rd_burst_cnt <= 0;
            else if (rd_state == `RD_DATA && rd_ready && rd_valid && rd_last)
                rd_burst_cnt <= rd_burst_cnt + 1;
            
            // 写突发计数
            if (wr_state == `IDLE) 
                wr_burst_cnt <= 0;
            else if (wr_state == `WR_DATA && wr_ready && wr_valid && wr_last)
                wr_burst_cnt <= wr_burst_cnt + 1;
        end
    end

    // 地址生成
    always @(posedge clk) begin
        if (rst) begin
            rd_addr <= 0;
            wr_addr <= 0;
        end else begin
            // 读地址
            if ((rd_state == `IDLE) && (wr_state == `IDLE) && (head_ptr_reg != tail_ptr_reg)) 
                rd_addr <= src_base_reg + tail_ptr_reg;
            else if (rd_state == `RD_DATA && rd_ready && rd_valid && rd_last) begin
                if (rd_burst_cnt == burst_len - 1)
                    rd_addr <= rd_addr + dma_size_reg[4:0];
                else
                    rd_addr <= rd_addr + 32;
            end
            
            // 写地址
            if ((rd_state == `IDLE) && (wr_state == `IDLE) && (head_ptr_reg != tail_ptr_reg)) 
                wr_addr <= dest_base_reg + tail_ptr_reg;
            else if (wr_state == `WR_DATA && wr_ready && wr_valid && wr_last) begin
                if (wr_burst_cnt == burst_len - 1)
                    wr_addr <= wr_addr + dma_size_reg[4:0];
                else
                    wr_addr <= wr_addr + 32;
            end
        end
    end

    // 关键修复1：写有效信号直接连接
    assign wr_valid = fifo_rden;
    assign wr_data = fifo_rdata;

    // 关键修复2：wr_last生成逻辑
    always @(posedge clk) begin
        if (rst)
            wr_last_cnt <= 0;
        else if (wr_req_ready && wr_req_valid)
            wr_last_cnt <= (9'b1 << wr_req_len); // 移除+1
        else if (fifo_rden)
            wr_last_cnt <= wr_last_cnt >> 1;
    end
    assign wr_last = wr_last_cnt[0];

    // FIFO控制
    assign fifo_wen   = rd_ready && rd_valid;
    assign fifo_wdata = rd_rdata;
    assign fifo_rden  = (wr_state == `WR_DATA) && wr_ready && !fifo_is_empty;

    // AXI接口
    assign rd_req_valid = (rd_state == `RD_REQ) && !fifo_is_full && (rd_burst_cnt != burst_len);
    assign rd_ready     = (rd_state == `RD_DATA) && !fifo_is_full;
    assign rd_req_len   = ((|dma_size_reg[4:0]) && (rd_burst_cnt == burst_len - 1)) ? 
                        last_burst_len : 5'd7;
    
    assign wr_req_valid = (wr_state == `WR_REQ) && !fifo_is_empty && (wr_burst_cnt != burst_len);
    assign wr_req_len   = ((|dma_size_reg[4:0]) && (wr_burst_cnt == burst_len - 1)) ? 
                        last_burst_len : 5'd7;

    // 寄存器输出
    assign src_base   = src_base_reg;
    assign dest_base  = dest_base_reg;
    assign tail_ptr   = tail_ptr_reg;
    assign head_ptr   = head_ptr_reg;
    assign dma_size   = dma_size_reg;
    assign ctrl_stat  = ctrl_stat_reg;
    assign intr       = ctrl_stat_reg[31];

endmodule
