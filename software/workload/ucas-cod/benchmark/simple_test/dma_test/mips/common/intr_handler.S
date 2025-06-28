.data
last_tail_ptr:
        .word 0

.globl intr_handler
	.align  2
	.type intr_handler, @function
	.section .exception

intr_handler:
	# TODO: Please add your own interrupt handler for DMA engine 
    la 	$k0, 0x60020000		# 加载DMA控制寄存器基地址 (0x60020000)
	lw 	$k1, 0x14($k0) 		# 读取ctrl_Stat寄存器（状态寄存器）
	li 	$k0, 0x7fffffff		# 准备掩码 (0x7FFFFFFF)
	and 	$k1, $k1, $k0		# 清除状态寄存器的第31位（中断标志位）
	la 	$k0, 0x60020000		# 重新加载DMA基地址
	sw 	$k1, 0x14($k0) 		# 写回修改后的状态寄存器
 # 根据tail_ptr、last_tail_ptr和dma_size标记子缓冲区
  # 计算tail_ptr之间的子结果数量
	la 	$k0, 0x60020000
	lw 	$k0, 0x08($k0) 		# 读取当前tail_ptr（DMA尾指针）
	la 	$k1, last_tail_ptr
	lw 	$k1, 0($k1) 		# 加载上次保存的尾指针
        beq	$k0, $k1, L1	        # 如果尾指针未变化，跳转到L1
        nop
  # dma_buf_stat -= 子缓冲区数量
	la 	$k0, dma_buf_stat 
	lw 	$k1, 0($k0) 		# 读取dma_buf_stat（缓冲区状态值）
	addi 	$k1, $k1, -1 		# 状态值减1
	sw 	$k1, 0($k0) 		# 写回更新后的状态值
  # 存储当前cur_tail_ptr到last_tail_ptr供下次使用	
    la 	$k0, last_tail_ptr 	# 加载last_tail_ptr地址
	la 	$k1, 0x60020000
	lw 	$k1, 0x08($k1) 		# 重新读取当前tail_ptr
	sw 	$k1, 0($k0) 		# 更新last_tail_ptr为当前值
 # Return 
L1:  
	eret