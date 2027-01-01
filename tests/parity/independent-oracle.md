# 安卓手机源码先验六例
run.XjkflXOv/android 18152825ca2c992d550a70f1820138b0bb88add2，apps/mobile/src/Stack.tsx 注册入口，以下定位相对 features。以手机、导航可定制为条件。

1. 首页空态 showsAddEnvironment 时，点击带加号的 Add environment 直达 SettingsEnvironmentNew。home/HomeScreen.tsx:1021、HomeRouteScreen.tsx:247
2. 已就绪且有五项启用时，第五项在设置顶部。隐藏首项后第五项递补第四位，设置固定末位。settings/SettingsNavigationRouteScreen.tsx:55–99
3. 有隐藏和重排时点 Reset tabs，同时清空隐藏和排序偏好。同文件 141–146
4. 可预览的非媒体 CSV 文件可切表格和源码，源码模式提供换行开关。files/ThreadFilesRouteScreen.tsx:998–1028
5. 有文本且被截断时复制操作标示 Copy preview，复制已加载内容。完整时显示 Copy contents。同文件 1068–1075
6. 可操作的多条排队消息长按有移动菜单，移动提交 runId 和 beforeRunId，恢复中禁用移动。threads/ThreadQueueControl.tsx:190、236–246、398–430
