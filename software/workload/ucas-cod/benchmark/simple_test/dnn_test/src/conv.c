#include "printf.h"
#include "trap.h"
#include "mul.h"
#include "div.h"
#include "perf_cnt.h"

#define FRAC_BIT 10
#define SHORT_MIN 0x8000

#define RD_ADDR 135106448
#define RD_SIZE_D0 1
#define RD_SIZE_D1 1
#define RD_SIZE_D2 28
#define RD_SIZE_D3 28

#define WEIGHT_ADDR 134217728
#define WEIGHT_SIZE_D0 20
#define WEIGHT_SIZE_D1 1
#define WEIGHT_SIZE_D2 5
#define WEIGHT_SIZE_D3 5

#define WR_ADDR 135108240
#define WR_SIZE_D0 1
#define WR_SIZE_D1 20
#define WR_SIZE_D2 12
#define WR_SIZE_D3 12

#define KERN_ATTR_CONV_PAD 0
#define KERN_ATTR_CONV_STRIDE 1
#define KERN_ATTR_POOL_PAD 0
#define KERN_ATTR_POOL_KERN_SIZE 2
#define KERN_ATTR_POOL_STRIDE 2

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

short *get_out(short *out,int no,int h,int w){
	return (out + no*conv_size.d2*conv_size.d3 + h*conv_size.d3 + w);
}

short *get_in(short *in,int ni,int h,int w){
	return (in + ni*rd_size.d2*rd_size.d3 + h*rd_size.d3 + w);
}

short *get_weight(short *weight,int no,int ni,int x){
	return (weight + no*weight_size.d1*(weight_size.d2*weight_size.d3+1)+ni*(weight_size.d2*weight_size.d3+1)+x);
}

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

	for(int no=0;no<weight_size.d0;no++)
		for(int ni=0;ni<rd_size.d1;ni++)
			for(int h=0;h<conv_size.d2;h++)
				for(int w=0;w<conv_size.d3;w++)
				{
					int res=0;
					if (ni==0) *get_out(out+output_offset,no,h,w)=*get_weight(weight,no,0,0);
					for(int kh=0;kh<weight_size.d2;kh++)
					{
						int offset=mul(kh,weight_size.d3);
						int ih=kh+mul(h,stride)-pad;
						for(int kw=0;kw<weight_size.d3;kw++)
						{
							int iw=kw+mul(w,stride)-pad;
							if (iw >= 0 && iw < input_fm_w && ih >= 0 && ih < input_fm_h)
							res+=mul(*get_in(in+input_offset,ni,ih,iw),*get_weight(weight,no,ni,offset+kw+1));
						}

					}
					*get_out(out+output_offset,no,h,w)+=res>>FRAC_BIT;
				}
	
}

void pooling()
{
	short *out = (short *)addr.wr_addr;

	unsigned output_offset = 0;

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

	for(int no=0;no<conv_size.d1;no++)
		for(int h=0;h<pool_out_h;h++)
			for(int w=0;w<pool_out_w;w++)
			{
				short max=SHORT_MIN;
				for(int kh=0;kh<KERN_ATTR_POOL_KERN_SIZE;kh++)
				{
					int ih=mul(h,KERN_ATTR_POOL_KERN_SIZE)+kh-pad;
					for(int kw=0;kw<KERN_ATTR_POOL_KERN_SIZE;kw++)
					{
						int iw=mul(w,KERN_ATTR_POOL_KERN_SIZE)+kw-pad;
						if (iw >= 0 && iw < input_fm_w &&ih >= 0 && ih < input_fm_h)
						{
							int tmp=*get_out(out+output_offset,no,ih,iw);
							if (tmp>max) max=tmp;
						}
					}

				}
				*(out+output_offset+no*pool_out_h*pool_out_w+h*pool_out_w+w)=max;
			}

}

#ifdef USE_HW_ACCEL
void launch_hw_accel()
{
	volatile int* gpio_start = (void*)(GPIO_START_ADDR);
	volatile int* gpio_done = (void*)(GPIO_DONE_ADDR);

    	*gpio_start = (*gpio_start & 0xfffffffe) | 0x1; 
    	while ((*gpio_done & 0x1) == 0);
    	*gpio_start = *gpio_start & 0xfffffffe; 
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
	
        Result res;
	res.msec=0;
	res.inst=0;
  	bench_prepare(&res);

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

  	bench_done(&res);     // collect results
	printf(" Total cycle: %d \n",res.msec);
      	printf(" Total instruction: %d \n",res.inst);
	printf("benchmark finished\n");

	if (result == 0) {
		hit_good_trap();
	} else {
		nemu_assert(0);
	}

	return 0;
}
