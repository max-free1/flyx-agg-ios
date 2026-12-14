#ifndef FLX_UTUN_SHIM_H
#define FLX_UTUN_SHIM_H

#include <stdint.h>
#include <sys/socket.h>
#include <sys/ioctl.h>

#define FLX_PF_SYSTEM 32
#define FLX_AF_SYSTEM 32
#define FLX_SYSPROTO_CONTROL 2
#define FLX_AF_SYS_CONTROL 2
#define FLX_CTLIOCGINFO 0xc0644e03UL

struct flx_ctl_info {
    uint32_t ctl_id;
    char ctl_name[96];
};

struct flx_sockaddr_ctl {
    uint8_t sc_len;
    uint8_t sc_family;
    uint16_t ss_sysaddr;
    uint32_t sc_id;
    uint32_t sc_unit;
    uint32_t sc_reserved[5];
};

#endif
