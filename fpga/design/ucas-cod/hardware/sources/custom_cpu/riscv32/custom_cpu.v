`timescale 10ns / 1ns

module custom_cpu(
	input         clk,
	input         rst,

	//Instruction request channel
	output [31:0] PC,
	output        Inst_Req_Valid,
	input         Inst_Req_Ready,

	//Instruction response channel
	input  [31:0] Instruction,
	input         Inst_Valid,
	output        Inst_Ready,

	//Memory request channel
	output [31:0] Address,
	output        MemWrite,
	output [31:0] Write_data,
	output [ 3:0] Write_strb,
	output        MemRead,
	input         Mem_Req_Ready,

	//Memory data response channel
	input  [31:0] Read_data,
	input         Read_data_Valid,
	output        Read_data_Ready,

	input         intr,

	output [31:0] cpu_perf_cnt_0,
	output [31:0] cpu_perf_cnt_1,
	output [31:0] cpu_perf_cnt_2,
	output [31:0] cpu_perf_cnt_3,
	output [31:0] cpu_perf_cnt_4,
	output [31:0] cpu_perf_cnt_5,
	output [31:0] cpu_perf_cnt_6,
	output [31:0] cpu_perf_cnt_7,
	output [31:0] cpu_perf_cnt_8,
	output [31:0] cpu_perf_cnt_9,
	output [31:0] cpu_perf_cnt_10,
	output [31:0] cpu_perf_cnt_11,
	output [31:0] cpu_perf_cnt_12,
	output [31:0] cpu_perf_cnt_13,
	output [31:0] cpu_perf_cnt_14,
	output [31:0] cpu_perf_cnt_15,

	output [69:0] inst_retire
);

/* The following signal is leveraged for behavioral simulation, 
* which is delivered to testbench.
*
* STUDENTS MUST CONTROL LOGICAL BEHAVIORS of THIS SIGNAL.
*
* inst_retired (70-bit): detailed information of the retired instruction,
* mainly including (in order) 
* { 
*   reg_file write-back enable  (69:69,  1-bit),
*   reg_file write-back address (68:64,  5-bit), 
*   reg_file write-back data    (63:32, 32-bit),  
*   retired PC                  (31: 0, 32-bit)
* }
*
*/
  wire [69:0] inst_retire;

// TODO: Please add your custom CPU code here
	wire			RF_wen;
	wire [4:0]		RF_waddr;
	wire [31:0]		RF_wdata;

	// TODO: PLEASE ADD YOUR CODE BELOW

	wire [4:0] RF_raddr1;
	wire [31:0] RF_rdata1;
	wire [4:0] RF_raddr2;
	wire [31:0] RF_rdata2;

	// instruction type
	`define R 1'd0;
	`define Ical 1'd1;
	`define Iload 1'd2;
	`define Ijmp 1'd3;
	`define S 1'd4;
	`define B 1'd5;
	`define U 1'd6;
	`define J 1'd7;

	reg [7:0] opType;
	`define RType 8'b00000001
	`define ITypeCal 8'b00000010
	`define ITypeLoad 8'b00000100
	`define ITypeJmp 8'b00001000
	`define SType 8'b00010000
	`define BType 8'b00100000
	`define UType 8'b01000000
	`define JType 8'b10000000

	// FSM
	`define	INIT 9'b000000001
    `define	IF 9'b000000010
	`define	IW 9'b000000100	
	`define	ID 9'b000001000
	`define	EX 9'b000010000
	`define	LD 9'b000100000
	`define	RDW 9'b001000000
	`define	ST 9'b010000000
	`define	WB 9'b100000000

	// ALU Operation Code  用于alu的的操作码，宏定义提高代码可读性
	`define ALUopAND 3'b000
	`define ALUopOR  3'b001
	`define ALUopADD 3'b010
	`define ALUopSUB 3'b110
	`define ALUopSLT 3'b111
	`define ALUopXOR 3'b100
	`define ALUopNOR 3'b101
	`define ALUopSLTU 3'b011
	
	reg [8:0] state; 
	reg [8:0] next_state;

	// rst
	always @(posedge clk) begin
		if (rst) begin
			state <= `INIT;
		end else begin
			state <= next_state;
		end
	end

		// next_state cal
	always @(*) begin
		case (state)
			`INIT: next_state = `IF;
			`IF: begin
				if (Inst_Req_Ready) begin
					next_state = `IW;
				end else begin
					next_state = `IF;
				end
			end
			`IW: begin
				if (Inst_Valid) begin
					next_state = `ID;
				end else begin
					next_state = `IW;
				end
			end
			`ID: begin
				next_state = `EX;
				// if (IR) next_state = `EX;
				// else next_state = `IF;
			end
			`EX: begin
				if (opType[`R] || opType[`U] || opType[`J] || opType[`Ical] || opType[`Ijmp]) begin
					next_state = `WB;
				end else if (opType[`B]) begin
					next_state = `IF;
				end else if (opType[`Iload]) begin
					next_state = `LD;
				end else if (opType[`S]) begin
					next_state = `ST;
				end else begin
					next_state = `IF;
				end
			end
			`LD: begin
				if (Mem_Req_Ready) begin
					next_state = `RDW;
				end else begin
					next_state = `LD;
				end
			end
			`RDW: begin
				if (Read_data_Valid) begin
					next_state = `WB;
				end else begin
					next_state = `RDW;
				end
			end
			`ST: begin
				if (Mem_Req_Ready) begin
					next_state = `IF;
				end else begin
					next_state = `ST;
				end
			end
			`WB: begin
				next_state = `IF;
			end
			default: next_state = `IF;
		endcase
	end

	// valid & ready signal
	always @(*) begin
		case (state)
			`INIT: begin
				Inst_Req_Valid = 1'b0;
				Inst_Ready = 1'b1;
				Read_data_Ready = 1'b1;
				MemWrite = 1'b0;
				MemRead = 1'b0;
			end
			`IF: begin
				Inst_Req_Valid = 1'b1;
				Inst_Ready = 1'b0;
				Read_data_Ready = 1'b0;
				MemWrite = 1'b0;
				MemRead = 1'b0;
			end
			`IW: begin
				Inst_Req_Valid = 1'b0;
				Inst_Ready = 1'b1;
			end
			`ID: begin
				Inst_Req_Valid = 1'b0;
				Inst_Ready = 1'b0;
			end
			`LD: begin
				MemRead = 1'b1;
			end
			`RDW: begin
				Read_data_Ready = 1'b1;
				MemRead = 1'b0;
			end
			`ST: begin
				MemWrite = 1'b1;
				// MemRead = 1'b0;
			end
			default: begin
				Inst_Req_Valid = 1'b0;
				Inst_Ready = 1'b0;
				Read_data_Ready = 1'b0;
				MemWrite = 1'b0;
				MemRead = 1'b0;
			end
		endcase
	end

	// Instruction Decoding
	reg [31:0] IR;
	always @(posedge clk) begin
		if (Inst_Valid && Inst_Ready) IR <= Instruction;
	end

	wire [6:0] opcode = IR[6:0];
	wire [4:0] rs1 = IR[19:15];
	wire [4:0] rs2 = IR[24:20];
	wire [4:0] rd = IR[11:7];
	wire [6:0] funct3 = IR[14:12];
	wire [6:0] funct7 = IR[31:25];
	wire [31:0] imm;

	// instruction type decoding
	assign opType[`R] = (opcode == 7'b0110011);
	assign opType[`Ical] = (opcode == 7'b0010011);
	assign opType[`Iload] = (opcode == 7'b0000011);
	assign opType[`Ijmp] = (opcode == 7'b1100111);
	assign opType[`S] = (opcode == 7'b0100011);
	assign opType[`B] = (opcode == 7'b1100011);
	assign opType[`U] = (opcode == 7'b0110111) || (opcode == 7'b0010111);
	assign opType[`J] = (opcode == 7'b1101111);

	// imme generating
	always @(*) begin
		case (opType)
			`ITypeCal: imm = {{20{inst[31]}}, inst[31:20]};
			`ITypeLoad: imm = {{20{inst[31]}}, inst[31:20]};
			`ITypeJmp: imm = {{20{inst[31]}}, inst[31:20]};
			`SType: imm = {{20{inst[31]}}, inst[31:25], inst[11:7]};
			`BType: imm = {{19{inst[31]}}, inst[31], inst[7], inst[30:25], inst[11:8], 1'b0};
			`UType: imm = {inst[31:12], 12'b0};
			`JType: imm = {{11{inst[31]}}, inst[31], inst[19:12], inst[20], inst[30:21], 1'b0};
			default: imm = 32'b0;
		endcase
	end

	// register file
	reg [31:0] Read_data_rf;// 用于Iload指令的读数据，是对Read_data的处理结果

	assign RF_raddr1 = {5{opType[`B]}} & rs1 | {5{opType[`Iload]}} & rs1 |
						{5{opType[`S]}} & rs1 | {5{opType[`Ical]}} & rs1 | {5{opType[`R]}} & rs1;// RF_raddr1 Decode
	assign RF_raddr2 = {5{opType[`B]}} & rs2 | {5{opType[`S]}} & rs2 | {5{opType[`R]}} & rs2;// RF_raddr2 Decode

	wire [31:0] aluResult;// alu运算结果
	wire [31:0] shiftResult;// shifter运算结果
	reg [31:0] PCNext;// PC+4
	reg [31:0] PCRt;// PC+8

	assign RF_wen = (state == `WB && opType[`R]) | (state == `WB && opType[`Ical]) | (state == `WB && opType[`Iload]) | 
	                (state == `WB && opType[`Ijmp]) | (state == `WB && opType[`U]) | (state == `WB && opType[`J]);// RF_wen Generating
	assign RF_waddr = {5{opType[`R]}} & rd;// RF_waddr Generating
	assign RF_wdata = {32{opType[`R]}} & aluResult;// RF_wdata Choose
	
	reg_file rf(
		.clk(clk),
		.waddr(RF_waddr),
		.raddr1(RF_raddr1),
		.raddr2(RF_raddr2),
		.wen(RF_wen),
		.wdata(RF_wdata),
		.rdata1(RF_rdata1),
		.rdata2(RF_rdata2)
	);// rf module

	// shifter control
	wire [4:0] B_shamt = // 送入shifter的偏移量，根据不同指令来自于操作数或寄存器
	wire [1:0] Shiftop = // Shiftop Generating
	// wire [31:0] shiftResult;                            

	shifter shifterImme(
		.A(),//rt reg
		.B(B_shamt),
		.Shiftop(Shiftop),
		.Result(shiftResult)
	);// shifter module

	// Alu Control
	wire [2:0] aluop = {3{state == `IW}} & `ALUopADD | 
					  {3{state != `IW && opType[`R] && funct3 == 3'b000 && funct7[5] == 1'b0}} & `ALUopADD | 
					  {3{state != `IW && opType[`R] && funct3 == 3'b000 && funct7[5] == 1'b1}} & `ALUopSUB | ;// aluop Generating
	
	wire [31:0] aluNum1 = (state == `IW)? PC_reg : RF_rdata1;// alu操作数1

	wire [31:0] aluNum2 = {32{state == `IW}} & 32'h00000004 | 
						  {32{state != `IW && opType[`R] && funct3 == 3'b000}} & RF_rdata2 | 
						  ;// alusrc  操作数2根据指令类型来源于操作数或寄存器；由于是并行操作，需要与0比较的跳转分支指令此处自动赋0，无需额外写出

	// wire [31:0] aluResult;
	wire aluzero;
	alu ALU(
		.A(aluNum1),
		.B(aluNum2),
		.ALUop(aluop),
		.Overflow(),
		.CarryOut(),
		.Zero(aluZero),
		.Result(aluResult)
	);// alu module


endmodule
