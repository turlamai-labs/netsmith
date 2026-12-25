# 设计评审入口

契约在 [DESIGN.md](DESIGN.md)；原型在 `prototype/`，用固定样例数据，不访问网络。

## 在浏览器里看

直接打开 `prototype/index.html`。也可以带参数：

- `?view=servers|endpoints|ports|addresses|settings` 打开指定页面；
- `?lang=zh|en`、`?theme=system|dark|light` 固定语言和主题；
- `ports` 加 `&scan=1` 自动跑一次样例扫描；`endpoints` 加 `&open=1` 自动打开端点并发送一次；
- `servers` 加 `&first-run=1` 看第一次打开的样子（没有服务、默认值已填好）。

## 在真实窗口里截图

```
racket design/prototype/capture.rkt <输出目录>
```

用产品同款的系统 WebView 打开原型，输出四个工具页、设置页、首启状态 × 两种主题共 12 张截图。

## 改 token

只改 `prototype/shared.css`，再同步到 `public/shared.css`（CI 会逐字比对，不允许第二份值表）。
