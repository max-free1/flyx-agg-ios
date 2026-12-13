# FlyxAgg for iOS

把一条 TCP 连接拆到多台入口（A/B/C），由出口的 `flyx-agg server` 重组后发往落地。
iOS 上以 **本地 SOCKS5 代理** 的形式工作：应用内启动后监听 `127.0.0.1:1080`，
把支持 SOCKS5 的客户端（Shadowrocket 等）指向它即可；也可以用内置测速按钮验证。

## 生成 IPA（需要 macOS 或 GitHub Actions）

```bash
./build-ipa.sh          # 本机 macOS
```

或在 GitHub 里手动触发 `ios-ipa` workflow，下载 artifact `FlyxAgg-unsigned-ipa`。

## 自签安装

1. 用 Sideloadly / AltStore / TrollStore 导入 `FlyxAgg-unsigned.ipa`
2. 免费 Apple ID 即可签名（有效期 7 天，到期重签）
3. 首次启动允许「本地网络」权限

> 免费签名不支持 Network Extension，所以本应用用的是应用内 SOCKS5，而不是系统级 VPN。
> 想做成系统级 VPN（后台常驻、全局接管），需要付费开发者账号 + Packet Tunnel 扩展。

## 配置

- 入口：`A_IP:端口,B_IP:端口,C_IP:端口`（面板「融合宽带 → 安装命令」里可直接复制）
- 聚合密钥：与出口 `flyx-agg server -token` 一致
- 端口：本地 SOCKS5 监听端口，默认 1080
