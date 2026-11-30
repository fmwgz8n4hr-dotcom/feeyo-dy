/* md5.h — 自带 MD5，避免依赖 CommonCrypto 的 CC_MD5 */
#ifndef FD_MD5_H
#define FD_MD5_H

typedef unsigned long fd_size_t;

void fd_md5_raw(const unsigned char *m, unsigned int len, unsigned char out[16]);

#endif
