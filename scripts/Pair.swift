import AppKit
import CoreImage
import Foundation

func stop(_ reason: String) -> Never {
    FileHandle.standardError.write(Data((reason + "\n").utf8))
    exit(1)
}

let home = FileManager.default.homeDirectoryForCurrentUser
// Optional overrides for a Studio not installed by the original LaunchAgents.
let env = ProcessInfo.processInfo.environment
func localPath(_ variable:String) -> URL? {
    guard let value = env[variable] else { return nil }
    guard value.hasPrefix("/") else { stop(variable + " 请填写绝对路径。") }
    return URL(fileURLWithPath:value).standardizedFileURL
}
func tunnelOrigin(_ value:String) -> String {
    guard let url = URLComponents(string:value), url.scheme?.lowercased()=="https",
          let host = url.host, !host.isEmpty, url.user==nil, url.password==nil,
          url.query==nil, url.fragment==nil, url.path.isEmpty || url.path=="/",
          value.range(of:#"^https://[a-zA-Z0-9.-]+(?::[0-9]{1,5})?/?$"#, options:.regularExpression) != nil,
          (1...65535).contains(url.port ?? 443) else {
        stop("T3_POCKET_ORIGIN 只接受 HTTPS 域名和可选端口，不含配对码、路径或参数。")
    }
    return String(value.hasSuffix("/") ? value.dropLast() : value[...])
}
let settings = home.appendingPathComponent("Library/LaunchAgents/com.oscarwoltz.cpolar.t3code.plist")
let portText = env["T3_POCKET_PORT"] ?? "38777"
guard let port = UInt16(portText), port > 0 else { stop("请检查 T3_POCKET_PORT 端口号。") }
let loopback = "127.0.0.1:" + String(port)
func discover() -> String {
    guard let data = try? Data(contentsOf: settings),
          let config = try? PropertyListSerialization.propertyList(from: data, format:nil) as? [String:Any],
          let args = config["ProgramArguments"] as? [String],
          args.contains(loopback), args.contains("-proto=https"),
          let name = args.first(where: {$0.hasPrefix("-subdomain=")})?.dropFirst(11),
          !name.isEmpty, let path = config["StandardOutPath"] as? String,
          let file = FileHandle(forReadingAtPath: path) else { stop("没有找到 Studio 的 HTTPS 隧道，请检查 cpolar，也可通过 T3_POCKET_ORIGIN 指定入口。") }
    defer { try? file.close() }
    let size = file.seekToEndOfFile()
    file.seek(toFileOffset: size > 8000000 ? size-8000000 : 0)
    let log = String(decoding:file.readDataToEndOfFile(),as:UTF8.self)
    let re = try! NSRegularExpression(pattern:"https://" + NSRegularExpression.escapedPattern(for:String(name)) + #"(?:\.[a-z0-9-]+)?\.cpolar\.(?:cn|com|top|net)\b"#)
    guard let match = re.matches(in:log,range:NSRange(log.startIndex..., in:log)).last,
          let range = Range(match.range, in:log) else { stop("没有找到当前 cpolar 域名，请核对隧道日志。") }
    return String(log[range])
}

func studioHome() -> URL {
    let location = home.appendingPathComponent("Library/LaunchAgents/com.t3tools.t3code.service.plist")
    guard let data = try? Data(contentsOf:location),
          let config = try? PropertyListSerialization.propertyList(from:data,format:nil) as? [String:Any],
          let env = config["EnvironmentVariables"] as? [String:String],
          let dir = env["T3CODE_HOME"], dir.hasPrefix(home.path+"/") else { stop("请通过 T3_POCKET_STUDIO_HOME 指定服务实际使用的 T3CODE_HOME。") }
    return URL(fileURLWithPath:dir)
}
let base = localPath("T3_POCKET_STUDIO_HOME") ?? studioHome()

func verify(_ origin:String) {
    guard let expected = try? String(contentsOf:base.appendingPathComponent("userdata/environment-id"),encoding:.utf8).trimmingCharacters(in:.whitespacesAndNewlines),
          !expected.isEmpty else { stop("无法核对本机 T3 服务的身份。") }
    for endpoint in ["http://" + loopback,origin] {
        let curl = Process()
        curl.executableURL = URL(fileURLWithPath:"/usr/bin/curl")
        curl.arguments = ["-q","-fs","--noproxy","*","--max-time","8",endpoint+"/.well-known/t3/environment"]
        let output = Pipe()
        curl.standardOutput = output
        curl.standardError = FileHandle.nullDevice
        do { try curl.run() } catch { stop("无法检查隧道。") }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        curl.waitUntilExit()
        guard curl.terminationStatus == 0,
              let result = try? JSONSerialization.jsonObject(with:data) as? [String:Any],
              result["environmentId"] as? String == expected,
              result["orchestrationProtocolVersion"] as? Int == 2 else {
            stop("无法确认 cpolar 和本机对应同一套 T3 Code，请检查隧道和服务版本。")
        }
    }
}

let wantsUsage = CommandLine.arguments.contains("--usage")
let wantsFolders = CommandLine.arguments.contains("--browse")
let wantsTerminal = CommandLine.arguments.contains("--terminal")
func issue() -> String {
    let tool = Process()
    tool.environment = ProcessInfo.processInfo.environment.merging(["T3CODE_HOME":base.path]) { _,value in value }
    tool.executableURL = cli
    tool.arguments = ["auth","pairing","create","--base-dir",base.path,
                      "--scope","orchestration:read","--scope","orchestration:operate",
                      "--ttl","5m","--label","T3 Pocket","--json"]
    if wantsUsage { tool.arguments?.append(contentsOf:["--scope","diagnostics:read"]) }
    if wantsFolders { tool.arguments?.append(contentsOf:["--scope","filesystem:read"]) }
    if wantsTerminal { tool.arguments?.append(contentsOf:["--scope","terminal:read","--scope","terminal:operate"]) }
    let pipe = Pipe()
    tool.standardOutput = pipe
    tool.standardError = FileHandle.nullDevice
    do { try tool.run() } catch { stop("无法运行本机 T3 Code CLI。") }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    tool.waitUntilExit()
    guard tool.terminationStatus == 0,
          let result = try? JSONSerialization.jsonObject(with:data) as? [String:Any],
          let token = result["credential"] as? String, !token.isEmpty else { stop("生成失败，请确认 T3 Code 正在运行。") }
    guard let encoded = token.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { stop("配对码编码失败。") }
    return encoded
}
func makeQR(_ link: String) -> NSImage {
    let qr = CIFilter(name:"CIQRCodeGenerator")!
    qr.setValue(Data(link.utf8),forKey:"inputMessage")
    qr.setValue("M",forKey:"inputCorrectionLevel")
    guard let code = qr.outputImage else { stop("二维码生成失败。") }
    let white = CIImage(color:.white).cropped(to:code.extent.insetBy(dx:-5,dy:-5))
    let image = code.composited(over:white).transformed(by:.init(scaleX:6,y:6))
    guard let cg = CIContext().createCGImage(image,from:image.extent) else { stop("二维码渲染失败。") }
    return NSImage(cgImage:cg,size:image.extent.size)
}
let cli = localPath("T3_POCKET_CLI") ?? home.appendingPathComponent(".t3/bin/t3")
guard FileManager.default.isExecutableFile(atPath:cli.path) else { stop("找不到可执行的 T3 CLI，请检查 T3_POCKET_CLI。") }
let origin = tunnelOrigin(env["T3_POCKET_ORIGIN"] ?? discover())
verify(origin)
if CommandLine.arguments.contains("--check") {
    _ = makeQR("https://studio.example/pair#token=test")
    print("Verified local and HTTPS T3 identities and protocol v2. QR rendering OK. No credential issued.")
    exit(0)
}
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
app.activate(ignoringOtherApps:true)
let confirm = NSAlert()
confirm.messageText = "为 T3 Pocket 生成一次性配对码？"
confirm.informativeText = "请核对你的 cpolar 地址\n\(origin)\n\n扫码设备可读取会话并向 Studio 下达指令。请只用自己的手机扫码。"
if wantsUsage { confirm.informativeText += "\n\n允许此设备读取 Studio 用量和诊断信息。" }
if wantsFolders { confirm.informativeText += "\n\n允许设备读取 Studio 可访问的目录和文件，包括选目录和预览文件。" }
if wantsTerminal { confirm.informativeText += "\n\n此二维码还授予终端操作权限，允许手机在这台 Mac 上运行命令。" }
confirm.addButton(withTitle:"生成配对码")
confirm.addButton(withTitle:"取消")
guard confirm.runModal() == .alertFirstButtonReturn else { exit(0) }
let alert = NSAlert()
alert.messageText = "在 T3 Pocket 内扫码"
alert.informativeText = "确认地址后连接。二维码 5 分钟内有效，仅能使用一次。"
let qr = NSImageView(image:makeQR(origin+"/pair#token="+issue()))
qr.frame = NSRect(x:0,y:0,width:342,height:342)
qr.imageScaling = .scaleProportionallyUpOrDown
alert.accessoryView = qr
alert.addButton(withTitle:"关闭")
alert.window.sharingType = .none
DispatchQueue.main.asyncAfter(deadline:.now()+300) { NSApp.abortModal() }
alert.runModal()
