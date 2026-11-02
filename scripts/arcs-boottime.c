/* Seconds from SoC power-on to the kernel's start: the arch timer counts from
 * reset, the kernel's uptime from its own start. */
#include <stdio.h>
#include <stdint.h>
int main(void)
{
	uint64_t cnt, frq;
	double up = 0;
	FILE *f = fopen("/proc/uptime", "r");

	__asm__ volatile("mrs %0, cntvct_el0" : "=r"(cnt));
	__asm__ volatile("mrs %0, cntfrq_el0" : "=r"(frq));
	if (!f || fscanf(f, "%lf", &up) != 1) return 1;
	printf("%.2f s before the kernel (counter %.2f s, uptime %.2f s)\n",
	       (double)cnt / frq - up, (double)cnt / frq, up);
	return 0;
}
