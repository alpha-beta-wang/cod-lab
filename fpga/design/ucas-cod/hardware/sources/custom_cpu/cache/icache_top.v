`timescale 10ns / 1ns

`define CACHE_SET	8
`define CACHE_WAY	4
`define TAG_LEN		24
`define LINE_LEN	256

module icache_top (
	input	      clk,
	input	      rst,
	
	//CPU interface
	/** CPU instruction fetch request to Cache: valid signal */
	input         from_cpu_inst_req_valid,
	/** CPU instruction fetch request to Cache: address (4 byte alignment) */
	input  [31:0] from_cpu_inst_req_addr,
	/** Acknowledgement from Cache: ready to receive CPU instruction fetch request */
	output        to_cpu_inst_req_ready,
	
	/** Cache responses to CPU: valid signal */
	output        to_cpu_cache_rsp_valid,
	/** Cache responses to CPU: 32-bit Instruction value */
	output [31:0] to_cpu_cache_rsp_data,
	/** Acknowledgement from CPU: Ready to receive Instruction */
	input	      from_cpu_cache_rsp_ready,

	//Memory interface (32 byte aligned address)
	/** Cache sending memory read request: valid signal */
	output        to_mem_rd_req_valid,
	/** Cache sending memory read request: address (32 byte alignment) */
	output [31:0] to_mem_rd_req_addr,
	/** Acknowledgement from memory: ready to receive memory read request */
	input         from_mem_rd_req_ready,

	/** Memory return read data: valid signal of one data beat */
	input         from_mem_rd_rsp_valid,
	/** Memory return read data: 32-bit one data beat */
	input  [31:0] from_mem_rd_rsp_data,
	/** Memory return read data: if current data beat is the last in this burst data transmission */
	input         from_mem_rd_rsp_last,
	/** Acknowledgement from cache: ready to receive current data beat */
	output        to_mem_rd_rsp_ready
);

//TODO: Please add your I-Cache code here
	// cpu地址译码
	wire [23:0] tag;
	wire [2:0]  index;
	wire [4:0]  offset;
	assign tag    = from_cpu_inst_req_addr[31:8];
	assign index  = from_cpu_inst_req_addr[7:5];
	assign offset = from_cpu_inst_req_addr[4:0];

	// Valid bit
	reg valid_array [`CACHE_SET-1:0][`CACHE_WAY-1:0];

	// Tag array
	reg [`TAG_LEN-1:0] tag_array [`CACHE_SET-1:0][`CACHE_WAY-1:0];

	// Data array: 每块256 bit（32 byte），4-way，每组8组
	reg [`LINE_LEN-1:0] data_array [`CACHE_SET-1:0][`CACHE_WAY-1:0];

	// 状态机
	reg [7:0] state;
	reg [7:0] next_state;

	`define WAIT 8'b00000001
	`define TAG_RD 8'b00000010
	`define EVICT 8'b00000100
	`define CACHE_RD 8'b00001000
	`define RESP 8'b00010000
	`define MEM_RD 8'b00100000
	`define RECV 8'b01000000
	`define REFILL 8'b10000000

	always @(posedge clk or posedge rst) begin
		if (rst) begin
			state <= `WAIT;
		end else begin
			state <= next_state;
		end
	end

	always @(*) begin
		case (state)
			`WAIT: begin
				if (from_cpu_inst_req_valid) next_state = `TAG_RD;
				else next_state = WAIT;
			end
			`TAG_RD: begin
				if (read_hit) next_state = `CACHE_RD;
				else next_state = `EVICT;
			end
			`EVICT: begin
				next_state = `MEM_RD;
			end
			`CACHE_RD: begin
				next_state = `RESP;
			end
			`RESP: begin
				if (from_cpu_cache_rsp_ready) next_state = `WAIT;
				else next_state = `RESP;
			end
			`MEM_RD: begin
				if (from_mem_rd_req_ready) next_state = `RECV;
				else next_state = `MEM_RD;
			end
			`RECV: begin
				if (from_mem_rd_rsp_valid && from_mem_rd_rsp_last) next_state = `REFILL;
				else next_state = `RECV;
			end
			`REFILL: begin
				next_state = `RESP;
			end
			default: next_state = `WAIT;
		endcase
	end

	// 命中判断
	wire hit0;
	wire hit1;
	wire hit2;
	wire hit3;

	assign hit0 = valid_array[index][0] && (tag_array[index][0] == tag);
	assign hit1 = valid_array[index][1] && (tag_array[index][1] == tag);
	assign hit2 = valid_array[index][2] && (tag_array[index][2] == tag);
	assign hit3 = valid_array[index][3] && (tag_array[index][3] == tag);

	wire read_hit;

	assign read_hit = hit0 || hit1 || hit2 || hit3;

	// 读数据
	wire [`LINE_LEN-1:0] hit_block_data;
	assign hit_block_data = (hit0) ? data_array[index][0] :
	                        (hit1) ? data_array[index][1] :
	                        (hit2) ? data_array[index][2] :
	                        (hit3) ? data_array[index][3] : 256'b0;

	wire [2:0] word_offset;// offset对应的字
	assign word_offset = offset[4:2];

	// wire [31:0] selected_instr;// 提取指令
	// assign selected_instr = hit_block_data >> (word_offset * 32);

	// 未命中时的突发读取
	assign to_mem_rd_req_valid = state[5]; // MEM_RD
	assign to_mem_rd_req_addr = {tag, index, 5'b0}; // 32字节对齐

	reg [255:0] recv_data;
	reg [2:0] recv_cnt;
	always @(posedge clk) begin // or posedge rst?
		if (rst) begin
			recv_cnt <= 3'b0;
			recv_data <= 256'b0;// 
		end else if (state[6] && from_mem_rd_rsp_valid) begin // RECV
			recv_data[recv_cnt * 32 + 31 : recv_cnt * 32] <= from_mem_rd_rsp_data;
			recv_cnt <= recv_cnt + 1;
		end else if (!state[6]) begin
			recv_cnt <= 3'b0; // 重置接收计数器
			recv_data <= 256'b0; // 重置接收数据 // 
		end
	end

	assign to_mem_rd_rsp_ready = (state == RECV);

	// 填充数据到缓存
	reg [1:0] refill_cnt [`CACHE_SET-1:0];
	
	always @(posedge clk) begin // or posedge rst?
		if (rst) begin
			valid_array[0][0] <= 0; valid_array[0][1] <= 0; valid_array[0][2] <= 0; valid_array[0][3] <= 0;
			valid_array[1][0] <= 0; valid_array[1][1] <= 0; valid_array[1][2] <= 0; valid_array[1][3] <= 0;
			valid_array[2][0] <= 0; valid_array[2][1] <= 0; valid_array[2][2] <= 0; valid_array[2][3] <= 0;
			valid_array[3][0] <= 0; valid_array[3][1] <= 0; valid_array[3][2] <= 0; valid_array[3][3] <= 0;
			valid_array[4][0] <= 0; valid_array[4][1] <= 0; valid_array[4][2] <= 0; valid_array[4][3] <= 0;
			valid_array[5][0] <= 0; valid_array[5][1] <= 0; valid_array[5][2] <= 0; valid_array[5][3] <= 0;
			valid_array[6][0] <= 0; valid_array[6][1] <= 0; valid_array[6][2] <= 0; valid_array[6][3] <= 0;
			valid_array[7][0] <= 0; valid_array[7][1] <= 0; valid_array[7][2] <= 0; valid_array[7][3] <= 0;
		end
		else if (state[7]) begin // REFILL
			// 填充数据到缓存
				valid_array[index][refill_cnt[index]] <= 1'b1;// 需等recv_cnt == 3'b111?
				tag_array[index][refill_cnt[index]] <= tag;
				data_array[index][refill_cnt[index]] <= recv_data;
				refill_cnt[index] <= refill_cnt[index] + 1; // 更新填充计数器
		end
	end

	// 向cpu提供指令数据
	reg [31:0] inst_data;
	always @(posedge clk) begin
		if (state[3]) begin // CACHE_RD
			// inst_data <= selected_instr;
			inst_data <= hit_block_data >> (word_offset * 32);
		end else if (state[7]) begin // REFILL
			inst_data <= recv_data[offset[4:2]*32 + 31 : offset[4:2]*32];
		end
	end

	assign to_cpu_cache_rsp_data = inst_data;
	assign to_cpu_cache_rsp_valid = state[4]; // RESP
	assign to_cpu_inst_req_ready  = state[0]; // WAIT

endmodule

