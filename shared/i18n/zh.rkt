#lang racket/base

;; 简体中文文案。键名稳定；界面真源 = design/prototype/。
;; 说明文案是产品资产，不是注释：写到一看就懂的程度，并与 en.rkt 逐键对应。

(provide strings)

(define strings
  (hasheq
   ;; ---- 应用 ----
   'app-name "Netsmith"
   'lbl-theme "切换浅色/深色外观"
   'lbl-language "切换中英文"
   'update-available "有新版本 ~a。"
   'update-uptodate "Netsmith 已是最新版本。"

   ;; ---- 用例 ----
   'op-scan "用连接扫描探测主机上的 TCP 端口：每个端口报 open、closed 或 filtered。"
   'param-scan-host "主机名或地址"
   'param-scan-ports "端口：22,80,443 · 1-1024 · common"
   'param-scan-timeout-ms "每个端口的超时时间（毫秒）"
   'param-scan-concurrency "同时进行的尝试数"
   'op-port-check "启动服务前检查端口（tcp 或 udp）能否绑定；不会猜测是哪个程序占用。"
   'op-capture-stack-check "报告本机是否装有报文捕获栈（Npcap / libpcap）。"
   'param-port-check-port "要检查的端口号"
   'param-port-check-proto "协议：tcp 或 udp"
   'op-settings-get "按引擎实际读到的内容返回持久化设置，附带只需提示一次的通知。"
   'op-settings-set "把给出的字段合并进持久化设置文件；没给出的字段保持原值。"
   'param-settings-theme "外观：system（跟随系统）、light 或 dark"
   'param-settings-language "界面语言：system（跟随系统）、en 或 zh"
   'param-settings-update-channel "更新通道：stable 或 beta"
   'param-settings-diagnostics "是否共享诊断信息：true 或 false（默认关闭）"
   'param-settings-services "服务配置行，JSON 格式：[{id, kind, port, root, readOnly, running}]"
   'param-settings-endpoints "端点配置行，JSON 格式：[{id, kind, mode, port, host, running}]"
   'op-diagnostics-export "把诊断信息写成一个本地 JSON 文件，先看过再决定是否发送。只有打开“共享诊断信息”后引擎才记录运行日志；文件里不含路径、文件名、主机地址和捕获到的报文。"
   'param-diagnostics-out "要写入的文件路径（.json）"

   ;; ---- 错误 ----
   'err-diagnostics-write "诊断文件无法写入。"
   'err-ports "端口列表里有一项无法识别。"
   'err-port-range "端口号在 1 到 65535 之间。"
   'err-too-many-ports "一次扫描最多 65535 个端口。"
   'err-host "这个主机名无法解析。"
   'err-arg "参数 ~a 的类型不对。"
   'err-missing-arg "缺少必填参数 ~a。"
   'err-unknown-op "没有名为 ~a 的用例。"
   'err-internal "引擎发生了未预期的错误。"
   'err-port-in-use "端口 ~a 已有程序在监听。停掉它，或改用其他端口（例如 ~a）。"
   'err-permission "这一步需要的权限 Netsmith 没有（~a）。Windows 上请以管理员身份运行 Netsmith；macOS / Linux 上请给当前用户授予该权限，或用 sudo 运行。"
   'err-capture-missing "报文捕获需要尚未安装的捕获栈（~a）。Windows 安装 Npcap（npcap.com）；macOS / Linux 安装 libpcap（macOS 系统自带；Linux 安装发行版提供的 libpcap 软件包）。装好之前不会捕获任何报文，Netsmith 也不会假装捕获到了。"
   'err-settings-write "设置文件无法写入。"
   'err-usage "用法：netsmith <用例> [--键 值 …] [--json]\n      netsmith ops [--json]"

   ;; ---- 通知（只显示一次，在状态栏） ----
   'note-settings-corrupted "设置文件读不出来，当前使用默认值。保存任意设置后会重新生成它。"
   'note-services-stopped "上次关闭时正在运行、现在已停止的服务：~a"

   ;; ---- 工作台外壳 ----
   'nav-servers "文件服务"
   'nav-endpoints "端点"
   'nav-ports "端口"
   'nav-addresses "地址"
   'nav-scan "扫描"
   'lbl-host "主机"
   'lbl-ports "端口"
   'lbl-timeout "超时（毫秒）"
   'lbl-concurrency "并发数"
   'btn-scan "扫描"
   'scan-idle "输入要扫描的主机。"
   'scan-running "正在扫描 ~a 上的 ~a 个端口…"
   'scan-done "扫描了 ~a 上的 ~a 个端口，用时 ~a 毫秒，~a 个开放。"
   'col-port "端口"
   'col-service "服务"
   'col-state "状态"
   'tab-scan "扫描"
   'tab-local-ports "本机端口表"
   'note-local-ports "本机端口表随第二期主机网络工具一起提供。"
   'state-open "开放"
   'state-closed "关闭"
   'state-filtered "无响应"
   'summary-open "开放"
   'summary-closed "关闭"
   'summary-filtered "无响应"
   'summary-total "个端口"
   'st-ready "就绪"
   'st-scan-done "扫描完成：~a 个端口，~a 个开放，用时 ~a ms"
   'note-planned "这个工具在后续阶段落地（见 docs/PRODUCT.md）。"))
