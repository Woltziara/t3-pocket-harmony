# 四组预览复验

沿用本目录固定的 Android 版本。保留 cpolar 直连和现有授权。各项原版入口见 [路由表](aux-review.tsv)。注册路由共 134 个，其中 128 个已修待设备、2 个条件受限、1 个源码对应、3 个排除。状态表示逐项证据范围，完整旅程仍需逐条验收。

| 项目 | 隔离环境实跑 | 全展开真机与外部条件 |
| --- | --- | --- |
| 设备 | 模拟器原生解码两台测试主机的 H.264，核对色块、旋转、触摸坐标和退出释放 | Studio 报告未启用设备支持，实机远控待验 |
| 浏览器 | 过滤标签、最大化还原、后退、刷新、切换控制权。取消下载后另跑系统保存，核对 5 字节并移除样本 | 打开检查器、展开、还原、返回。真实站点下载待验 |
| 本地网页 | ArkWeb 通过隧道加载脚本、打开子页、后退并刷新。Node 测试覆盖 HTTPS 的证书拒绝与可信连接 | 真机面板收放、返回会话。真实服务脚本和可信 HTTPS 待验 |
| MCP | 合成文档请求读取资源、执行工具、更新上下文、拒绝后续调用，重载后退出 | 真实签名文档与实际工具写入待验 |

模拟器用独立 QA 包和回环数据。复验入口为 `tests/simulator_thread_preview.py` 的 `thread_previews()`、`tests/simulator_preview_download.py` 和 `tests/simulator_document.py`。真机使用 Studio 签名包覆盖安装，保留配对。最后一次签名前另修了排队消息编辑，按安卓共享解析器拦截 /side 和 /btw 并保留草稿。执行 `node tests/parity/queue-save.mjs - .` 复查。

## 云推送

安卓 `apps/mobile/src/features/agent-awareness/remoteRegistration.ts` 注册推送设备。上游 `packages/contracts/src/relay.ts` 的平台只接受 ios 和 android。鸿蒙设置可进入系统通知权限页，回前台重新查询。应用退出后的通知仍需要在 [AppGallery Connect 配置 Push Kit](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-Guides/push-config-setting)，并由服务端支持鸿蒙设备注册、令牌更新、解绑和消息投递。当前保留前台同步提醒。
