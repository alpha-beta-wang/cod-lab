`timescale 10ns / 1ns

module custom_cpu(
	input         clk,
	input         rst,

	//Instruction request channel
	output [31:0] PC,
	output reg       Inst_Req_Valid,
	input         Inst_Req_Ready,

	//Instruction response channel
	input  [31:0] Instruction,
	input         Inst_Valid,
	output reg       Inst_Ready,

	//Memory request channel
	output [31:0] Address,
	output reg       MemWrite,
	output [31:0] Write_data,
	output [ 3:0] Write_strb,
	output reg       MemRead,
	input         Mem_Req_Ready,

	//Memory data response channel
	input  [31:0] Read_data,
	input         Read_data_Valid,
	output reg       Read_data_Ready,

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
//   wire [69:0] inst_retire;
  reg [31:0] IR;

// TODO: Please add your custom CPU code here
	wire			RF_wen;
	wire [4:0]		RF_waddr;
	wire [31:0]		RF_wdata;

	// TODO: PLEASE ADD YOUR CODE BELOW

	wire [4:0] RF_raddr1;
	wire [31:0] RF_rdata1;
	wire [4:0] RF_raddr2;
	wire [31:0] RF_rdata2;

	// Instruction Type Code(for contrast)  用于指令类型的识别
	`define RType 6'b000000
	`define REGIMMType 6'b000001
	`define JType 5'b00001
	`define ITypeBran 4'b0001
	`define ITypeCal 3'b001
	`define ITypeMemR 1'b1 
	`define ITypeMemW 3'b101

	// Opration Decode 用于对指令的解码，结果从opType输出，用作后续模块的控制信号
	`define Ralu 4'b0000
	`define Rsft 4'b0001
	`define Rjmp 4'b0010
	`define Rmov 4'b0011
	`define REGIMM 4'b0100 
	`define J 4'b0101 
	`define Ibranch 4'b0110 
	`define Ical 4'b0111 
	`define ImemR 4'b1000 
	`define ImemW 4'b1001

	// ALU Operation Code  用于alu的的操作码，宏定义提高代码可读性
	`define ALUopAND 3'b000
	`define ALUopOR  3'b001
	`define ALUopADD 3'b010
	`define ALUopSUB 3'b110
	`define ALUopSLT 3'b111
	`define ALUopXOR 3'b100
	`define ALUopNOR 3'b101
	`define ALUopSLTU 3'b011

	// Shifter Operation Code  用于shifter的操作码
	`define ShiftopSLL 2'b00
	`define ShiftopSRL 2'b10
	`define ShiftopSRA 2'b11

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
	
	reg [8:0] state; 
	reg [8:0] next_state;

	// perfoemance counter
	reg [31:0] cycle_cnt;
	always @(posedge clk) begin
		if (rst) begin
			cycle_cnt <= 32'b0;
		end else begin
			cycle_cnt <= cycle_cnt + 1'b1;
		end
	end
	assign cpu_perf_cnt_0 = cycle_cnt;// cycle cnt

	reg [31:0] inst_cnt;
	always @(posedge clk) begin
		if (rst) begin
			inst_cnt <= 32'b0;
		end else if (state ==  `IF) begin
			inst_cnt <= inst_cnt + 1'b1;
		end
	end
	assign cpu_perf_cnt_1 = inst_cnt;// inst cnt

	reg [31:0] j_cnt;
	always @(posedge clk) begin
		if (rst) begin
			j_cnt <= 32'b0;
		end else if (state ==  `ID && opType == `J) begin
			j_cnt <= j_cnt + 1'b1;
		end
	end
	assign cpu_perf_cnt_2 = j_cnt;// j_cnt

	reg [31:0] mem_cnt;
	always @(posedge clk) begin
		if (rst) begin
			mem_cnt <= 32'b0;
		end else if (state ==  `ID && (opType == `ImemR || opType == `ImemW)) begin
			mem_cnt <= mem_cnt + 1'b1;
		end 
	end
	assign cpu_perf_cnt_3 = mem_cnt;// mem cnt

	reg [31:0] branch_cnt;
	always @(posedge clk) begin
		if (rst) begin
			branch_cnt <= 32'b0;
		end else if (state ==  `ID && opType == `Ibranch) begin
			branch_cnt <= branch_cnt + 1'b1;
		end
	end
	assign cpu_perf_cnt_4 = branch_cnt;// branch cnt

	// rst
	always @(posedge clk) begin
		if (rst) begin
			state <= `INIT;
			// Inst_Req_Valid = 1'b0;
			// Inst_Ready = 1'b1;
			// Read_data_Ready = 1'b1;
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
				if (IR) next_state = `EX;
				else next_state = `IF;
			end
			`EX: begin
				// case (opType)
				// 	`Ralu, `Rsft, `Rjmp, `Rmov, `Ical, `J: next_state = `WB;
				// 	`REGIMM, `Ibranch: next_state = `IF;
				// 	`ImemR: next_state = `LD;
				// 	`ImemW: next_state = `ST;
				// 	default: next_state = `IF;
				// endcase
				if (opType == `Ralu || opType == `Rsft || opType == `Rjmp || opType == `Rmov || opType == `Ical) begin
					next_state = `WB;
				end else if (opType == `J && opcode[0] == 1'b0) begin
					next_state = `IF;
				end else if (opType == `J && opcode[0] == 1'b1) begin
					next_state = `WB;
				end else if (opType == `REGIMM || opType == `Ibranch) begin
					next_state = `IF;
				end else if (opType == `ImemR) begin
					next_state = `LD;
				end else if (opType == `ImemW) begin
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
	assign Inst_Req_Valid = (state == `IF);
	assign Inst_Ready = (state == `INIT) || (state == `IW);
	assign Read_data_Ready = (state == `INIT) || (state == `RDW);
	assign MemWrite = (state == `ST);
	assign MemRead = (state == `LD);

	// valid & ready signal
	// always @(*) begin
	// 	case (state)
	// 		`INIT: begin
	// 			Inst_Req_Valid = 1'b0;
	// 			Inst_Ready = 1'b1;
	// 			Read_data_Ready = 1'b1;
	// 			MemWrite = 1'b0;
	// 			MemRead = 1'b0;
	// 		end
	// 		`IF: begin
	// 			Inst_Req_Valid = 1'b1;
	// 			Inst_Ready = 1'b0;
	// 			Read_data_Ready = 1'b0;
	// 			MemWrite = 1'b0;
	// 			MemRead = 1'b0;
	// 		end
	// 		`IW: begin
	// 			Inst_Req_Valid = 1'b0;
	// 			Inst_Ready = 1'b1;
	// 		end
	// 		`ID: begin
	// 			Inst_Req_Valid = 1'b0;
	// 			Inst_Ready = 1'b0;
	// 		end
	// 		`LD: begin
	// 			MemRead = 1'b1;
	// 		end
	// 		`RDW: begin
	// 			Read_data_Ready = 1'b1;
	// 			MemRead = 1'b0;
	// 		end
	// 		`ST: begin
	// 			MemWrite = 1'b1;
	// 			// MemRead = 1'b0;
	// 		end
	// 		default: begin
	// 			Inst_Req_Valid = 1'b0;
	// 			Inst_Ready = 1'b0;
	// 			Read_data_Ready = 1'b0;
	// 			MemWrite = 1'b0;
	// 			MemRead = 1'b0;
	// 		end
	// 	endcase
	// end


	// Instruction Decoding
	always @(posedge clk) begin
		if (Inst_Valid && Inst_Ready) IR <= Instruction;
	end

	wire [3:0] opType;// 存储指令类型

	wire [5:0] opcode = IR[31:26];
	wire [4:0] rs = IR[25:21];
	wire [4:0] rt = IR[20:16];
	wire [4:0] rd = IR[15:11];
	wire [4:0] REG = IR[20:16];
	wire [25:0] Instr_index = IR[25:0];
	wire [4:0] shamt = IR[10:6];
	wire [5:0] funct = IR[5:0];
	wire [15:0] imme = IR[15:0];// Instruction Cut

	assign opType = {4{(opcode == `RType) && (funct[5] == 1'b1)}} & `Ralu | {4{(opcode == `RType) && (funct[5:3] == 3'b000)}} & `Rsft |
					{4{(opcode == `RType) && ({funct[5:3], funct[1] }== 4'b0010)}} & `Rjmp | {4{(opcode == `RType) && ({funct[5:3], funct[1]} == 4'b0011)}} & `Rmov |
					{4{(opcode == `REGIMMType)}} & `REGIMM | {4{(opcode[5:1] == `JType)}} & `J | {4{(opcode[5:2] == `ITypeBran)}} & `Ibranch | 
					{4{(opcode[5:3] == `ITypeCal)}} & `Ical | {4{(opcode[5] == `ITypeMemR)}} & `ImemR | {4{(opcode[5:3] == `ITypeMemW)}} & `ImemW;// opType Decode 并行产生控制信号

	// RF control
	reg [31:0] Read_data_rf;// 用于ImemR指令的读数据，是对Read_data的处理结果

	assign RF_raddr1 = {5{opType == `Ralu}} & rs | {5{(opType == `Rsft) && (funct[5:2] == 4'b0001)}} & rs |
						{5{opType == `Rjmp}} & rs | {5{opType == `Rmov}} & rs | {5{opType == `REGIMM}} & rs |
						{5{opType == `Ibranch}} & rs | {5{opType == `Ical}} & rs | {5{opType == `ImemR}} & rs |
						{5{opType == `ImemW}} & rs;// RF_raddr1 Decode
	assign RF_raddr2 = {5{opType == `Ralu}} & rt | {5{opType == `Rsft}} & rt | {5{opType == `Rmov}} & rt |
						{5{opType == `Ibranch}} & rt | {5{opType == `ImemR}} & rt | {5{opType == `ImemW}} & rt;// RF_raddr2 Decode

	wire [31:0] aluResult;// alu运算结果
	wire [31:0] shiftResult;// shifter运算结果
	reg [31:0] PCNext;// PC+4
	reg [31:0] PCRt;// PC+8
	
	assign RF_wen = (state == `WB && opType == `Ralu) | (state == `WB && opType == `Rsft) | (state == `WB && opType == `Rmov && funct[1:0] == 2'b10 && RF_rdata2 == 0) | 
					(state == `WB && opType == `Rmov && funct[1:0] == 2'b11 && RF_rdata2 != 0) | (state == `WB && opType == `Rjmp && funct[0] == 1'b1) |
					(state == `WB && opType == `J && opcode[0] == 1'b1) | (state == `WB && opType == `Ical) | (state == `WB && opType == `ImemR);// RF_wen Generating
	assign RF_waddr = {5{opType == `Ralu}} & rd | {5{opType == `Rsft}} & rd | {5{opType == `Rmov}} & rd | {5{(opType == `Rjmp) && (funct[0] == 1'b1)}} & rd |
						{5{opType == `J && opcode[0] == 1'b1}} & 5'b11111 | {5{opType == `Ical}} & rt | {5{opType == `ImemR}} & rt;// RF_waddr Generating
	assign RF_wdata = {32{opType == `Ralu}} & aluResult | {32{opType == `Rsft}} & shiftResult | {32{opType == `Rmov}} & RF_rdata1 | 
						{32{opType == `J && opcode[0] == 1'b1}} & PCRt | {32{opType == `Ical && opcode[3:0] != 4'b1111}} & aluResult | 
						{32{opType == `Ical && opcode[3:0] == 4'b1111}} & {imme[15:0], 16'h0000} | 
						{32{opType == `Rjmp && funct[0] == 1'b1}} & PCRt | {32{opType == `ImemR}} & Read_data_rf;// RF_wdata Choose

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

	// Imme Sign Extend 用于I型指令
	wire [31:0] immeExtend;
	assign immeExtend = (opType == `Ical && opcode[2] == 1'b1) ? {16'h0000, imme[15:0]} : {{16{imme[15]}}, imme[15:0]};

	// shifter control
	wire [4:0] B_shamt = {5{opType == `Rsft && funct[5:2] == 4'b0000}} & shamt | {5{opType == `Rsft && funct[5:2] == 4'b0001}} & RF_rdata1;// 送入shifter的偏移量，根据不同指令来自于操作数或寄存器
	wire [1:0] Shiftop = {2{opType == `Rsft}} & funct[1:0];// Shiftop Generating
	// wire [31:0] shiftResult;                            

	shifter shifterImme(
		.A(RF_rdata2),//rt reg
		.B(B_shamt),
		.Shiftop(Shiftop),
		.Result(shiftResult)
	);// shifter module

	// Alu Control
	wire [2:0] aluop = {3{state == `IW}} & `ALUopADD | 
						 {3{state != `IW && opType == `Ralu && funct[3:2] == 2'b00}} & {funct[1], 2'b10} |
						 {3{state != `IW && opType == `Ralu && funct[3:2] == 2'b01}} & {funct[1], 1'b0, funct[0]} |
						 {3{state != `IW && opType == `Ralu && funct[3:2] == 2'b10}} & {~funct[0], 2'b11} | 
						 {3{state != `IW && opType == `REGIMM}} & `ALUopSLT | 
						 {3{state != `IW && opType == `Ibranch && opcode[1] == 1'b0}} & `ALUopSUB | 
						 {3{state != `IW && opType == `Ibranch && opcode[1] == 1'b1}} & `ALUopSUB | 
						 {3{state != `IW && opType == `Ical && opcode[2:1] == 2'b00}} & {opcode[1], 2'b10} |
						 {3{state != `IW && opType == `Ical && opcode[2] == 1'b1}} & {opcode[1], 1'b0, opcode[0]} |
						 {3{state != `IW && opType == `Ical && opcode[2:1] == 2'b01}} & {~opcode[0], 2'b11} |
						 {3{state != `IW && opType == `ImemR}} & `ALUopADD | {3{opType == `ImemW}} & `ALUopADD;// aluop Generating
	
	wire [31:0] aluNum1 = (state == `IW)? PC_reg : RF_rdata1;// alu操作数1

	wire [31:0] aluNum2 = {32{state == `IW}} & 32'h00000004 | 
						  {32{state != `IW && opType == `Ical}} & immeExtend |
						  {32{state != `IW && opType == `Ralu}} & RF_rdata2 | 
						  {32{state != `IW && opType == `Ibranch && opcode[1] == 1'b0}} & RF_rdata2 | 
						  {32{state != `IW && opType == `ImemR}} & immeExtend | 
						  {32{state != `IW && opType == `ImemW}} & immeExtend;// alusrc  操作数2根据指令类型来源于操作数或寄存器；由于是并行操作，需要与0比较的跳转分支指令此处自动赋0，无需额外写出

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

	// reg aluZeroReg;
	// always @(*) begin
	// 	if (state == `ID) begin
	// 		aluZeroReg = aluZero;
	// 	end
	// end

	// reg [31:0] aluResultReg;
	// always @(*) begin
	// 	if (state == `ID) begin
	// 		aluResultReg = aluResult;
	// 	end
	// end

	// PC Logic
	// wire [31:0] PCNext;
	wire [31:0] PCOffset;// PC的偏移量

	always @(posedge clk) begin
		if (state == `IW) begin
			PCNext <= aluResult;
			// PCRt = PC + 8;
		end
	end

	always @(posedge clk) begin
		if (state == `IF) begin
			PCRt <= PC + 8;
		end
	end
	// assign PCNext = PC + 4;
	// assign PCRt = (state == `IF)? PC + 8;
	
	wire [31:0] immeExShift;
	shifter shifterPC(
		.A(immeExtend),
		.B(5'b00010),
		.Shiftop(`ShiftopSLL),
		.Result(immeExShift)
	);// Sign Extend Shift(for PC)

	assign PCOffset = {32{state == `EX && opType == `REGIMM && REG[0] == 1'b0 && aluZero == 0}} & immeExShift | 
					 {32{state == `EX && opType == `REGIMM && REG[0] == 1'b1 && aluZero == 1}} & immeExShift |
					//  {32{opType == `J}} & {PC[31:28], Instr_index[25:0], 2'b00} | 
					 {32{state == `EX && opType == `Ibranch && opcode[1:0] == 2'b00 && aluZero == 1}} & immeExShift | 
					 {32{state == `EX && opType == `Ibranch && opcode[1:0] == 2'b01 && aluZero == 0}} & immeExShift | 
					 {32{state == `EX && opType == `Ibranch && opcode[1:0] == 2'b10 && aluZero == 1}} & immeExShift | 
					 {32{state == `EX && opType == `Ibranch && opcode[1:0] == 2'b11 && aluZero == 0}} & immeExShift;// PC偏移量生成

	reg [31:0] PC_reg;// PC寄存器，接收非阻塞赋值结果

	always @(posedge clk) begin
		if(rst) begin
		  	PC_reg <= 32'b0;// pc初始化
		end else begin
			PC_reg <= (opType == `Rjmp && state == `EX) ? RF_rdata1 : 
					  (opType == `J && state == `EX) ? {PC[31:28], Instr_index[25:0], 2'b00} : 
					  (opType == `Ibranch && state == `EX) ? PCNext + PCOffset :
					  (opType == `REGIMM && state == `EX) ? PCNext + PCOffset :
					  (opType != `Rjmp && opType != `J && opType != `Ibranch && state == `ID) ? PCNext + PCOffset :
					  PC;
		end
	end

	assign PC = PC_reg;

	// mem control
	// assign MemWrite = opcode[5] & opcode[3];
	// assign MemRead = opcode[5] & (~opcode[3]);
	
	assign Address = {32{opType == `ImemR}} & aluResult | (({32{opType == `ImemW}} & aluResult) & 32'hFFFFFFFC); 
	
	always @(posedge clk) begin
		// Read_data_rf = 32'b0;
	    if (state == `RDW && Read_data_Valid) begin	
			Read_data_rf <= {32{opType == `ImemR && opcode[2:0] == 3'b000 && aluResult[1:0] == 2'b00}} & {{24{Read_data[7]}}, (Read_data[7:0])} | // 掩码：&32'h000000FF
								{32{opType == `ImemR && opcode[2:0] == 3'b000 && aluResult[1:0] == 2'b01}} & {{24{Read_data[15]}}, (Read_data[15:8])} | 
								{32{opType == `ImemR && opcode[2:0] == 3'b000 && aluResult[1:0] == 2'b10}} & {{24{Read_data[23]}}, (Read_data[23:16])} | 
								{32{opType == `ImemR && opcode[2:0] == 3'b000 && aluResult[1:0] == 2'b11}} & {{24{Read_data[31]}}, (Read_data[31:24])} | 
								{32{opType == `ImemR && opcode[2:0] == 3'b001 && aluResult[1:0] == 2'b00}} & {{16{Read_data[15]}}, (Read_data[15:0])} | // lh
								{32{opType == `ImemR && opcode[2:0] == 3'b001 && aluResult[1:0] == 2'b10}} & {{16{Read_data[31]}}, (Read_data[31:16])} |
								{32{opType == `ImemR && opcode[2:0] == 3'b011}} & (Read_data & 32'hFFFFFFFF) | // lw
								{32{opType == `ImemR && opcode[2:0] == 3'b100 && aluResult[1:0] == 2'b00}} & {{24{1'b0}}, Read_data[7:0]} | // lbu
								{32{opType == `ImemR && opcode[2:0] == 3'b100 && aluResult[1:0] == 2'b01}} & {{24{1'b0}}, (Read_data[15:8])} |
								{32{opType == `ImemR && opcode[2:0] == 3'b100 && aluResult[1:0] == 2'b10}} & {{24{1'b0}}, (Read_data[23:16])} |
								{32{opType == `ImemR && opcode[2:0] == 3'b100 && aluResult[1:0] == 2'b11}} & {{24{1'b0}}, (Read_data[31:24])} |
								{32{opType == `ImemR && opcode[2:0] == 3'b101 && aluResult[1:0] == 2'b00}} & {{16{1'b0}}, (Read_data[15:0])} | // lhu
								{32{opType == `ImemR && opcode[2:0] == 3'b101 && aluResult[1:0] == 2'b10}} & {{16{1'b0}}, (Read_data[31:16])} |
								{32{opType == `ImemR && opcode[2:0] == 3'b010 && aluResult[1:0] == 2'b11}} & Read_data | // lwl
								{32{opType == `ImemR && opcode[2:0] == 3'b010 && aluResult[1:0] == 2'b10}} & {(Read_data[23:0]), RF_rdata2[7:0]} | 
								{32{opType == `ImemR && opcode[2:0] == 3'b010 && aluResult[1:0] == 2'b01}} & {(Read_data[15:0]), RF_rdata2[16:0]} | 
								{32{opType == `ImemR && opcode[2:0] == 3'b010 && aluResult[1:0] == 2'b00}} & {(Read_data[7:0]), RF_rdata2[23:0]} | 
								{32{opType == `ImemR && opcode[2:0] == 3'b110 && aluResult[1:0] == 2'b11}} & {RF_rdata2[31:8], (Read_data[31:24])} | // lwr
								{32{opType == `ImemR && opcode[2:0] == 3'b110 && aluResult[1:0] == 2'b10}} & {RF_rdata2[31:16], (Read_data[31:16])} | 
								{32{opType == `ImemR && opcode[2:0] == 3'b110 && aluResult[1:0] == 2'b01}} & {RF_rdata2[31:24], (Read_data[31:8])} | 
								{32{opType == `ImemR && opcode[2:0] == 3'b110 && aluResult[1:0] == 2'b00}} & Read_data;// 对read_data进行处理
		end
	end

	// always @(*) begin
	// 	if (state == `ST && Mem_Req_Ready) begin
			assign Write_strb = {4{opType == `ImemW && opcode[2:0] == 3'b000 && aluResult[1:0] == 2'b00}} & 4'b0001 | // sb
								{4{opType == `ImemW && opcode[2:0] == 3'b000 && aluResult[1:0] == 2'b01}} & 4'b0010 | 
								{4{opType == `ImemW && opcode[2:0] == 3'b000 && aluResult[1:0] == 2'b10}} & 4'b0100 | 
								{4{opType == `ImemW && opcode[2:0] == 3'b000 && aluResult[1:0] == 2'b11}} & 4'b1000 | 
								{4{opType == `ImemW && opcode[2:0] == 3'b001 && aluResult[1:0] == 2'b00}} & 4'b0011 | // sh
								{4{opType == `ImemW && opcode[2:0] == 3'b001 && aluResult[1:0] == 2'b10}} & 4'b1100 | 
								{4{opType == `ImemW && opcode[2:0] == 3'b011}} & 4'b1111 | // sw
								{4{opType == `ImemW && opcode[2:0] == 3'b010 && aluResult[1:0] == 2'b11}} & 4'b1111 | // swl
								{4{opType == `ImemW && opcode[2:0] == 3'b010 && aluResult[1:0] == 2'b10}} & 4'b0111 | 
								{4{opType == `ImemW && opcode[2:0] == 3'b010 && aluResult[1:0] == 2'b01}} & 4'b0011 | 
								{4{opType == `ImemW && opcode[2:0] == 3'b010 && aluResult[1:0] == 2'b00}} & 4'b0001 | 
								{4{opType == `ImemW && opcode[2:0] == 3'b110 && aluResult[1:0] == 2'b11}} & 4'b1000 | // swr
								{4{opType == `ImemW && opcode[2:0] == 3'b110 && aluResult[1:0] == 2'b10}} & 4'b1100 | 
								{4{opType == `ImemW && opcode[2:0] == 3'b110 && aluResult[1:0] == 2'b01}} & 4'b1110 | 
								{4{opType == `ImemW && opcode[2:0] == 3'b110 && aluResult[1:0] == 2'b00}} & 4'b1111;// Write_strb Generating
			
			assign Write_data = {32{opType == `ImemW && opcode[2:0] == 3'b000 && aluResult[1:0] == 2'b00}} & {24'h000000, RF_rdata2[7:0]} | // sb
								{32{opType == `ImemW && opcode[2:0] == 3'b000 && aluResult[1:0] == 2'b01}} & {16'h0000, RF_rdata2[7:0], 8'h00} | 
								{32{opType == `ImemW && opcode[2:0] == 3'b000 && aluResult[1:0] == 2'b10}} & {8'h00, RF_rdata2[7:0], 16'h0000} | 
								{32{opType == `ImemW && opcode[2:0] == 3'b000 && aluResult[1:0] == 2'b11}} & {RF_rdata2[7:0], 24'h000000} | 
								{32{opType == `ImemW && opcode[2:0] == 3'b001 && aluResult[1:0] == 2'b00}} & {16'h0000, RF_rdata2[15:0]} | // sh
								{32{opType == `ImemW && opcode[2:0] == 3'b001 && aluResult[1:0] == 2'b10}} & {RF_rdata2[15:0], 16'h0000} | 
								{32{opType == `ImemW && opcode[2:0] == 3'b011}} & RF_rdata2 | // sw
								{32{opType == `ImemW && opcode[2:0] == 3'b010 && aluResult[1:0] == 2'b00}} & {24'h000000, RF_rdata2[31:24]} | // swl
								{32{opType == `ImemW && opcode[2:0] == 3'b010 && aluResult[1:0] == 2'b01}} & {16'h0000, RF_rdata2[31:16]} | 
								{32{opType == `ImemW && opcode[2:0] == 3'b010 && aluResult[1:0] == 2'b10}} & {8'h00, RF_rdata2[31:8]} | 
								{32{opType == `ImemW && opcode[2:0] == 3'b010 && aluResult[1:0] == 2'b11}} & RF_rdata2 | 
								{32{opType == `ImemW && opcode[2:0] == 3'b110 && aluResult[1:0] == 2'b11}} & {RF_rdata2[7:0], 24'h000000} | // swr
								{32{opType == `ImemW && opcode[2:0] == 3'b110 && aluResult[1:0] == 2'b10}} & {RF_rdata2[15:0], 16'h0000} | 
								{32{opType == `ImemW && opcode[2:0] == 3'b110 && aluResult[1:0] == 2'b01}} & {RF_rdata2[23:0], 8'h00} | 
								{32{opType == `ImemW && opcode[2:0] == 3'b110 && aluResult[1:0] == 2'b00}} & RF_rdata2;// Write_data Generating
	// 	end
	// end

endmodule
