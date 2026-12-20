# 九合一安装文档

署名：我爱研究.ilovestudy  
版本：V1.0.8

九合一是客户端入口。客户端环境不一样，用的协议也不一样，所以默认安装按所选内核安装该内核的全部协议。11 分流菜单和已经写好的规则不动。

## 菜单

- `0` 默认安装。只问内核、域名、伪装域名。
- `20` 安装 AimiliVPN。已经装过就跳过。有域名直接装，没有域名就问，直接回车也安装。
- `30` 卸载脚本。
- `19` 是 DNS 模式。`11` 分流工具不动。

AimiliVPN 安装时反过来检查九合一：已经安装就跳过。没安装才问是否安装，然后是内核、域名、伪装域名。有域名不再问域名。没有域名会提示；直接回车则只装 AimiliVPN。

## 一键安装

在新的 Ubuntu/Debian 服务器上执行：

```bash
bash <(curl -Ls https://raw.githubusercontent.com/ilovestudyus-sketch/ilovestudy-node-9/main/install.sh)
```

同一个脚本也在 https://github.com/hankinsus/ilovestudy-node-9 。

只问三件事，没有第四个问题：

1. 内核。直接回车是 **Xray**，安装全部 6 个协议。选 2 是 **sing-box**，安装全部 11 个协议。单独安装九合一时还有 **3.自定义**，进入原来的任意组合。从 AimiliVPN 拉起时不出现自定义。
2. 域名。全部协议安装需要域名，不能空。
3. 伪装域名。Reality 的伪装域名和握手地址用同一个。直接回车是 **www.microsoft.com**。也可以选苹果、谷歌、Mozilla，或自己填。不要所有机器都用同一个。

不再询问是否同时安装 AimiliVPN。装 AimiliVPN 用菜单 `20`。只有环境变量 `JIUHEYI_WITH_AIMILI=y` 时，一键才会顺带安装。

新机器可以直接执行上面的命令。已经上线的机器不要用这条命令重装。要补装默认协议，进 `vasma` 选 `0`。只补保活时，执行一次 `vasma` 即可，不重装协议。

## 会装什么

Xray 的 6 个协议，按原始安装：

| 协议 | 端口 |
| --- | --- |
| VLESS+TLS+Vision+TCP | 节点端口 443。TLS、VMess、Trojan、WS 走 Nginx 回落 |
| VLESS+TLS+WS | 443 回落 |
| VMess+TLS+WS | 443 回落 |
| Trojan+TLS | 443 回落 |
| VLESS+Reality+Vision | 原始默认也是 443。和 TLS 不能同时监听 443，所以 Reality 改到 10001–39999 |
| VLESS+Reality+XHTTP | 10001–39999，避开 443 和 Reality |

sing-box 的 11 个协议，按原始安装，各自使用 10001–39999 的端口，不占用 443：

VLESS+Vision+TCP、VLESS+TLS+WS、VMess+TLS+WS、Trojan+TLS、Hysteria2、VLESS+Reality+Vision、VLESS+Reality+gRPC、TUIC、Naive、VMess+TLS+HTTPUpgrade、anytls。

一次只装一个内核。选 Xray 会清掉 sing-box，选 sing-box 会清掉 Xray。这是原始安装的行为。

## 保活

连接要一直保持，不能空闲大约 300 秒就被拆掉。

- Xray `connIdle` 为 0，自己不按空闲时间断开。`12_policy.json` 和 `00_policy.json` 内容相同，避免后面的文件把保活盖掉。
- 主动保活是 TCP keepalive：空闲 30 秒就探测，间隔 15 秒。不等到 300 秒。
- sing-box 入站同样 30 秒 / 15 秒。UDP 超时放到 24 小时，避免 WiFi Calling 被清掉。
- Hysteria2、TUIC 每 15 秒发心跳，空闲超时 24 小时。

已经装好的机器：执行一次 `vasma`。只有策略或保活还是旧的，才会重载一次 Xray 或 sing-box。11 里的分流规则不会被改。

## 一键安装的软件源（V1.1.20）

一键安装只装依赖包，不跑 `apt-get upgrade` / `dist-upgrade`。安装前会 `apt-get update`，并自动处理锁等待、发行信息变化、过期索引、IPv4 回退、已停止维护系统的归档源，以及损坏的 `nginx.list`。Rocky / AlmaLinux / RHEL 按 RHEL 系识别；SELinux Enforcing 会改成 permissive 后继续。Xray 仍锁在 **v26.3.27**。

## Xray 版本锁（V1.1.17）

Xray 26.9.9 起，Reality 服务端拒绝不带 X25519MLKEM768 的客户端（小火箭、sing-box、mihomo 等连不上 vless_reality_vision 和 Reality_XHTTP），26.7.11 起还删掉了 VMess none。所以脚本现在默认把 Xray 锁在 **v26.3.27**：

- 安装、菜单里的“升级 Xray-core”、菜单 18“更新脚本”都只到锁定版本，不再自动升到 latest。机器上已经是更新的版本，菜单 18 会把它调回锁定版本。
- “回退 Xray-core”菜单的第 1 项是锁定版本。
- 换版本：`XRAY_VERSION=v26.7.28 bash install.sh`（环境变量优先）。要恢复跟随最新稳定版：`XRAY_VERSION=latest`。
- 菜单 2“升级 Xray-core 预览版”是手动选的，不受锁影响。

## VMess 加密算法与小火箭（V1.1.18）

- 脚本生成的 VMess 链接和订阅现在都带明确的加密算法 **aes-128-gcm**：vmess:// 链接 JSON 里有 `"scy":"aes-128-gcm"`，Clash 订阅 `cipher: aes-128-gcm`，sing-box 订阅 `"security":"aes-128-gcm"`。旧字段（`aid:0`、`method:none` 等）保留，服务端入站不用改（VMess 的加密由客户端决定，服务端都认）。
- VLESS / Reality / Trojan 的指纹（链接 `fp=`、Clash `client-fingerprint`、sing-box `utls.fingerprint`）一直是 `chrome`，没有改。`chrome140` 不是 Xray 标准写法，v2rayN、sing-box 等客户端不认，所以没往订阅里写。
- 服务端没有开关能让 Reality 接受不带后量子密钥的客户端（Xray 26.9.8 起 REALITY 服务端强制），所以脚本继续锁 Xray v26.3.27。以后解锁到新版内核，小火箭要手动选指纹：**设置 → TCP → 指纹 → Chrome140**；再点节点右侧 (i) → **TLS → 指纹 → Chrome140**。VMess 节点的“算法”选 **aes-128-gcm**。
- 菜单里显示节点信息和订阅时会打印这几句提示。

## DNS

菜单 **19** 可以选解析方式，默认是 IPv4 和 IPv6 同时，IPv4 优先：

- 4. 仅 IPv4
- 5. 仅 IPv6
- 6. 同时，IPv4 优先

1 和 2 仍是不分流 / 全局分流。3 进入原来的自定义分流。11 里已经按 IPv4、IPv6 分开写的出站和规则不会被 19 改掉。

只装九合一时，默认不分流。`JIUHEYI_WITH_AIMILI=y` 或从 AimiliVPN 拉起时，默认全局分流走 `127.0.0.1:8500`。伪装域名仍直连。

## 订阅

订阅默认 **18443**，不和节点 443 合用。18443 被占用时改到 18444–18480。

## 仓库

- https://github.com/ilovestudyus-sketch/ilovestudy-node-9
- https://github.com/hankinsus/ilovestudy-node-9
