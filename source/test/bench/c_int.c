#include <stdio.h>
#include <time.h>
#include <stdint.h>
static long ms(){struct timespec t;clock_gettime(CLOCK_MONOTONIC,&t);return t.tv_sec*1000+t.tv_nsec/1000000;}
int main(){long t0=ms();int64_t s=0;for(int64_t i=0;i<400000000;i++)s+=i^(i>>3);printf("%ld\n",(long)s);printf("%ld\n",ms()-t0);}
