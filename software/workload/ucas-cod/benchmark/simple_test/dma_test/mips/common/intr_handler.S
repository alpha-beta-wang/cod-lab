.data
last_tail_ptr:
        .word 0

.globl intr_handler
	.align  2
	.type intr_handler, @function
	.section .exception

intr_handler:
	# 清除DMA中断标志
	li      $k0, 0x60020000 # DMA控制寄存器基地址
	lw      $k1, 0x14($k0) # 读取ctrl_Stat状态寄存器
	li      $k0, 0x7FFFFFFF # 中断标志位掩码（清除第31位）
	and     $k1, $k1, $k0
	li      $k0, 0x60020000
	sw      $k1, 0x14($k0)

	# 检查尾指针是否变化
	li      $k0, 0x60020000
	lw      $k0, 0x08($k0) # 读取当前tail_ptr
	la      $k1, last_tail_ptr
	lw      $k1, 0($k1) # 加载上次保存的尾指针
	beq     $k0, $k1, L1
	nop

	# 更新缓冲区状态计数
	la      $k0, dma_buf_stat
	lw      $k1, 0($k0) # 读取当前状态值
	addi    $k1, $k1, -1
	sw      $k1, 0($k0)

	# 保存当前尾指针
	li      $k0, 0x60020000
	lw      $k1, 0x08($k0) # 读取最新tail_ptr
	la      $k0, last_tail_ptr
	sw      $k1, 0($k0)  # 更新last_tail_ptr

L1:
	eret