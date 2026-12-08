/* ตัวแทน memcpy/memset แบบ freestanding (ห้ามให้ compiler แปลงลูปกลับเป็นการเรียกตัวเอง) */
#include "winapi.h"
#pragma clang optimize off
void *memcpy(void *d, const void *s, u64 n) { u8 *a = d; const u8 *b = s; while (n--) *a++ = *b++; return d; }
void *memset(void *d, int c, u64 n) { u8 *a = d; while (n--) *a++ = (u8)c; return d; }
#pragma clang optimize on
