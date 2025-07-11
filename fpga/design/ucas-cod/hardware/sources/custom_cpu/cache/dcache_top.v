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

endmodule
