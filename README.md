# T3 Pocket · HarmonyOS

这是一款面向个人 Mac Studio 的非官方原生 ArkUI 客户端。它连接已配对的 T3 Code 服务，可继续其中的会话。官方 Codex 桌面的独立对话不会自动出现在这里。

## 安装和配对

1. 使用 DevEco Studio 打开本工程。手机需运行 HarmonyOS 6.1（API 23）或更新版本。用 USB 连接并允许调试，确认目标是自己的手机。
2. 在项目签名设置中为 `com.oscarwoltz.t3pocket` 配置独立的调试签名并运行 entry。交付的 unsigned HAP 可用于本机模拟器，不能直接装到零售真机。不要沿用其他应用的签名配置或覆盖其他应用。
3. 在 Mac 上双击工程根目录的「配对手机.command」。工具读取当前登录用户的 T3 服务和 cpolar 启动配置，校验本机 38777 与 HTTPS 入口是否指向相同的 T3 环境和协议。检查失败时不生成配对码。
4. 在 Mac 核对域名并确认生成。打开手机 T3 Pocket，点「扫描配对码」，确认域名与 Mac 相同后点「确认连接」。配对码五分钟内有效且只能使用一次。不要转发二维码或链接。
5. 顶部「＋」打开「新建会话」和「添加项目」。添加项目时从已连接的 Mac Studio 浏览文件夹，可以添加现有文件夹，也可以在所选位置新建文件夹并同时添加。会话顶部的侧栏按钮可在竖屏或分栏中收放会话列表；出现双栏时，还可以拖动中间分隔线调整宽度。正在运行时，「Steer」把新指令交给当前执行；空闲时开始新一轮。实际执行仍取决于 T3 Code 和模型是否支持当前轮接收补充指令。点输入区「＋」可以添加一张图片或插入常用指令。
6. 若提示没有收到回执，请先刷新目标会话，确定指令没有送达再决定是否重发。配对失效可从「设置」解除本机配对，再扫码。撤销服务器访问需从 Studio 的 T3 Code 连接管理中移除设备。

## 手机设置与界面定制

- 「设置 → 默认模型」只影响本机新建的会话。候选来自 Studio 项目和会话中已有的模型，可以在创建前临时修改。选择「自动」时优先使用项目默认模型。
- 「设置 → 外观与布局」可选跟随系统、浅色或深色，也可设定分栏宽度。更改界面布局和按钮在 [Index.ets](entry/src/main/ets/pages/Index.ets)，浅色、深色各有一份 [颜色资源](entry/src/main/resources)。
- 「设置 → MCP」读取当前 Studio 的网关状态。用量、额度和 MCP 管理进入对应的 T3 Code 网页，页面可能需要按 T3 Code 的正常流程登录。手机配对凭据只用于原生连接。
- 旧配对如果打不开目录，请在 Mac 打开 [配对手机并开启目录浏览.command](配对手机并开启目录浏览.command)，核对地址并生成二维码。手机从「添加项目 → 扫码开启目录浏览」扫描并确认。它走原有 cpolar，额外授予 T3 Code 的文件系统只读权限；取消更新会保留现有配对。
- 输入框获取焦点后由 HarmonyOS 显示系统键盘。如果键盘没有显示，可以从「设置 → 系统输入法」或会话输入区「＋ → 打开系统输入法设置」进入手机的输入法设置。
- 会话侧栏、聊天页和输入区参考 [T3 Code 的会话操作](https://t3.codes/docs/thread-sidebar) 及 [消息与附件](https://t3.codes/docs/composer)，使用 T3 Pocket 自身的界面资源。

## 能力与边界

- T3 Code 0.1.17，协议 v2。T3 源码核对版本为 7d83e0ca。仅申请 orchestration:read 和 orchestration:operate。设备配对后可指挥 Studio 执行任务，应按工作站访问权限保管手机。已有会话沿用服务端权限。新会话使用 approval-required，需审批时回 T3 Code 处理。
- 连接凭据使用 HarmonyOS Asset Store，仅设备解锁时可读。二维码在 Mac 本地内存生成。未将此用户的域名、配对码、密钥写入工程。不要把本地签名信息放入共享包。
- 前台轮询更新，运行中会话约 3.5 秒刷新，空闲约 12 秒，失败逐步退避。其他会话完成或等待处理时显示应用内提示。无后台推送。草稿和阅读位置按会话暂存在内存，进程结束后不保留。
- 每次可附带一张不超过 10 MiB 的 PNG、JPEG 或 WebP，需同时填写文字。选图后按发送才上传原文件。消息列表展示附件计数。上传成功后如果发送失败，服务器可能已保存附件。
- 不提供原生语音识别、服务端审批、远程桌面、任意终端入口或官方 Codex 活会话镜像。未发布至应用市场。

## 本地复核

在项目根目录使用以下命令。联调使用独立目录，不要把测试指向工作实例。

```sh
./scripts/build.sh
node --test tests/wire.test.mjs
./配对手机.command --check
```

最后一项只核对本机及 HTTPS 环境并测试二维码渲染，不生成访问凭据。依赖此 Studio 的现有 LaunchAgent、T3 CLI、Swift 和活跃隧道。

真实 T3 隔离联调使用 Node 26，并在独立终端依次运行下列命令。用 defer_start 暂缓模型运行，避免向真实模型发送测试任务。

```sh
mkdir -p .local/home .local/sample
HOME="$PWD/.local/home" "$HOME/.t3/bin/t3" --base-dir "$PWD/.local/home/.t3" --host 127.0.0.1 --port 45819 --no-browser --auto-bootstrap-project-from-cwd "$PWD/.local/sample"
# 在另一个终端中执行
node tests/live.mjs
```

界面联调用 tests/mock.ts 的合成数据。仅限独立模拟器 127.0.0.1:5555。用 Bun 在本机运行 tests/mock.ts，将模拟器 45820 通过 hdc rport 映射至本机相同端口，执行 bash tests/run-ui.sh。该脚本复制到 .local/qa 并仅在副本内改为回环测试地址和独立包名。输入 https://studio.example/pair#token=test 。不要把真实配对链接输入测试版，也不要分发 QA 包。
