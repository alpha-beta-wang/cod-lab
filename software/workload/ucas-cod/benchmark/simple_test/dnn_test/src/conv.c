#include "printf.h"
#include "trap.h"
#include "mul.h"
#include "div.h"
#include <stdlib.h>

#define FRAC_BIT 10          // 定义分数位的长度为10位，用于定点数精度设置

#define RD_ADDR 135106448    // 定义读取地址为135106448
#define RD_SIZE_D0 1         // 定义读取数据的个数为1
#define RD_SIZE_D1 1         // 定义读取数据的通道数为1
#define RD_SIZE_D2 28        // 定义读取数据的第2维尺寸为28
#define RD_SIZE_D3 28        // 定义读取数据的第3维尺寸为28

#define WEIGHT_ADDR 134217728 // 定义权重矩阵（卷积核）的地址为134217728
#define WEIGHT_SIZE_D0 20     // 定义权重矩阵的个数为20
#define WEIGHT_SIZE_D1 1      // 定义权重矩阵的通道数为1
#define WEIGHT_SIZE_D2 5      // 定义权重矩阵的第2维尺寸为5
#define WEIGHT_SIZE_D3 5      // 定义权重矩阵的第3维尺寸为5

#define WR_ADDR 135108240    // 定义输出数据为135108240
#define WR_SIZE_D0 1         // 定义写入数据的个数为1
#define WR_SIZE_D1 20        // 定义写入数据的通道数为20
#define WR_SIZE_D2 12        // 定义写入数据的第2维尺寸为12
#define WR_SIZE_D3 12        // 定义写入数据的第3维尺寸为12

#define KERN_ATTR_CONV_PAD 0 // 定义卷积操作的填充值为0
#define KERN_ATTR_CONV_STRIDE 1 // 定义卷积操作的步长为1
#define KERN_ATTR_POOL_PAD 0   // 定义池化操作的填充值为0
#define KERN_ATTR_POOL_KERN_SIZE 2 // 定义池化操作的池化核大小为2
#define KERN_ATTR_POOL_STRIDE 2    // 定义池化操作的步长为2


//MMIO register address of DNN accelerator
#define GPIO_START_ADDR    0x60030000
#define GPIO_DONE_ADDR     0x60030008

struct size_vec4
{
	unsigned d0;
	unsigned d1;
	unsigned d2;
	unsigned d3;
};

struct mem_addr
{
	unsigned rd_addr;
	unsigned weight_addr;
	unsigned wr_addr;
};

int mul(short a, short b)
{
#ifndef USE_MUL
	int ans = mul_ll(a, b);
#else
	int ans = a * b;
#endif
	return ans;
}

struct mem_addr addr = {RD_ADDR, WEIGHT_ADDR, WR_ADDR};
struct size_vec4 rd_size = {RD_SIZE_D0, RD_SIZE_D1, RD_SIZE_D2, RD_SIZE_D3};
struct size_vec4 wr_size = {WR_SIZE_D0, WR_SIZE_D1, WR_SIZE_D2, WR_SIZE_D3};
struct size_vec4 weight_size = {WEIGHT_SIZE_D0, WEIGHT_SIZE_D1, WEIGHT_SIZE_D2, WEIGHT_SIZE_D3};

struct size_vec4 conv_size;

extern char _binary_data_result_bin_start[];
extern char _binary_data_result_bin_size[];

// 卷积输出通道每个值的产生来自于该组卷积核在每个通道在对应位置对输入特征加权求和，再对每个通道求和
void convolution()
{
	short *in = (short *)addr.rd_addr;         // 将读取地址转换为指向短整型的指针，指向输入数据
	short *weight = (short *)addr.weight_addr;   // 将权重地址转换为指向短整型的指针，指向卷积核权重
	short *out = (short *)addr.wr_addr;         // 将写入地址转换为指向短整型的指针，指向输出数据

	unsigned output_offset = 0;                   // 定义输出数据的偏移量，初始值为0
	unsigned input_offset = 0;                    // 定义输入数据的偏移量，初始值为0

	unsigned input_fm_w = rd_size.d3;           // 定义输入特征图的宽度
	unsigned input_fm_h = rd_size.d2;           // 定义输入特征图的高度

	unsigned pad = KERN_ATTR_CONV_PAD;            // 定义卷积操作的填充值
	unsigned pad_len = pad << 1;                  // 计算填充的总长度（左右各pad个像素）

	unsigned conv_out_w = rd_size.d3 - weight_size.d3 + pad_len; // 计算卷积操作后的输出宽度
	unsigned conv_out_h = rd_size.d2 - weight_size.d2 + pad_len; // 计算卷积操作后的输出高度

	unsigned stride = KERN_ATTR_CONV_STRIDE;      // 定义卷积操作的步长

	conv_out_w = div(conv_out_w, stride);       // 根据步长计算最终的输出宽度
	conv_out_h = div(conv_out_h, stride);       // 根据步长计算最终的输出高度

	conv_out_w++;                               // 输出宽度加1，考虑步长的整除情况
	conv_out_h++;                               // 输出高度加1，考虑步长的整除情况

	conv_size.d0 = wr_size.d0;                  // 设置卷积结果的第0维尺寸（可能为批量大小）
	conv_size.d1 = wr_size.d1;                  // 设置卷积结果的第1维尺寸（可能为输出通道数）
	conv_size.d2 = conv_out_h;                  // 设置卷积结果的第2维尺寸（输出高度）
	conv_size.d3 = conv_out_w;                  // 设置卷积结果的第3维尺寸（输出宽度）


	//TODO: Please add your implementation here
	typedef short IN_TYPE[rd_size.d1][rd_size.d2][rd_size.d3];
    	IN_TYPE *IN = (IN_TYPE *) (in + input_offset);
	typedef short WEIGHT_TYPE[weight_size.d0][weight_size.d1][mul(weight_size.d2, weight_size.d3) + 1]; 
    	WEIGHT_TYPE *WEIGHT = (WEIGHT_TYPE *) weight;
    	typedef short OUT_TYPE[conv_size.d1][conv_size.d2][conv_size.d3];
    	OUT_TYPE *OUT = (OUT_TYPE *) (out + output_offset);

	for(int no = 0; no < wr_size.d1; no++)
	{
		for (int ni = 0; ni < rd_size.d1; ni++)
		{
			for(int y = 0; y < conv_size.d2; y++)
			{
				int ybase = mul(y, stride) - pad;
				for(int x = 0; x < conv_size.d3; x++)
				{
					int xbase = mul(x, stride) - pad;
					if(ni == 0)
					{ 
                        			(*OUT)[no][y][x] = (*WEIGHT)[no][0][0];
					}	
					int conv_res = 0;
                    			for (int ky = 0; ky < weight_size.d2; ky++) 
					{
                        			int yoffset = mul(ky, weight_size.d3);
                        			int ih = ky + ybase;
                        			for (int kx = 0; kx < weight_size.d3; kx++) 
						{
                            				int iw = kx + xbase;
                            				if (iw >= 0 && iw < input_fm_w && ih >= 0 && ih < input_fm_h) 
							{
                                				conv_res += mul((*IN)[ni][ih][iw], (*WEIGHT)[no][ni][yoffset + kx + 1]);
                            				}
                        			}
					}
                    			(*OUT)[no][y][x] += conv_res >> FRAC_BIT;
				}
			}
		}
	}

}

short MAX(short a, short b) {
    return a > b ? a : b;
}

void pooling()
{
	short *out = (short *)addr.wr_addr;        // 将写入地址转换为指向短整型的指针，指向输出数据

	unsigned output_offset = 0;                  // 定义输出数据的偏移量，初始值为0
	unsigned input_offset = 0;                   // 定义输入数据的偏移量，初始值为0

	unsigned input_fm_w = conv_size.d3;          // 定义输入特征图的宽度
	unsigned input_fm_h = conv_size.d2;          // 定义输入特征图的高度

	unsigned pad = KERN_ATTR_POOL_PAD;           // 定义池化操作的填充值
	unsigned pad_len = pad << 1;                 // 计算填充的总长度（左右各pad个像素）

	unsigned pad_w_test = conv_size.d3 - KERN_ATTR_POOL_KERN_SIZE; // 计算在宽度方向上减去池化核大小后的值
	unsigned pad_h_test = conv_size.d2 - KERN_ATTR_POOL_KERN_SIZE; // 计算在高度方向上减去池化核大小后的值

	unsigned pool_out_w = pad_w_test + pad_len;  // 计算池化操作后的输出宽度
	unsigned pool_out_h = pad_h_test + pad_len;  // 计算池化操作后的输出高度

	unsigned stride = KERN_ATTR_POOL_STRIDE;     // 定义池化操作的步长

	unsigned pad_w_test_remain = pad_w_test - mul(div(pad_w_test, stride), stride); // 计算宽度方向上剩余的不能被步长整除的部分
	unsigned pad_h_test_remain = pad_h_test - mul(div(pad_h_test, stride), stride); // 计算高度方向上剩余的不能被步长整除的部分

	pool_out_w = div(pool_out_w, stride);        // 根据步长计算最终的输出宽度（整数除法）
	pool_out_h = div(pool_out_h, stride);        // 根据步长计算最终的输出高度（整数除法）
	pool_out_w++;                              // 输出宽度加1，考虑步长的整除情况
	pool_out_h++;                              // 输出高度加1，考虑步长的整除情况

	if ((!pad) && (pad_w_test_remain || pad_h_test_remain)) // 如果没有填充且存在剩余部分不能被步长整除
	{
		pool_out_w++;                            // 输出宽度再加1
		pool_out_h++;                            // 输出高度再加1
	}


	//TODO: Please add your implementation here
	short *in = (short *)addr.wr_addr;

    	typedef short IN_TYPE[conv_size.d1][conv_size.d2][conv_size.d3];
    	IN_TYPE *IN = (IN_TYPE *) (in + input_offset);
    	typedef short OUT_TYPE[wr_size.d1][pool_out_h][pool_out_w];
    	OUT_TYPE *OUT = (OUT_TYPE *) (out + output_offset);

    	for (int no = 0; no < wr_size.d1; no++) 
	{
        	for (int y = 0; y < pool_out_h; y++) 
		{
            		int ybase = mul(y, stride) - pad;
            		for (int x = 0; x < pool_out_w; x++) 
			{
                		int xbase = mul(x, stride) - pad;
                		short max = 0x8000;
                		for (int ky =0 ; ky < KERN_ATTR_POOL_KERN_SIZE; ky++) 
				{
                    			int ih = ky + ybase;
                    			for (int kx = 0; kx < KERN_ATTR_POOL_KERN_SIZE; kx++) 
					{
                        			int iw = kx + xbase;
                        			if (iw >= 0 && iw < input_fm_w && ih >= 0 && ih < input_fm_h) 
						{
                            				max = MAX(max, (*IN)[no][ih][iw]);
                        			}
                    			}
                		}
                		(*OUT)[no][y][x] = max;
            		}
        	}
    	}
}

#ifdef USE_HW_ACCEL
void launch_hw_accel()
{
	volatile int* gpio_start = (void*)(GPIO_START_ADDR);
	volatile int* gpio_done = (void*)(GPIO_DONE_ADDR);

	//TODO: Please add your implementation here
	gpio_start[0] = 1; // 启动加速器
	if (gpio_done[0] == 1)
		gpio_start[0] = 0; // 停止加速器
	
}
#endif

int comparing()
{
	char *out = (char *)addr.wr_addr;
	char *result = (char *)_binary_data_result_bin_start;

#ifdef USE_HW_ACCEL
	int count = (int)_binary_data_result_bin_size + 
		    (16 - WR_SIZE_D3) * 2 * WR_SIZE_D2 * WR_SIZE_D1;
#else
	int count = (int)_binary_data_result_bin_size;
#endif

	for (int i = 0, j = 0; i < count; i++)
	{
#ifdef USE_HW_ACCEL
		int alignment = i & 0x0000001f;
		if (alignment >= (WR_SIZE_D3 << 1))
			continue;
#endif
		if (*(out + i) != *(result + j))
		{
			printf("Failed! at address %x and %x with data %x and %x\n", out + i, result + j, *(out + i), *(result + j));
			return 1;
		}
		j++;
	}

	printf("Passed!\n");
	return 0;
}

int main()
{

#ifdef USE_HW_ACCEL
	printf("Launching task...\n");
	launch_hw_accel();
#else
	printf("starting convolution\n");
	convolution();
	printf("starting pooling\n");
	pooling();
#endif

	int result = comparing();
	printf("benchmark finished\n");

	if (result == 0) {
		hit_good_trap();
	} else {
		nemu_assert(0);
	}

	return 0;
}
