/* md5.c — RFC 1321 MD5（无外部依赖，只用 malloc/memset/memcpy） */
#include "md5.h"

extern void *malloc(fd_size_t n);
extern void free(void *p);
extern void *memset(void *d, int c, fd_size_t n);
extern void *memcpy(void *d, const void *s, fd_size_t n);

void fd_md5_raw(const unsigned char *m, unsigned int len, unsigned char out[16])
{
    static const unsigned int K[64] = {
        0xd76aa478u,0xe8c7b756u,0x242070dbu,0xc1bdceeeu,0xf57c0fafu,0x4787c62au,0xa8304613u,0xfd469501u,
        0x698098d8u,0x8b44f7afu,0xffff5bb1u,0x895cd7beu,0x6b901122u,0xfd987193u,0xa679438eu,0x49b40821u,
        0xf61e2562u,0xc040b340u,0x265e5a51u,0xe9b6c7aau,0xd62f105du,0x02441453u,0xd8a1e681u,0xe7d3fbc8u,
        0x21e1cde6u,0xc33707d6u,0xf4d50d87u,0x455a14edu,0xa9e3e905u,0xfcefa3f8u,0x676f02d9u,0x8d2a4c8au,
        0xfffa3942u,0x8771f681u,0x6d9d6122u,0xfde5380cu,0xa4beea44u,0x4bdecfa9u,0xf6bb4b60u,0xbebfbc70u,
        0x289b7ec6u,0xeaa127fau,0xd4ef3085u,0x04881d05u,0xd9d4d039u,0xe6db99e5u,0x1fa27cf8u,0xc4ac5665u,
        0xf4292244u,0x432aff97u,0xab9423a7u,0xfc93a039u,0x655b59c3u,0x8f0ccc92u,0xffeff47du,0x85845dd1u,
        0x6fa87e4fu,0xfe2ce6e0u,0xa3014314u,0x4e0811a1u,0xf7537e82u,0xbd3af235u,0x2ad7d2bbu,0xeb86d391u
    };
    static const unsigned char S[64] = {
        7,12,17,22,7,12,17,22,7,12,17,22,7,12,17,22,
        5,9,14,20,5,9,14,20,5,9,14,20,5,9,14,20,
        4,11,16,23,4,11,16,23,4,11,16,23,4,11,16,23,
        6,10,15,21,6,10,15,21,6,10,15,21,6,10,15,21
    };
    unsigned int h0 = 0x67452301u, h1 = 0xefcdab89u, h2 = 0x98badcfeu, h3 = 0x10325476u;
    unsigned int nchunk = ((len + 8) / 64) + 1;
    unsigned int total = nchunk * 64;
    unsigned char *buf = (unsigned char *)malloc(total);
    if (!buf) return;
    memset(buf, 0, total);
    memcpy(buf, m, len);
    buf[len] = 0x80;
    unsigned long long bits = (unsigned long long)len * 8ULL;
    for (int i = 0; i < 8; i++) buf[total - 8 + i] = (unsigned char)((bits >> (8 * i)) & 0xff);
    for (unsigned int c = 0; c < total; c += 64) {
        unsigned int w[16];
        for (int i = 0; i < 16; i++) {
            w[i] = ((unsigned int)buf[c + i * 4]) | ((unsigned int)buf[c + i * 4 + 1] << 8)
                 | ((unsigned int)buf[c + i * 4 + 2] << 16) | ((unsigned int)buf[c + i * 4 + 3] << 24);
        }
        unsigned int a = h0, b = h1, cc = h2, d = h3;
        for (int i = 0; i < 64; i++) {
            unsigned int f, g;
            if (i < 16)      { f = (b & cc) | (~b & d);      g = (unsigned int)i; }
            else if (i < 32) { f = (d & b) | (~d & cc);      g = (5u * (unsigned int)i + 1u) & 15u; }
            else if (i < 48) { f = b ^ cc ^ d;               g = (3u * (unsigned int)i + 5u) & 15u; }
            else             { f = cc ^ (b | ~d);            g = (7u * (unsigned int)i) & 15u; }
            unsigned int tmp = d;
            d = cc;
            cc = b;
            unsigned int x = a + f + K[i] + w[g];
            b = b + (((x << S[i]) | (x >> (32 - S[i]))));
            a = tmp;
        }
        h0 += a; h1 += b; h2 += cc; h3 += d;
    }
    free(buf);
    unsigned int hs[4] = {h0, h1, h2, h3};
    for (int i = 0; i < 4; i++) {
        out[i * 4]     = (unsigned char)(hs[i] & 0xff);
        out[i * 4 + 1] = (unsigned char)((hs[i] >> 8) & 0xff);
        out[i * 4 + 2] = (unsigned char)((hs[i] >> 16) & 0xff);
        out[i * 4 + 3] = (unsigned char)((hs[i] >> 24) & 0xff);
    }
}
