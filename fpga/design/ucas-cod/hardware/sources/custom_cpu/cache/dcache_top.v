`timescale 10ns / 1ns

`define CACHE_SET    8
`define CACHE_WAY    4
`define TAG_LEN      24
`define LINE_LEN     256

module dcache_top (
    input        clk,
    input        rst,
    
    // CPU interface
    input        from_cpu_mem_req_valid,
    input        from_cpu_mem_req,
    input [31:0] from_cpu_mem_req_addr,
    input [31:0] from_cpu_mem_req_wdata,
    input [3:0]  from_cpu_mem_req_wstrb,
    output       to_cpu_mem_req_ready,
    
    output       to_cpu_cache_rsp_valid,
    output [31:0] to_cpu_cache_rsp_data,
    input        from_cpu_cache_rsp_ready,
    
    // Memory read interface
    output       to_mem_rd_req_valid,
    output [31:0] to_mem_rd_req_addr,
    output [7:0] to_mem_rd_req_len,
    input        from_mem_rd_req_ready,

    input        from_mem_rd_rsp_valid,
    input [31:0] from_mem_rd_rsp_data,
    input        from_mem_rd_rsp_last,
    output       to_mem_rd_rsp_ready,

    // Memory write interface
    output       to_mem_wr_req_valid,
    output [31:0] to_mem_wr_req_addr,
    output [7:0] to_mem_wr_req_len,
    input        from_mem_wr_req_ready,

    output       to_mem_wr_data_valid,
    output [31:0] to_mem_wr_data,
    output [3:0] to_mem_wr_data_strb,
    output       to_mem_wr_data_last,
    input        from_mem_wr_data_ready
);

    // =========================================================================
    // Cache Storage Arrays
    // =========================================================================
    reg  valid_array [0:`CACHE_WAY-1] [0:`CACHE_SET-1];
    reg  dirty_array [0:`CACHE_WAY-1] [0:`CACHE_SET-1];
    reg  [3:0] LRU_cnt [0:`CACHE_WAY-1] [0:`CACHE_SET-1];
    
    // =========================================================================
    // Cache State Definitions
    // =========================================================================
    localparam [15:0] 
        WAIT        = 16'b0000_0000_0000_0001,
        TAG_RD      = 16'b0000_0000_0000_0010,
        EVICT       = 16'b0000_0000_0000_0100,
        MEM_WR      = 16'b0000_0000_0000_1000,
        CACHE_WB    = 16'b0000_0000_0001_0000,
        MEM_RD      = 16'b0000_0000_0010_0000,
        RECV_MEM    = 16'b0000_0000_0100_0000,
        REFILL      = 16'b0000_0000_1000_0000,
        CACHE_WR    = 16'b0000_0001_0000_0000,
        CACHE_RD    = 16'b0000_0010_0000_0000,
        CACHE_RESP  = 16'b0000_0100_0000_0000,
        BYPASS_RD   = 16'b0000_1000_0000_0000,
        MEM_RESP    = 16'b0001_0000_0000_0000,
        CPU_RECV    = 16'b0010_0000_0000_0000,
        BYPASS_WR   = 16'b0100_0000_0000_0000,
        CPU_WB      = 16'b1000_0000_0000_0000;

    reg [15:0] current_state, next_state;

    // =========================================================================
    // Internal Signals
    // =========================================================================
    reg  [31:0] Address;
    reg  [31:0] Write_data;
    reg  [3:0]  Write_strb;
    reg         Mem_req;
    
    wire [23:0] tag;
    wire [2:0]  index;
    wire [4:0]  offset;
    
    reg  [31:0] data_recv [0:7];
    reg  [2:0]  len;
    reg  [31:0] data_wb;
    reg  [31:0] data_bypass;
    
    wire Cacheable;
    wire Miss;
    wire Dirty;
    
    // Tag and data arrays
    wire wen [0:`CACHE_WAY-1];
    wire [`TAG_LEN-1:0]  tag_rdata [0:`CACHE_WAY-1];
    wire [`LINE_LEN-1:0] data_rdata [0:`CACHE_WAY-1];
    
    // Hit detection
    wire tag_hit [0:`CACHE_WAY-1];
    wire [1:0] way_selected;
    wire [`LINE_LEN-1:0] data_selected;
    
    // LRU selection
    wire [1:0] way_LRU [0:`CACHE_SET-1];

    // =========================================================================
    // Address Decomposition
    // =========================================================================
    assign {tag, index, offset} = Address;
    
    // =========================================================================
    // Cache Control Logic
    // =========================================================================
    assign Cacheable = (|from_cpu_mem_req_addr[31:5]) && 
                      !from_cpu_mem_req_addr[31] && 
                      !from_cpu_mem_req_addr[30];
                      
    assign Miss = !(tag_hit[0] || tag_hit[1] || tag_hit[2] || tag_hit[3]);
    
    assign Dirty = valid_array[way_LRU[index]][index] && 
                  dirty_array[way_LRU[index]][index];

    // =========================================================================
    // State Machine
    // =========================================================================
    always @(posedge clk) begin
        if (rst) current_state <= WAIT;
        else    current_state <= next_state;
    end

    always @(*) begin
        next_state = WAIT; // Default
        
        case (current_state)
            WAIT: begin
                if (from_cpu_mem_req_valid) begin
                    if (Cacheable)       next_state = TAG_RD;
                    else if (from_cpu_mem_req) next_state = BYPASS_WR;
                    else                 next_state = BYPASS_RD;
                end
            end
            
            TAG_RD: begin
                if (Miss)       next_state = EVICT;
                else if (Mem_req) next_state = CACHE_WR;
                else            next_state = CACHE_RD;
            end
            
            EVICT: begin
                if (Dirty)    next_state = MEM_WR;
                else          next_state = MEM_RD;
            end
             
            MEM_WR: begin
                if (from_mem_wr_req_ready) next_state = CACHE_WB;
            end
            
            CACHE_WB: begin
                if (from_mem_wr_data_ready && to_mem_wr_data_last) 
                    next_state = MEM_RD;
            end
            
            MEM_RD: begin
                if (from_mem_rd_req_ready) next_state = RECV_MEM;
            end
             
            RECV_MEM: begin
                if (from_mem_rd_rsp_valid && from_mem_rd_rsp_last) 
                    next_state = REFILL;
            end
            
            REFILL: begin
                if (Mem_req) next_state = CACHE_WR;
                else         next_state = CACHE_RD;
            end
            
            CACHE_WR:    next_state = WAIT;
            
            CACHE_RD:    next_state = CACHE_RESP;
            
            CACHE_RESP: begin
                if (from_cpu_cache_rsp_ready) next_state = WAIT;
            end
            
            BYPASS_RD: begin
                if (from_mem_rd_req_ready) next_state = MEM_RESP;
            end
            
            MEM_RESP: begin
                if (from_mem_rd_rsp_valid && from_mem_rd_rsp_last) 
                    next_state = CPU_RECV;
            end
            
            CPU_RECV: begin
                if (from_cpu_cache_rsp_ready) next_state = WAIT;
            end
            
            BYPASS_WR: begin
                if (from_mem_wr_req_ready) next_state = CPU_WB;
            end
            
            CPU_WB: begin
                if (from_mem_wr_data_ready && to_mem_wr_data_last) 
                    next_state = WAIT;
            end
        endcase
    end

    // =========================================================================
    // Output Logic
    // =========================================================================
    assign to_cpu_mem_req_ready  = (current_state == WAIT);
    assign to_cpu_cache_rsp_valid= (current_state == CACHE_RESP) || 
                                  (current_state == CPU_RECV);
    
    assign to_cpu_cache_rsp_data = (current_state == CACHE_RESP) ? 
                                  (data_selected >> {offset, 3'b0}) :
                                  (current_state == CPU_RECV) ? 
                                  data_bypass : 32'b0;
    
    // Memory read interface
    assign to_mem_rd_req_valid = (current_state == MEM_RD) || 
                                (current_state == BYPASS_RD);
    
    assign to_mem_rd_req_addr  = (current_state == MEM_RD) ? 
                                 {tag, index, 5'b0} : 
                                 (current_state == BYPASS_RD) ? 
                                 Address : 32'b0;
                                 
    assign to_mem_rd_req_len   = (current_state == MEM_RD) ? 8'd7 : 
                                (current_state == BYPASS_RD) ? 8'd0 : 8'b0;
                                
    assign to_mem_rd_rsp_ready = (current_state == RECV_MEM) || 
                                (current_state == MEM_RESP) || rst;
    
    // Memory write interface
    assign to_mem_wr_req_valid = (current_state == MEM_WR) || 
                                (current_state == BYPASS_WR);
    
    assign to_mem_wr_req_addr  = (current_state == MEM_WR) ? 
                                 {tag_rdata[way_LRU[index]], index, 5'b0} : 
                                 (current_state == BYPASS_WR) ? 
                                 Address : 32'b0;
                                 
    assign to_mem_wr_req_len   = (current_state == MEM_WR) ? 8'd7 : 
                                (current_state == BYPASS_WR) ? 8'd0 : 8'b0;
                                
    assign to_mem_wr_data_valid= (current_state == CACHE_WB) || 
                                (current_state == CPU_WB);
                                
    assign to_mem_wr_data      = (current_state == CACHE_WB) ? data_wb : 
                                (current_state == CPU_WB) ? Write_data : 32'b0;
                                
    assign to_mem_wr_data_strb = (current_state == CACHE_WB) ? 4'b1111 : 
                                (current_state == CPU_WB) ? Write_strb : 4'b0;
                                
    assign to_mem_wr_data_last = (current_state == CACHE_WB && len == 0) ||
                                (current_state == CPU_WB);

    // =========================================================================
    // Tag and Data Arrays Instantiation
    // =========================================================================
    genvar way_idx;
    generate
        for (way_idx = 0; way_idx < `CACHE_WAY; way_idx = way_idx + 1) begin : cache_ways
            // Tag array
            tag_array tags (
                .clk   (clk),
                .waddr (index),
                .raddr (index),
                .wen   (wen[way_idx]),
                .wdata (tag),
                .rdata (tag_rdata[way_idx])
            );
            
            // Hit detection
            assign tag_hit[way_idx] = valid_array[way_idx][index] && 
                                     (tag_rdata[way_idx] == tag);
            
            // Data array
            data_array datas (
                .clk   (clk),
                .waddr (index),
                .raddr (index),
                .wen   (wen[way_idx]),
                .wdata (get_way_wdata(way_idx)),
                .rdata (data_rdata[way_idx])
            );
            
            // Write enable generation
            assign wen[way_idx] = (current_state == REFILL && 
                                  way_LRU[index] == way_idx) ||
                                 (current_state == CACHE_WR && 
                                  way_selected == way_idx);
        end
    endgenerate
    
    // Way write data selection function
    function [`LINE_LEN-1:0] get_way_wdata;
        input integer way;
        begin
            if (current_state == REFILL) begin
                get_way_wdata = {
                    data_recv[7], data_recv[6], data_recv[5], data_recv[4],
                    data_recv[3], data_recv[2], data_recv[1], data_recv[0]
                };
            end
            else if (current_state == CACHE_WR && way_selected == way) begin
                get_way_wdata = data_rdata[way] & ~get_write_mask() | get_write_data();
            end
            else begin
                get_way_wdata = 0;
            end
        end
    endfunction
    
    // Helper functions for write data generation
    function [`LINE_LEN-1:0] get_write_mask;
        begin
            get_write_mask = {
                224'b0,
                {{8{Write_strb[3]}}, {{8{Write_strb[2]}}, 
                {{8{Write_strb[1]}}, {{8{Write_strb[0]}}}
            } << {offset, 3'b0};
        end
    endfunction
    
    function [`LINE_LEN-1:0] get_write_data;
        begin
            get_write_data = {
                224'b0,
                (Write_data[31:24] & {8{Write_strb[3]}}),
                (Write_data[23:16] & {8{Write_strb[2]}}),
                (Write_data[15:8]  & {8{Write_strb[1]}}),
                (Write_data[7:0]   & {8{Write_strb[0]}})
            } << {offset, 3'b0};
        end
    endfunction

    // =========================================================================
    // Way Selection Logic
    // =========================================================================
    assign way_selected = 
        tag_hit[0] ? 2'd0 :
        tag_hit[1] ? 2'd1 :
        tag_hit[2] ? 2'd2 :
        tag_hit[3] ? 2'd3 : 2'd0; // Default to way0 if no hit (shouldn't happen)
        
    assign data_selected = data_rdata[way_selected];

    // =========================================================================
    // LRU Management
    // =========================================================================
    genvar set_idx;
    generate
        for (set_idx = 0; set_idx < `CACHE_SET; set_idx = set_idx + 1) begin : lru_management
            // LRU way selection
            assign way_LRU[set_idx] = get_lru_way(set_idx);
            
            function [1:0] get_lru_way;
                input integer set;
                begin
                    // Find first invalid way
                    if (!valid_array[0][set]) get_lru_way = 2'd0;
                    else if (!valid_array[1][set]) get_lru_way = 2'd1;
                    else if (!valid_array[2][set]) get_lru_way = 2'd2;
                    else if (!valid_array[3][set]) get_lru_way = 2'd3;
                    // If all valid, select least recently used
                    else begin
                        if (LRU_cnt[0][set] >= LRU_cnt[1][set] &&
                            LRU_cnt[0][set] >= LRU_cnt[2][set] &&
                            LRU_cnt[0][set] >= LRU_cnt[3][set]) 
                            get_lru_way = 2'd0;
                        else if (LRU_cnt[1][set] >= LRU_cnt[0][set] &&
                                 LRU_cnt[1][set] >= LRU_cnt[2][set] &&
                                 LRU_cnt[1][set] >= LRU_cnt[3][set]) 
                            get_lru_way = 2'd1;
                        else if (LRU_cnt[2][set] >= LRU_cnt[0][set] &&
                                 LRU_cnt[2][set] >= LRU_cnt[1][set] &&
                                 LRU_cnt[2][set] >= LRU_cnt[3][set]) 
                            get_lru_way = 2'd2;
                        else 
                            get_lru_way = 2'd3;
                    end
                end
            endfunction
        end
    endgenerate

    // =========================================================================
    // Cache Data Path
    // =========================================================================
    always @(posedge clk) begin
        // Capture CPU request at WAIT state
        if (current_state == WAIT && from_cpu_mem_req_valid) begin
            Address    <= from_cpu_mem_req_addr;
            Write_data <= from_cpu_mem_req_wdata;
            Write_strb <= from_cpu_mem_req_wstrb;
            Mem_req    <= from_cpu_mem_req;
        end
        
        // Reset initialization
        if (rst) begin
            integer i, j;
            for (i = 0; i < `CACHE_WAY; i = i + 1) begin
                for (j = 0; j < `CACHE_SET; j = j + 1) begin
                    valid_array[i][j] <= 1'b0;
                    dirty_array[i][j] <= 1'b0;
                    LRU_cnt[i][j] <= 4'd0;
                end
            end
        end 
        else begin
            // Eviction handling
            if (current_state == EVICT) begin
                valid_array[way_LRU[index]][index] <= 1'b0; // Invalidate
                len <= 3'b0; // Initialize write counter
            end
            
            // Cache write-back handling
            if (current_state == CACHE_WB) begin
                if (from_mem_wr_data_ready) begin
                    data_wb <= data_rdata[way_LRU[index]] >> {len, 5'b0};
                    len <= len + 1;
                end
            end
            
            // Memory read handling
            if (current_state == MEM_RD) begin
                len <= 3'b0; // Initialize read counter
            end
            
            // Receive memory data
            if (current_state == RECV_MEM && from_mem_rd_rsp_valid) begin
                data_recv[len] <= from_mem_rd_rsp_data;
                len <= len + 1;
            end
            
            // Cache refill
            if (current_state == REFILL) begin
                valid_array[way_LRU[index]][index] <= 1'b1;
                dirty_array[way_LRU[index]][index] <= 1'b0;
                LRU_cnt[way_LRU[index]][index] <= 4'd0;
            end
            
            // Update LRU counters on cache hit
            if (current_state == CACHE_RESP && from_cpu_cache_rsp_ready) begin
                integer way;
                for (way = 0; way < `CACHE_WAY; way = way + 1) begin
                    if (way != way_selected) begin
                        LRU_cnt[way][index] <= LRU_cnt[way][index] + 1;
                    end
                end
            end
            
            // Set dirty bit on write
            if (current_state == CACHE_WR) begin
                dirty_array[way_selected][index] <= 1'b1;
            end
            
            // Bypass read handling
            if (current_state == MEM_RESP && from_mem_rd_rsp_valid) begin
                data_bypass <= from_mem_rd_rsp_data;
            end
        end
    end

endmodule
