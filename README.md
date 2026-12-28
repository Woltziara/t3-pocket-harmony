# T3 Pocket · HarmonyOS

这是一款面向个人 Mac Studio 的非官方原生 ArkUI 客户端，与 T3 Tools 无隶属关系。配对后可以查看和继续 Studio 会话、处理待办及查看工作流运行。

## 安装和配对

1. 使用 DevEco Studio 打开本工程。手机需运行 HarmonyOS 6.1（API 23）或更新版本。用 USB 连接并允许调试，确认目标是自己的手机。
2. 在项目签名设置中为 `com.oscarwoltz.t3pocket` 配置独立的调试签名并运行 entry。交付的 unsigned HAP 可用于本机模拟器，不能直接装到零售真机。不要沿用其他应用的签名配置或覆盖其他应用。
3. 在 Mac 上双击工程根目录的「配对手机.command」。工具读取当前登录用户的 T3 服务和 cpolar 启动配置，校验本机 38777 与 HTTPS 入口是否指向相同的 T3 环境和协议。检查失败时不生成配对码。
4. 在 Mac 核对域名并确认生成。打开手机 T3 Pocket，点「扫描配对码」，确认域名与 Mac 相同后点「确认连接」。配对码五分钟内有效且只能使用一次。不要转发二维码或链接。
5. 顶部「＋」可以新建会话或从 Studio 浏览并添加项目文件夹。会话顶部的按钮收放侧栏，双栏时可拖动分隔线。输入区在运行中提供「Steer」和「排队」，分别补充当前运行或将消息放入队列。空闲时发送会开始新一轮。Studio 的回执和会话状态会分别显示提交与执行结果。
6. 发送结果待核对时，应用会保留草稿并重新查询已提交的消息标识。配对失效可用「设置 → 更新连接」重新扫码。「解除本机配对」清理由本机保存的当前连接记录及其草稿，撤销服务端访问使用 Studio 连接管理。

## 手机设置与界面定制

- 「设置 → 默认模型」只影响本机新建的会话。目录由已连接的 Studio 提供，已有项目和会话的模型也可选。选择「自动」时优先使用项目默认模型。
- 「设置 → 外观与布局」可选跟随系统、浅色或深色，也可设定分栏宽度。更改界面布局和按钮在 [Index.ets](entry/src/main/ets/pages/Index.ets)，浅色、深色各有一份 [颜色资源](entry/src/main/resources)。
- 「工作流」显示运行、步骤和待回答问题。「归档」提供已归档会话的读取与恢复。「项目资料」读取获权项目下的文件、PR 和问题。需要打开外部网页时由用户确认，浏览器按其自己的会话登录。
- 「设置 → 开启本机工作提醒」向系统请求通知权限。应用同步到新的运行结果或待办后可以发本地通知。桌面可添加「Studio 工作摘要」，卡片标注最后一次同步时间。
- 已保存的 Studio 可在设置或配对页切换。设备在重新读取目标 Studio 后载入该连接的草稿、队列及当前会话。
- 旧配对如果打不开目录，请在 Mac 打开 [配对手机并开启目录浏览.command](配对手机并开启目录浏览.command)，核对地址并生成二维码。手机从「添加项目 → 扫码开启目录浏览」扫描并确认。它走原有 cpolar，额外授予 T3 Code 的文件系统只读权限；取消更新会保留现有配对。
- 输入框获取焦点后由 HarmonyOS 显示系统键盘。如果键盘没有显示，可以从「设置 → 系统输入法」或会话输入区「＋ → 打开系统输入法设置」进入手机的输入法设置。
- 会话侧栏、聊天页和输入区参考 [T3 Code 的会话操作](https://t3.codes/docs/thread-sidebar) 及 [消息与附件](https://t3.codes/docs/composer)，使用 T3 Pocket 自身的界面资源。

## 能力与边界

- 工程使用 DevEco SDK 26，兼容 API 23。协议对照为 T3 Code v0.1.18 [54edf6af](https://github.com/pingdotgg/t3code/tree/54edf6af83e72fefa86c2977afdd762b9075101c)。设置页展示连接实际返回的版本和协议。配对权限和操作能力由 Studio 按当前连接判定。
- 凭据保存在设备解锁时可用的 Asset Store。文本草稿和待确认消息标识保存在本机应用沙箱内，以连接和会话隔离。每次发送可带一张 PNG、JPEG 或 WebP 图片，或在服务支持时从文件选择器添加一个文件。点消息中的附件可通过系统保存面板保存到所选位置。
- 应用前台通过 WebSocket 接收变更，在重连、窗口缺口或未识别更新时读取 Studio 的权威快照。后台远程推送、实况窗、真实跨端卡片更新及签名升级需要相应设备、签名和服务权益。
- 原生 Markdown 支持标题、列表、引用、表格、常见行内样式及代码复制。外部链接需要确认，任意 HTML 和脚本无执行入口。公式与部分媒体使用文本或链接回退。
- 审批、用户输入和安全请求可按当前 Studio 的权限应答。连接和交接的目标选择、反馈正文发送及部分专业设置仍由 Studio 提供。设备通知仅携带最小导航信息。
- 本项目使用自己的图标与 ArkUI 布局。上游协议实现的版权和 MIT 许可见 [T3 Code MIT](licenses/T3-Code-MIT.txt)。

## 本地复核

在项目根目录使用以下命令。联调使用独立目录，不要把测试指向工作实例。

```sh
./scripts/build.sh
node --test tests/*.test.mjs
./配对手机.command --check
```

最后一项只核对本机及 HTTPS 环境并测试二维码渲染，不生成访问凭据。依赖此 Studio 的现有 LaunchAgent、T3 CLI、Swift 和活跃隧道。

真实 T3 隔离联调使用 Node 26。测试在独立的本地 profile 配对，覆盖订阅重放、文件、归档和权限。消息用 `defer_start` 暂缓运行。

```sh
mkdir -p .local/home .local/sample
HOME="$PWD/.local/home" "$HOME/.t3/bin/t3" --base-dir "$PWD/.local/home/.t3" --host 127.0.0.1 --port 45819 --no-browser --auto-bootstrap-project-from-cwd "$PWD/.local/sample"
# 在另一个终端中执行
node tests/live.mjs
```

界面联调使用 `tests/mock.ts` 的合成数据。用 Bun 启动它，把模拟器的 45820 端口通过 HDC 反向映射至本机相同端口，再运行 `bash tests/run-ui.sh`。专用模拟器在 15555 时设置 `POCKET_QA_TARGET=127.0.0.1:15555`。脚本在 `.local/qa` 中构建独立包。测试配对输入为 `https://studio.example/pair#token=test`，该包仅用于回环测试。

从新装的 QA 包和新启动的合成服务运行 `python3 tests/simulator_smoke.py`。脚本验证配对进入、工作流答复后刷新状态、Markdown 代码复制及停止应用后的草稿恢复。
