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

// TODO: Please add your custom CPU code here

	localparam  INIT = 9'b000000001,
				IF	 = 9'b000000010,
				IW	 = 9'b000000100,
				ID	 = 9'b000001000,
				EX	 = 9'b000010000,
				LD 	 = 9'b000100000,
				ST	 = 9'b001000000,
				WB	 = 9'b010000000,
				RDW	 = 9'b100000000;

	reg	[8:0] current_state;
	reg [8:0] next_state;

	reg [31:0] PC_reg;
	assign PC = PC_reg;

	wire			RF_wen;
	wire [4:0]		RF_waddr;
	wire [31:0]		RF_wdata;

	wire [6:0]	func7;
	wire [4:0]	rs2;
	wire [4:0]	rs1;
	wire [4:0]	func3;
	wire [4:0]	rd;
	wire [6:0]	opcode;

	reg [31:0] Instruction_reg;

	always @ (posedge clk)
	begin
		if(rst)
			Instruction_reg <= 32'b0;
		else if((current_state == IW) && (Inst_Valid))
			Instruction_reg <= Instruction;
		else
			Instruction_reg <= Instruction_reg;
	end
	
	assign func7  = Instruction_reg[31:25];
	assign rs2 	  = Instruction_reg[24:20];
	assign rs1 	  = Instruction_reg[19:15];
	assign func3  = Instruction_reg[14:12];
	assign rd 	  = Instruction_reg[11:7];
	assign opcode = Instruction_reg[6:0];

	wire [31:0]		imm_i;
	wire [31:0]		imm_s;
	wire [31:0]		imm_b;
	wire [31:0]		imm_u;
	wire [31:0]		imm_j;

	assign imm_i = {{21{Instruction_reg[31]}}, Instruction_reg[30:25], Instruction_reg[24:21], Instruction_reg[20]};
	assign imm_s = {{21{Instruction_reg[31]}}, Instruction_reg[30:25], Instruction_reg[11:8], Instruction_reg[7]};
	assign imm_b = {{20{Instruction_reg[31]}}, Instruction_reg[7], Instruction_reg[30:25], Instruction_reg[11:8], 1'b0};
	assign imm_u = {Instruction_reg[31:12], 12'b0};
	assign imm_j = {{12{Instruction_reg[31]}}, Instruction_reg[19:12], Instruction_reg[20], Instruction_reg[30:25], Instruction_reg[24:21], 1'b0};

	wire [31:0]		rs1_val;
	wire [31:0]		rs2_val;


	// Phase 1: Time Logic
	always @ (posedge clk)
	begin
		if (rst)
			current_state <= INIT;
		else
			current_state <= next_state;
	end


	// Phase 2: combination logic of next_state
	always @ (*)
	begin
		case(current_state)
			INIT: 	next_state = (rst) ? INIT : IF;

			IF:		next_state = (Inst_Req_Ready) ? IW : IF;

			IW: 	next_state = (Inst_Valid) ? ID : IW;
			
			ID: 	next_state = EX;

			EX: begin
				if(opcode == 7'b0000011)		// Load
					next_state = LD;
				else if(opcode == 7'b0100011)	// Store
					next_state = ST;
				else if(opcode == 7'b1100011)	// B-Type
					next_state = IF;
				else							// alu, shift, jal
					next_state = WB;
			end

			LD: 	next_state = (Mem_Req_Ready) ? RDW : LD;

			ST: 	next_state = (Mem_Req_Ready) ? IF : ST;

			WB: 	next_state = IF;

			RDW: 	next_state = (Read_data_Valid) ? WB : RDW;

			default:next_state = INIT;

		endcase
	end


	// Phase 3: Output logic

	assign Inst_Req_Valid = (current_state == IF);
	assign Inst_Ready = (current_state == IW) || (current_state == INIT); 
	assign MemRead = (current_state == LD);
	assign MemWrite = (current_state == ST);
	assign Read_data_Ready = (current_state == RDW) || (current_state == INIT);

	// ALU module

	wire [2:0]		ALUop;
	wire			Overflow;
	wire			CarryOut;
	wire			Zero;
	wire [31:0]		AluResult;

	assign ALUop = 
			(opcode == 7'b1100011)				 ? {~func3[1], 2'b11} :		// blt(u), bge(u)
			(func3[2:1] == 2'b11) 				 ? ~func3 :					// and, or
			(func3 == 3'b0 && opcode == 7'b0010011) 	? 3'b010 :			// addi
			(func3 == 3'b0) 					 ? {func7[5], 2'b10} :		// add, sub
			(func3 == 3'b100 || func3 == 3'b011) ? func3 :					// sltu, xor
												   3'b111;					// slt

	alu alu_inst(
		.A(rs1_val),
		.B( (opcode[5]) ? rs2_val : imm_i ),
		.ALUop(ALUop),
		.Overflow(Overflow),
		.CarryOut(CarryOut),
		.Zero(Zero),
		.Result(AluResult)
	);


	// shifter module:

	wire [1:0]		Shiftop;
	wire [31:0]		ShiftResult;

	assign Shiftop = {func3[2],func7[5]};

	shifter shifter_inst(
		.A(rs1_val),
		.B( (opcode[5] == 0) ? rs2 : rs2_val[4:0] ),
		.Shiftop(Shiftop),
		.Result(ShiftResult)
	);


	// j module:

	wire [31:0]		target = (opcode == 7'b1101111) ?
						(PC_reg + imm_j) :				// jal
						(imm_i + rs1_val) & (~32'b1);	// jalr


	// b module:

	wire 			is_b_cond = (opcode == 7'b1100011);
	wire 			b_cond = (func3 == 3'b000) ? (rs1_val == rs2_val) :			// beq
							 (func3 == 3'b001) ? (rs1_val != rs2_val) :			// bne
							 (func3[0] == 1'b0) ? AluResult[0] : ~AluResult[0];	// blt(u), bge(u)

	// memory control module:

	wire [31:0]	MemAddr = (opcode == 7'b0000011) ? (rs1_val + imm_i) : (rs1_val + imm_s);
	wire [1:0]	Byte 	= MemAddr[1:0];
	assign 		Address = (MemRead || MemWrite) ? {MemAddr[31:2], 2'b00} : 0;

	assign Write_strb = (!MemWrite) ? 0 :
				(func3 == 3'b000) ? (4'b0001 << Byte) :						// sb
				(func3 == 3'b001) ? (Byte[1] == 0 ? 4'b0011 : 4'b1100) :	// sh
				(func3 == 3'b010) ? 4'b1111 :	0;							// sw
	assign Write_data = (!MemWrite) ? 0 :
				(func3 == 3'b000) ? {4{rs2_val[7:0]}} :					// sb
				(func3 == 3'b001) ? {2{rs2_val[15:0]}} :				// sh
				(func3 == 3'b010) ? rs2_val :	0;						// sw

	wire [31:0] load_result;
	assign load_result =
				(func3[1:0] == 2'b00) ? (
						(Byte == 2'b00) ? {{24{~func3[2] & Read_data[7]}}, Read_data[7:0]} :
						(Byte == 2'b01) ? {{24{~func3[2] & Read_data[15]}}, Read_data[15:8]} :
						(Byte == 2'b10) ? {{24{~func3[2] & Read_data[23]}}, Read_data[23:16]} :
										  {{24{~func3[2] & Read_data[31]}}, Read_data[31:24]}
					) :						// lb, lbu
				(func3[1:0] == 2'b01) ? (
						(Byte[1] == 0) ? {{16{~func3[2] & Read_data[15]}}, Read_data[15:0]}
									   : {{16{~func3[2] & Read_data[31]}}, Read_data[31:16]}
					) :		// lh, lhu
				(func3[2:0] == 3'b010) ? Read_data : 0;			// lw
	

	assign RF_waddr = rd; 					// ALU, Shift, jal

	reg [31:0] RF_wdata_reg;
	always @ (posedge clk) begin
		if(opcode == 7'b0000011) begin
			RF_wdata_reg <= load_result;
		end else if(opcode == 7'b1101111 || opcode == 7'b1100111) begin
			RF_wdata_reg <= PC_reg + 4;				// jal, jalr
		end else if(opcode == 7'b0110111) begin
			RF_wdata_reg <= imm_u;					// lui
		end else if(opcode == 7'b0010111) begin
			RF_wdata_reg <= imm_u + PC_reg;			// auipc
		end else if(opcode == 7'b0110011 && func7 == 7'b0000001) begin
			RF_wdata_reg <= rs1_val * rs2_val;		// mul
		end else if(func3[1:0] == 2'b01 && opcode[4:0] == 5'b10011) begin
			RF_wdata_reg <= ShiftResult;			// 移位指令
		end else begin
			RF_wdata_reg <= AluResult;				// 默认ALU结果
		end
	end
	assign RF_wdata = RF_wdata_reg;																			

	assign RF_wen = (current_state != WB) ? 0 : (
				(opcode == 7'b1101111) || (opcode == 7'b1100111) ||		// jal, jalr
				(opcode == 7'b0000011) ||								// L-type
				(opcode[4:0] == 5'b10011) ||  							// ALU、Shifter、mul
				(opcode[4:0] == 5'b10111) 								// U-Type
			); 

	always @(posedge clk) begin
		if(rst) begin
			PC_reg <= 32'b0;
		end else begin
			case(current_state)
				EX: PC_reg <= (opcode == 7'b1101111 || opcode == 7'b1100111) ? target :
							(is_b_cond && b_cond) ? (PC_reg + imm_b) :
							(opcode == 7'b0010111) ? (PC_reg + imm_u) :
							(PC_reg + 4);
				ID: PC_reg <= (Instruction_reg == 0) ? (PC_reg + 4) : PC_reg;
				default: ;  // 综合工具会自动优化为保持
			endcase
		end
	end

	reg_file reg_file_inst(
		.clk(clk),
		.waddr(RF_waddr),
		.raddr1(rs1),
		.raddr2(rs2),
		.wen(RF_wen),
		.wdata(RF_wdata),
		.rdata1(rs1_val),
		.rdata2(rs2_val)
	);

	assign inst_retire = {RF_wen, RF_waddr, RF_wdata, PC} ;


	reg [31:0] cycle_cnt;
	always @ (posedge clk)
	begin
		if (rst)
			cycle_cnt <= 32'b0;
		else
			cycle_cnt <= cycle_cnt + 1;
	end

	assign cpu_perf_cnt_0 = cycle_cnt;

endmodule
