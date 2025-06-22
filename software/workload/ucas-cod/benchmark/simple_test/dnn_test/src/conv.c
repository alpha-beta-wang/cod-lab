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

void convolution()
{
	short *in = (short *)addr.rd_addr;
	short *weight = (short *)addr.weight_addr;
	short *out = (short *)addr.wr_addr;

	unsigned output_offset = 0;
	unsigned input_offset = 0;

	unsigned input_fm_w = rd_size.d3;
	unsigned input_fm_h = rd_size.d2;

	unsigned pad = KERN_ATTR_CONV_PAD;
	unsigned pad_len = pad << 1;

	unsigned conv_out_w = rd_size.d3 - weight_size.d3 + pad_len;
	unsigned conv_out_h = rd_size.d2 - weight_size.d2 + pad_len;

	unsigned stride = KERN_ATTR_CONV_STRIDE;

	conv_out_w = div(conv_out_w, stride);
	conv_out_h = div(conv_out_h, stride);

	conv_out_w++;
	conv_out_h++;

	conv_size.d0 = wr_size.d0;
	conv_size.d1 = wr_size.d1;
	conv_size.d2 = conv_out_h;
	conv_size.d3 = conv_out_w;

	//TODO: Please add your implementation here
	// 卷积计算
	for (unsigned no = 0; no < conv_size.d1; no++) { // 输出通道
    	for (unsigned ni = 0; ni < conv_size.d0; ni++) { // 输入通道
			for (unsigned h = 0; h < conv_size.d2; h++) { // 输出高度
				for (unsigned w = 0; w < conv_size.d3; w++) { // 输出宽度
					int sum = 0;
					if(ni == 0)
						sum += weight[no * (weight_size.d2 * weight_size.d3)];
					for (unsigned kh = 0; kh < weight_size.d2; kh++) { // 卷积核高度
						for (unsigned kw = 0; kw < weight_size.d3; kw++) { // 卷积核宽度
							// 计算输入坐标（考虑填充和步长）
							int iw = w * stride + kw - pad;
							int ih = h * stride + kh - pad;
							if (ih >= 0 && ih < input_fm_h && iw >= 0 && iw < input_fm_w) {
								short input_val = in[input_offset + ni * (input_fm_w * input_fm_h) + ih * input_fm_w + iw];
								short weight_val = weight[no * (weight_size.d1 * weight_size.d2 * weight_size.d3) 
									+ ni * (weight_size.d2 * weight_size.d3) + kh * weight_size.d3 + kw];
								sum += mul(input_val, weight_val); // 乘加运算
							}
						}
					}
					out[output_offset++] = sum >> FRAC_BIT; // 右移保留固定小数位
				}
			}
		}
	}
}

void pooling()
{
	short *out = (short *)addr.wr_addr;

	unsigned output_offset = 0;
	unsigned input_offset = 0;

	unsigned input_fm_w = conv_size.d3;
	unsigned input_fm_h = conv_size.d2;

	unsigned pad = KERN_ATTR_POOL_PAD;
	unsigned pad_len = pad << 1;

	unsigned pad_w_test = conv_size.d3 - KERN_ATTR_POOL_KERN_SIZE;
	unsigned pad_h_test = conv_size.d2 - KERN_ATTR_POOL_KERN_SIZE;

	unsigned pool_out_w = pad_w_test + pad_len;
	unsigned pool_out_h = pad_h_test + pad_len;

	unsigned stride = KERN_ATTR_POOL_STRIDE;

	unsigned pad_w_test_remain = pad_w_test - mul(div(pad_w_test, stride), stride);
	unsigned pad_h_test_remain = pad_h_test - mul(div(pad_h_test, stride), stride);

	pool_out_w = div(pool_out_w, stride);
	pool_out_h = div(pool_out_h, stride);
	pool_out_w++;
	pool_out_h++;

	if ((!pad) && (pad_w_test_remain || pad_h_test_remain))
	{
		pool_out_w++;
		pool_out_h++;
	}

	//TODO: Please add your implementation here

	unsigned pool_kernel_size = KERN_ATTR_POOL_KERN_SIZE;
	
	// 池化计算
    for (unsigned c = 0; c < conv_size.d1; c++) { // 通道数
        for (unsigned h = 0; h < pool_out_h; h++) { // 输出高度
            for (unsigned w = 0; w < pool_out_w; w++) { // 输出宽度
                short max_val = -32768; // 初始化为最小值
                for (unsigned kh = 0; kh < pool_kernel_size; kh++) { // 池化核高度
                    for (unsigned kw = 0; kw < pool_kernel_size; kw++) { // 池化核宽度
                        int ih = h * stride + kh - pad;
                        int iw = w * stride + kw - pad;
                        if (ih >= 0 && ih < input_fm_h && iw >= 0 && iw < input_fm_w) {
                            short val = out[input_offset + ih * input_fm_w + iw];
                            if (val > max_val) max_val = val; // 最大池化
                        }
                    }
                }
                out[output_offset++] = max_val;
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
	// Result res;
	// res.msec = 0;

	// bench_prepare(&res);

	int result = comparing();
	printf("benchmark finished\n");

	if (result == 0) {
		hit_good_trap();
	} else {
		nemu_assert(0);
	}

	// bench_done(&res);

	// printf("total cycle %d\n",res.msec);

	return 0;
}
