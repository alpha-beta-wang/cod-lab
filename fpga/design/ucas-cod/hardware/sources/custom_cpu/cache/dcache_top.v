`timescale 10ns / 1ns

`define CACHE_SET	8
`define CACHE_WAY	4
`define TAG_LEN		24
`define LINE_LEN	256

module dcache_top (
	input	      clk,
	input	      rst,
  
	//CPU interface
	/** CPU memory/IO access request to Cache: valid signal */
	input         from_cpu_mem_req_valid,
	/** CPU memory/IO access request to Cache: 0 for read; 1 for write (when req_valid is high) */
	input         from_cpu_mem_req,
	/** CPU memory/IO access request to Cache: address (4 byte alignment) */
	input  [31:0] from_cpu_mem_req_addr,
	/** CPU memory/IO access request to Cache: 32-bit write data */
	input  [31:0] from_cpu_mem_req_wdata,
	/** CPU memory/IO access request to Cache: 4-bit write strobe */
	input  [ 3:0] from_cpu_mem_req_wstrb,
	/** Acknowledgement from Cache: ready to receive CPU memory access request */
	output        to_cpu_mem_req_ready,
		
	/** Cache responses to CPU: valid signal */
	output        to_cpu_cache_rsp_valid,
	/** Cache responses to CPU: 32-bit read data */
	output [31:0] to_cpu_cache_rsp_data,
	/** Acknowledgement from CPU: Ready to receive read data */
	input         from_cpu_cache_rsp_ready,
		
	//Memory/IO read interface
	/** Cache sending memory/IO read request: valid signal */
	output        to_mem_rd_req_valid,
	/** Cache sending memory read request: address
	  * 4 byte alignment for I/O read 
	  * 32 byte alignment for cache read miss */
	output [31:0] to_mem_rd_req_addr,
        /** Cache sending memory read request: burst length
	  * 0 for I/O read (read only one data beat)
	  * 7 for cache read miss (read eight data beats) */
	output [ 7:0] to_mem_rd_req_len,
        /** Acknowledgement from memory: ready to receive memory read request */
	input	      from_mem_rd_req_ready,

	/** Memory return read data: valid signal of one data beat */
	input	      from_mem_rd_rsp_valid,
	/** Memory return read data: 32-bit one data beat */
	input  [31:0] from_mem_rd_rsp_data,
	/** Memory return read data: if current data beat is the last in this burst data transmission */
	input	      from_mem_rd_rsp_last,
	/** Acknowledgement from cache: ready to receive current data beat */
	output        to_mem_rd_rsp_ready,

	//Memory/IO write interface
	/** Cache sending memory/IO write request: valid signal */
	output        to_mem_wr_req_valid,
	/** Cache sending memory write request: address
	  * 4 byte alignment for I/O write 
	  * 4 byte alignment for cache write miss
          * 32 byte alignment for cache write-back */
	output [31:0] to_mem_wr_req_addr,
        /** Cache sending memory write request: burst length
          * 0 for I/O write (write only one data beat)
          * 0 for cache write miss (write only one data beat)
          * 7 for cache write-back (write eight data beats) */
	output [ 7:0] to_mem_wr_req_len,
        /** Acknowledgement from memory: ready to receive memory write request */
	input         from_mem_wr_req_ready,

	/** Cache sending memory/IO write data: valid signal for current data beat */
	output        to_mem_wr_data_valid,
	/** Cache sending memory/IO write data: current data beat */
	output [31:0] to_mem_wr_data,
	/** Cache sending memory/IO write data: write strobe
	  * 4'b1111 for cache write-back 
	  * other values for I/O write and cache write miss according to the original CPU request*/ 
	output [ 3:0] to_mem_wr_data_strb,
	/** Cache sending memory/IO write data: if current data beat is the last in this burst data transmission */
	output        to_mem_wr_data_last,
	/** Acknowledgement from memory/IO: ready to receive current data beat */
	input	      from_mem_wr_data_ready
);

  //TODO: Please add your D-Cache code here
	// 地址分类常量
    `define BYPASS_ADDR_LOW 32'h0000001F; // 0x00-0x1F
    `define BYPASS_ADDR_HIGH 32'h40000000; // I/O空间起始地址

	// 地址分解
	wire [23:0] tag;
	wire [2:0]  index;
	wire [4:0]  offset;
	assign tag    = from_cpu_mem_req_addr[31:8];
	assign index  = from_cpu_mem_req_addr[7:5];
	assign offset = from_cpu_mem_req_addr[4:0];
	
	// 缓存阵列
	reg valid_arr [`CACHE_SET-1:0][`CACHE_WAY-1:0];  // Valid位阵列 (8组x4路)
	reg dirty_arr [`CACHE_SET-1:0][`CACHE_WAY-1:0];  // Dirty位阵列 (8组x4路)
	reg [`TAG_LEN-1:0]   tag_arr [`CACHE_SET-1:0][`CACHE_WAY-1:0]; // Tag阵列 (8x4x24)
	reg [`LINE_LEN-1:0]  data_arr [`CACHE_SET-1:0][`CACHE_WAY-1:0]; // Data阵列 (8x4x256)

	// 复位初始化
	always @(posedge clk or posedge rst) begin
		if (rst) begin
			// 初始化所有Valid位为0
			valid_arr[0][0] <= 1'b0; dirty_arr[0][0] <= 1'b0;
			valid_arr[0][1] <= 1'b0; dirty_arr[0][1] <= 1'b0;
			valid_arr[0][2] <= 1'b0; dirty_arr[0][2] <= 1'b0;
			valid_arr[0][3] <= 1'b0; dirty_arr[0][3] <= 1'b0;

			valid_arr[1][0] <= 1'b0; dirty_arr[1][0] <= 1'b0;
			valid_arr[1][1] <= 1'b0; dirty_arr[1][1] <= 1'b0;
			valid_arr[1][2] <= 1'b0; dirty_arr[1][2] <= 1'b0;
			valid_arr[1][3] <= 1'b0; dirty_arr[1][3] <= 1'b0;

			valid_arr[2][0] <= 1'b0; dirty_arr[2][0] <= 1'b0;
			valid_arr[2][1] <= 1'b0; dirty_arr[2][1] <= 1'b0;
			valid_arr[2][2] <= 1'b0; dirty_arr[2][2] <= 1'b0;
			valid_arr[2][3] <= 1'b0; dirty_arr[2][3] <= 1'b0;

			valid_arr[3][0] <= 1'b0; dirty_arr[3][0] <= 1'b0;
			valid_arr[3][1] <= 1'b0; dirty_arr[3][1] <= 1'b0;
			valid_arr[3][2] <= 1'b0; dirty_arr[3][2] <= 1'b0;
			valid_arr[3][3] <= 1'b0; dirty_arr[3][3] <= 1'b0;

			valid_arr[4][0] <= 1'b0; dirty_arr[4][0] <= 1'b0;
			valid_arr[4][1] <= 1'b0; dirty_arr[4][1] <= 1'b0;
			valid_arr[4][2] <= 1'b0; dirty_arr[4][2] <= 1'b0;
			valid_arr[4][3] <= 1'b0; dirty_arr[4][3] <= 1'b0;

			valid_arr[5][0] <= 1'b0; dirty_arr[5][0] <= 1'b0;
			valid_arr[5][1] <= 1'b0; dirty_arr[5][1] <= 1'b0;
			valid_arr[5][2] <= 1'b0; dirty_arr[5][2] <= 1'b0;
			valid_arr[5][3] <= 1'b0; dirty_arr[5][3] <= 1'b0;

			valid_arr[6][0] <= 1'b0; dirty_arr[6][0] <= 1'b0;
			valid_arr[6][1] <= 1'b0; dirty_arr[6][1] <= 1'b0;
			valid_arr[6][2] <= 1'b0; dirty_arr[6][2] <= 1'b0;
			valid_arr[6][3] <= 1'b0; dirty_arr[6][3] <= 1'b0;

			valid_arr[7][0] <= 1'b0; dirty_arr[7][0] <= 1'b0;
			valid_arr[7][1] <= 1'b0; dirty_arr[7][1] <= 1'b0;
			valid_arr[7][2] <= 1'b0; dirty_arr[7][2] <= 1'b0;
			valid_arr[7][3] <= 1'b0; dirty_arr[7][3] <= 1'b0;

		end
	end

	// 状态机
	`define WAIT 7'b0000001
	`define TAG_RD 7'b0000010
	`define CACHE_RD 7'b0000100
	`define MEM_RD 7'b0001000
	`define MEM_WR 7'b0010000
	`define REFILL 7'b0100000
	`define BYPASS 7'b1000000 // 旁路处理

	reg [6:0] state;
	reg [6:0] next_state;

	always @(posedge clk or posedge rst) begin
		if (rst) begin
			state <= `WAIT;
		end else begin
			state <= next_state;
		end
	end

	always @ (*) begin
		case (state)
			`WAIT: begin
				if (from_cpu_mem_req_valid) begin
					if ((from_cpu_mem_req_addr <= 32'h0000001F) | (from_cpu_mem_req_addr >= 32'h40000000)) begin 
						next_state = `BYPASS;
					end else begin // 其他读请求
						next_state = `TAG_RD;
					end
				end else begin
					next_state = `WAIT;
				end
			end

			`TAG_RD: begin
				if (read_hit) next_state = `CACHE_RD;
				else begin 
					if (dirty_arr[index][selected_way]) next_state = `MEM_WR; // 需要写回  (?)
					else next_state = `MEM_RD; // 直接读取内存
				end
			end

			`CACHE_RD: begin
				next_state = `WAIT; // 读取缓存行
			end

			`MEM_RD: begin
				if (from_mem_rd_req_ready) next_state = `REFILL; // 内存读取请求准备好
				else next_state = `MEM_RD;
			end

			`MEM_WR: begin
				if (to_mem_wr_data_valid && from_mem_wr_req_ready && evict_cnt == 3'd7)  begin
					next_state = `MEM_RD; // 内存写请求准备好 （？）
				end else begin 
					next_state = `MEM_WR;
				end
			end	

			`REFILL: begin
				if (from_mem_rd_rsp_valid && from_mem_rd_rsp_last) begin
					next_state = `WAIT; // 内存读取响应完成
				end else begin
					next_state = `REFILL; // 等待内存读取响应
				end
			end

			`BYPASS: begin
				if (is_read) begin
					if (bypass_read_done) next_state = `WAIT; // 旁路读请求完成
					else next_state = `BYPASS;
				end else begin
					if (bypass_write_done) next_state = `WAIT; // 旁路写请求完成
					else next_state = `BYPASS;
				end
			end

			default: next_state = `WAIT;

		endcase
	end

	// cpu数据接收
	// reg bypass_read;// 旁路读/写请求
	reg is_read;
	reg [31:0] req_addr;
	reg [31:0] req_wdata;
	reg [3:0]  req_wstrb;

	always @(posedge clk) begin
		if (state == `WAIT && from_cpu_mem_req_valid && to_cpu_mem_req_ready) begin
			is_read <= !from_cpu_mem_req;            // 保存读/写标志，读0，写1
			req_addr     <= from_cpu_mem_req_addr;       // 保存地址
			req_wdata    <= from_cpu_mem_req_wdata;      // 保存写数据
			req_wstrb    <= from_cpu_mem_req_wstrb;      // 保存写 strobe
		end
	end

	// always @ (posedge clk) begin // 记录是内存读还是内存写请求
	// 	if (state == `WAIT && next_state == `BYPASS) begin
	// 		bypass_read <= !from_cpu_mem_req; // 读0，写1
	// 	end
	// end

	// always @ (posedge clk) begin // 记录cpu请求
	// 	if (state == `WAIT && from_cpu_mem_req_valid && to_cpu_mem_req_ready) begin
	// 		is_read <= !from_cpu_mem_req; // 读0，写1
	// 	end
	// end

	// 旁路处理
	wire bypass_read_done;// 旁路读请求完成
	wire bypass_write_done;// 旁路写请求完成

	assign bypass_read_done = (state == `BYPASS && from_mem_rd_rsp_valid && from_mem_rd_rsp_last);// 收到mem的read response，只1拍
	assign bypass_write_done = (state == `BYPASS && to_mem_wr_data_valid && from_mem_wr_data_ready && to_mem_wr_data_last); // 写数据握手成功

	// assign to_mem_rd_req_valid = (state == `BYPASS && is_read && !to_mem_rd_req_valid); // 旁路读请求
	// assign to_mem_rd_req_addr = {32{state == `BYPASS}} & from_cpu_mem_req_addr; // 直接使用CPU请求
	// assign to_mem_rd_req_len = {8{state == `BYPASS}} & 8'h00; // 只读一个数据拍

	// assign to_mem_wr_data_valid = (state == `BYPASS && !is_read && !to_mem_wr_data_valid); // 旁路写请求
	// assign to_mem_wr_data = {32{state == `BYPASS}} & from_cpu_mem_req_wdata; // 直接使用CPU请求
	// assign to_mem_wr_data_strb = {4{state == `BYPASS}} & from_cpu_mem_req_wstrb; // 直接使用CPU请求
	// assign to_mem_wr_data_last = (state == `BYPASS && !is_read && !to_mem_wr_data_last); // 只写一个数据拍 (?)


	// 命中判断
	wire [`CACHE_WAY-1:0] hit;
	wire read_hit;

	assign hit[0] = valid_arr[index][0] && (tag_arr[index][0] == tag);
	assign hit[1] = valid_arr[index][1] && (tag_arr[index][1] == tag);
	assign hit[2] = valid_arr[index][2] && (tag_arr[index][2] == tag);
	assign hit[3] = valid_arr[index][3] && (tag_arr[index][3] == tag);
	assign read_hit = |hit; // 只要有一个命中就认为是命中

	// hit 排序逻辑
	reg [1:0] selected_way; // 选择的命中路
	always @ (*) begin
		if (hit[0]) selected_way = 2'b00;
		else if (hit[1]) selected_way = 2'b01;
		else if (hit[2]) selected_way = 2'b10;
		else if (hit[3]) selected_way = 2'b11;
		else selected_way = 2'b00; // 默认值
	end

	// cache读
	

	// cache写
	always @ (posedge clk) begin
		if (from_cpu_mem_req_valid && from_cpu_mem_req == 1'b1) begin // 写请求
			if (read_hit) begin
				if (state == `TAG_RD) begin
					data_arr[index][replace_way[index]][offset * 8 +: 32] <= from_cpu_mem_req_wdata; // 位选择写法，写入数据
					dirty_arr[index][replace_way[index]] <= 1'b1; // 设置dirty
				end
			end 
			// else if (state == `REFILL) begin
			// 	if (from_mem_rd_rsp_valid && from_mem_rd_rsp_last) begin
			// 		data_arr[index][replace_way[index]] <= from_mem_rd_rsp_data; // 填充数据 （？）
			// 		valid_arr[index][replace_way[index]] <= 1'b1; // 设置valid
			// 		tag_arr[index][replace_way[index]] <= tag; // 更新tag
			// 		dirty_arr[index][replace_way[index]] <= 1'b0; // 清除dirty位
			// 	end
			// end
		end
	end

	// REFILL逻辑
	reg [255:0] refill_data;
	reg [2:0]   refill_cnt;

	always @(posedge clk or posedge rst) begin
		if (rst) begin
			refill_data <= 256'b0;
			refill_cnt  <= 3'd0;
		end else if (state == `REFILL && from_mem_rd_rsp_valid) begin
			refill_data[refill_cnt * 32 +: 32] <= from_mem_rd_rsp_data;
			if (from_mem_rd_rsp_last) begin
				data_arr[index][replace_way[index]] <= refill_data;
				tag_arr[index][replace_way[index]] <= tag;
				valid_arr[index][replace_way[index]] <= 1'b1;
				dirty_arr[index][replace_way[index]] <= 1'b0;
			end
			refill_cnt <= refill_cnt + 1;
		end else if (state != `REFILL) begin
			refill_cnt <= 3'd0;
		end
	end


	// 缓存替换策略实现，采用循环替换方式
	reg [1:0] replace_way [`CACHE_SET-1:0]; // 每组的替换路
	always @ (posedge clk) begin
		if (rst) begin
			replace_way[0] <= 2'b00;
			replace_way[1] <= 2'b00;
			replace_way[2] <= 2'b00;
			replace_way[3] <= 2'b00;
			replace_way[4] <= 2'b00;
			replace_way[5] <= 2'b00;
			replace_way[6] <= 2'b00;
			replace_way[7] <= 2'b00;
		end else if (state == `REFILL) begin
			// if (from_mem_rd_rsp_valid && from_mem_rd_rsp_last) begin
				// 替换当前组的路
				replace_way[index] <= replace_way[index] + 1;
			// end
		end
	end

	// 与cpu端口信号连接
	assign to_cpu_mem_req_ready = (state == `WAIT); // 只有在等待状态才能接收CPU请求
	// assign to_cpu_cache_rsp_valid = (state == `CACHE_RD || state == `REFILL || state == `BYPASS) && from_cpu_cache_rsp_ready; // 只有在缓存读取状态或填充状态且命中时才有效
	assign to_cpu_cache_rsp_valid = ((state == `CACHE_RD) || (state == `REFILL && from_mem_rd_rsp_valid && from_mem_rd_rsp_last) ||
									(state == `BYPASS && is_read && from_mem_rd_rsp_valid && from_mem_rd_rsp_last));

	
	wire [31:0] cache_read_data;
	wire [1:0] read_way;
	assign read_way = (state == `REFILL) ? replace_way[index] : selected_way;
	assign cache_read_data = data_arr[index][read_way][offset*8 +: 32];// （地址计算正确？）
	assign to_cpu_cache_rsp_data = (state == `BYPASS) ? from_mem_rd_rsp_data : cache_read_data;

	// 内存读请求
	assign to_mem_rd_req_valid = (state == `MEM_RD) || (state == `BYPASS && is_read); // 内存读取请求
	assign to_mem_rd_req_addr =  (state == `MEM_RD) ? {tag, index, 5'b0} :
								 (state == `BYPASS && is_read) ? req_addr : 32'b0; // 32字节对齐
	assign to_mem_rd_req_len = (state == `MEM_RD) ? 8'h07 : // 读取8个数据拍
							   (state == `BYPASS && is_read) ? 8'h00 : 8'b0; // 只读一个数据拍
	assign to_mem_rd_rsp_ready = (state == `REFILL) || (state == `BYPASS && is_read); // 准备接收内存读取响应 （REFILL?)

	// 内存写请求
	reg  [2:0] evict_cnt; // 写回计数器

	reg bypass_wr_sent;
	always @(posedge clk or posedge rst) begin
		if (rst)
			bypass_wr_sent <= 1'b0;
		else if (state == `BYPASS && !is_read && to_mem_wr_data_valid && from_mem_wr_data_ready)
			bypass_wr_sent <= 1'b1;
		else if (state != `BYPASS)
			bypass_wr_sent <= 1'b0;
	end
	assign to_mem_wr_data_valid = (state == `BYPASS && !is_read && !bypass_wr_sent) || (state == `MEM_WR);// （？）
	// assign to_mem_wr_data_valid = (state == `BYPASS && !is_read) || (state == `MEM_WR); 
	assign to_mem_wr_data = {32{state == `BYPASS}} & req_wdata | {32{state == `MEM_WR}} & data_arr[index][replace_way[index]][evict_cnt*32 +:32]; // 直接使用CPU请求
	assign to_mem_wr_data_strb = {4{state == `BYPASS}} & req_wstrb | {4{state == `MEM_WR}} & 4'b1111;; // 直接使用CPU请求
	
	assign to_mem_wr_req_valid = (state == `MEM_WR) || (state == `BYPASS && !is_read);
	assign to_mem_wr_req_addr = {tag_arr[index][replace_way[index]], index, 5'b0};  // 拼接
	// assign to_mem_wr_req_len  = {8{state == `MEM_WR}} & 8'd7 | {8{state == `BYPASS}} & 8'd0;  // 写回一整个 block，或只写一个word
	assign to_mem_wr_req_len = (state == `MEM_WR) ? 8'd7 :
                           (state == `BYPASS && !is_read) ? 8'd0 : 8'd0;
	assign to_mem_wr_data_last  = (state == `MEM_WR && evict_cnt==3'd7) || (state == `BYPASS && !is_read);; // 写回最后一个数据拍，或旁路写请求的最后一个数据拍

	always @(posedge clk) begin// 写回完成清楚dirty
		if (state == `MEM_WR && to_mem_wr_data_valid && from_mem_wr_data_ready && evict_cnt == 3'd7) begin
			dirty_arr[index][replace_way[index]] <= 1'b0;
		end
	end


	always @(posedge clk or posedge rst) begin
		if (rst)
			evict_cnt <= 3'd0;
		else if (state==`MEM_WR && to_mem_wr_data_valid && from_mem_wr_data_ready)
			evict_cnt <= evict_cnt+1;
		else if (state!=`MEM_WR)
			evict_cnt <= 3'd0;
	end


endmodule

