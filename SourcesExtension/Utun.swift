import Foundation

/// 在 Network Extension 里打开 utun，返回 fd 交给 sing-box。
func openUtun() -> Int32 {
    let fd = socket(FLX_PF_SYSTEM, SOCK_DGRAM, FLX_SYSPROTO_CONTROL)
    guard fd >= 0 else { return -1 }
    var info = flx_ctl_info()
    let name = "com.apple.net.utun_control"
    withUnsafeMutablePointer(to: &info.ctl_name) { ptr in
        ptr.withMemoryRebound(to: CChar.self, capacity: 96) { dst in
            _ = strlcpy(dst, name, 96)
        }
    }
    guard ioctl(fd, FLX_CTLIOCGINFO, &info) == 0 else { close(fd); return -1 }
    var addr = flx_sockaddr_ctl()
    addr.sc_len = UInt8(MemoryLayout<flx_sockaddr_ctl>.size)
    addr.sc_family = UInt8(FLX_AF_SYSTEM)
    addr.ss_sysaddr = UInt16(FLX_AF_SYS_CONTROL)
    addr.sc_id = info.ctl_id
    addr.sc_unit = 0
    let result = withUnsafePointer(to: &addr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
            connect(fd, sa, socklen_t(MemoryLayout<flx_sockaddr_ctl>.size))
        }
    }
    guard result == 0 else { close(fd); return -1 }
    return fd
}
