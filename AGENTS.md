# T3 Pocket · 给接手这个仓库的 Codex

这是非官方 HarmonyOS ArkUI 客户端。使用当前用户自己的 T3 Code Studio、HTTPS 通道（例如 cpolar）、设备和签名。默认保留直连；不要求客户端账号登录。不要把维护者的 Mac 路径、服务域名、设备 ID 或密钥写入产品。没有 Studio 也能定制、跑单测、打出未签名 HAP。

## 第一次打开仓库

可以请用户直接发这段话。

> 读 AGENTS.md，检查本机工具。先用「我的工作台」做一个独立构建，跑回归。我要真机版时使用我自己的包名和签名。配对前先检查我的 HTTPS 入口。需要我登录、确认授权、扫码或折屏时再提示我。不要索取密码、令牌或私钥。

1. 在仓库根执行 `git status -sb`。保留已有修改。先读 [README](README.md)。修改前定位需求涉及的正常入口，向用户说清需要选择的应用名、包名、目标设备和交付方式；从现有文件或用户已给的要求能决定的直接做。
2. 普通调试建议使用 macOS、DevEco Studio 26（含 HarmonyOS SDK、Native 工具、JBR、ohpm 和 hvigor）、Node.js 26、Python 3.10+。检查 `node -v`、`python3 --version`。默认 IDE 位于 `/Applications/DevEco-Studio.app/Contents`，其他路径设置 `DEVECO_HOME` 指向安装目录的 Contents。Swift 配对工具在 Mac 上运行，先确认 `xcrun --find swift`。Bun 和 HDC 仅用于相应的联调。真机兼容版本以根 [build-profile.json5](build-profile.json5) 的 compatibleSdkVersion 为准。
3. 隔离产物在 `.local/`。首次可直接运行以下命令。第二条只临时改启动器名称，不覆盖源码，不改变包名。每次检查退出码和本次产物，命令失败后禁止沿用旧包报成功。

```sh
node --test tests/*.test.mjs
python3 -B tests/local_build_test.py
python3 scripts/local-build.py --name '我的工作台'
```

检查 `.local/artifacts/entry-default-unsigned.hap` 中的 `module.json`，并在模拟器应用列表或系统组件树核验启动器名称。要同时保留原应用，构建时加 `--bundle com.example.myworkbench`，换成用户自有的反向域名。若要保留定制到 fork，把确定的变更写入源码，另行审查差异。只有明确要求才提交、推送或发版。

## 定制入口

| 目标 | 先看这里 | 最小回归 |
| --- | --- | --- |
| 应用标识、名称、图标 | `AppScope/app.json5`、`AppScope/resources/base/element/string.json`、`AppScope/resources/base/media/` | 核对打包后的 bundleName、versionCode、桌面名称。上架或分发前核实图标、版权与链接归属 |
| 界面、气泡、键盘、折屏 | `entry/src/main/ets/pages/Index.ets`、`FoldLayout.ts`、`entry/src/main/resources/` | 窄屏和展开，短文、换行、超长文、按钮边界、返回与未发送草稿。用户气泡下的时间和复制按钮必须是气泡外的兄弟控件 |
| Studio、直连与配对 | `entry/src/main/ets/Studio.ets`、`Wire.ts`、`pages/PairInput.ts`、`scripts/Pair.swift` | `node --test tests/pair-welcome.test.mjs tests/settings-studios.test.mjs`。地址能访问不代表已授权。连接身份必须匹配 |
| 搜索、设置、文件和终端 | `Wire.ts`、`SettingsLocale.ts`、`pages/Workspace.ets`、`pages/Terminal.ets`、`entry/src/main/resources/rawfile/terminal/` | 核对读写范围、取消与返回、过期响应、切换环境、拒绝授权和离线状态 |

表中简写的 ArkTS 路径相对 `entry/src/main/ets/`。用户如果提供自己的原版代码，先查 [对照程序说明](tests/parity/whole-report.md)，用已指定的可信版本。默认构建不依赖安卓检出目录。不要让模型逐帧看图决定一致性。使用源码、可执行的差分程序和控件树。报告未核项和真实差异。新问题加一个能在旧版失败的用例。

## 构建、签名和安装

- [scripts/build.sh](scripts/build.sh) 用当前工作树构建 debug。Git 默认不含签名。模拟器优先使用未签名 HAP。请勿向用户承诺同一个调试包能安装到所有真机。
- **首次真机签名**。先让用户选择独立包名，确认目标设备。在本地专用工作副本用 DevEco 打开工程，修改 `AppScope/app.json5` 的 bundleName；在 Project Structure → Signing Configs 中按界面登录用户自己的华为开发者账号，启用适用于该包名和设备的自动调试签名，选中 entry 运行。登录、二次验证、设备授权和条款由用户本人完成。不要卸载旧包解决签名不符，也不要把新包名当作旧应用的无损升级。
- **让 Codex 重复构建**。用户已在本机配好 DevEco 签名时，可以在本机用受限权限文件保存单个签名配置对象。取项目级 `build-profile.json5` 中与应用匹配的 `app.signingConfigs` 的一项，严格 JSON 对象，保留 name、type 和 material，storeFile、profile、certpath 用绝对路径。存放在仓库以外并仅允许本人读写。不可将密钥、密码、二维码或签名配置粘贴进对话。若 DevEco 用的是带注释的 JSON5 或另一台电脑上的密钥链，优先在本机 IDE 重新生成可用签名。
- 保持 Git 中 `build-profile.json5` 的 signingConfigs 为空。IDE 会改写这个已跟踪文件，不能靠 .gitignore 隐藏。只暂存核过的文件。签名包仅供持有匹配证书与设备授权的人使用。

```sh
export T3_POCKET_SIGNING="$HOME/.config/t3-pocket/debug.json"
python3 scripts/local-build.py --name '我的工作台' --bundle com.example.myworkbench --signed
```

`--signed` 只使用指定文件，在临时工程注入，并核对包名和版本。产物在 `.local/artifacts/entry-default-signed.hap`。使用 SDK 的 hap-sign-tool.jar 验证签名。验证结果包括证书链和授权文件，放在本机 .local 下。只有用户要求安装后才执行下面的命令，替换目标和包名。无需把设备标识发给别人。存在多个目标时逐个核对。

```sh
D="${DEVECO_HOME:-/Applications/DevEco-Studio.app/Contents}"
HDC="$D/sdk/default/openharmony/toolchains/hdc"
"$D/jbr/Contents/Home/bin/java" -jar "$D/sdk/default/openharmony/toolchains/lib/hap-sign-tool.jar" verify-app \
  -inFile .local/artifacts/entry-default-signed.hap -outCertChain .local/artifacts/check.cer -outProfile .local/artifacts/check.p7b
# 先检查这一步退出码为 0。以下安装命令单独执行，DEVICE 和 BUNDLE 必须与用户核对。
"$HDC" list targets
"$HDC" -t "$DEVICE" install -r .local/artifacts/entry-default-signed.hap
"$HDC" -t "$DEVICE" shell aa start -a EntryAbility -b "$BUNDLE"
"$HDC" -t "$DEVICE" shell bm dump -n "$BUNDLE" | grep -E 'versionCode|versionName'
```

用原有会话或配对页核验应用入口。覆盖升级保持包名和签名一致，保留手机配对和草稿。换包名会产生独立数据。遇到签名不匹配、版本倒退或 Studio 身份变化，先停止覆盖并向用户说明。

## 配对自己的 Studio

只需已有配对链接时，直接使用应用内扫码或手动输入。换 cpolar 地址用设置中的连接管理。不要把公网地址或凭据编译进 HAP。

Mac 生成配对码时，先启动用户自己的 T3 Code Studio 和指向本机端口的 HTTPS 隧道。若原有 LaunchAgent 无法自动识别，可在本机终端为当前进程指定下列值。示例域名不提供服务，实际部署必须替换。只设需要覆盖的变量，未设置的部分沿用脚本原有配置。

```sh
export T3_POCKET_STUDIO_HOME="$HOME/.t3"  # 与正在运行的服务的 T3CODE_HOME 一致
export T3_POCKET_CLI="$HOME/.t3/bin/t3"  # 用户信任的 T3 可执行文件
export T3_POCKET_PORT=38777
export T3_POCKET_ORIGIN='https://studio.example.com'
./配对手机.command --check
```

- `--check` 比较服务目录、本机回环端口和 HTTPS 端点的环境标识，检查协议 v2，试画假码。不会签发配对码。使用终端配置时在同一终端继续运行 `./配对手机.command`，Finder 双击不继承当前 shell 的 export。
- 用户在 Mac 本地核对地址、权限并确认，手机扫码并确认。默认授权允许读取和操作编排，不是只读。二维码有效期 5 分钟，只用一次。只有明确需要才加 `--browse`、`--usage` 或 `--terminal`。终端操作可在 Mac 执行命令。不要在日志、提交、截图或对话中输出令牌、真实地址或二维码。
- 配对后读取环境和已有会话，重启再核对。没有明确授权，不要向用户的真实 Studio 发消息、执行命令、写文件、撤销设备或重建配对。失败先查服务是否运行、端口、HTTPS、环境 ID 和权限。不要关闭证书校验。

## 验收与交付

如果用户没有 Studio 或真机，先运行 [README 隔离联调](README.md#本地复核)。QA 只用回环模拟器和合成数据，沿用 QA 独立包名，不能拿测试服务或真机的现有会话混用。报告具体通过的检查、未满足的条件、产物路径、包名和版本。签名成功、安装成功、用户扫码成功分开记录。对外发布只上传从干净提交构建的未签名 HAP 和校验文件。不要上传开发者调试签名、.local、设备信息或本机配置。
