#include <stdio.h>
#include <time.h>
#include <stdint.h>
static long ms(){struct timespec t;clock_gettime(CLOCK_MONOTONIC,&t);return t.tv_sec*1000+t.tv_nsec/1000000;}
int main(){long t0=ms();double x=0;for(int64_t i=0;i<200000000;i++){x=x+(i*0.5);x=x*0.999999;}printf("%.6g\n",x);printf("%ld\n",ms()-t0);}
