# 首轮源码对照
按 independent-oracle.md 顺序。对象为 t3-pocket-harmony 当前工作树 entry/src/main/ets/pages，尚待冻结候选复核。用 rg -n 定位后 sed -n 追入口与回调，shasum -a 256 核对文件。未执行构建、测试、截图或真机操作。结论限于六例的实现差异，产品定制豁免待主线核定。

1. 首页条件未配对。Index.ets:2247–2271 提供扫码及链接配对，2384 提供更新连接，尚未验证与原版空态新增环境的等价性。
2. 导航差异。Index.ets:2502–2525 手机按固定顺序构造聊天、问题或 PR、用量等入口。无法从该逻辑按隐藏偏好递补。
3. 设置差异。SettingsPanel.ets:109 起使用 SettingsIndex.ts 的设置入口，未找到导航重排及隐藏偏好的重置路径。
4. Workspace.ets:538–543、629–639 有表格与源码切换，源码只提供系统文本选择，缺少换行开关。
5. 同文件 625–639 显示截断提示，源码可选择复制前 160000 字符，缺少按截断状态命名的一键复制动作。
6. Index.ets:4161–4170 展开后提供编辑、开始、取消，缺少移动入口，无法从该行提交队列重排。

复验使用隔离数据按六例核对可见入口、切换与保存、剪贴板及请求参数。工作树文件 SHA-256 如下。
3dad47e071902851c38347efbd0600a66ef432a6312738dc257b8d1fbc544774  entry/src/main/ets/pages/Index.ets
175487c936034efb49f6a3955c2c4dfddf3a68bd049e659a2977ed28c64e108d  entry/src/main/ets/pages/Workspace.ets
6bc9642ff7119ed72819c147013e9c3f556229ea60c84d99d9565ae1e44b73e7  entry/src/main/ets/pages/SettingsPanel.ets
