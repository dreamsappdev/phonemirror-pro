import AppKit
import CoreImage
import CryptoKit
import Darwin

let home = FileManager.default.homeDirectoryForCurrentUser.path
let scrcpyPath = "\(home)/.local/scrcpy-bin/scrcpy"
let adbPath = "\(home)/.local/scrcpy-bin/adb"
let recDir = "\(home)/Movies/PhoneMirror"
let shotDir = "\(home)/Desktop/PhoneMirror-Shots"

func run(_ path: String, _ args: [String]) -> String {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: path)
    p.arguments = args
    let pipe = Pipe()
    p.standardOutput = pipe
    p.standardError = pipe
    do { try p.run() } catch { return "" }
    p.waitUntilExit()
    return String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
}

func runStatus(_ path: String, _ args: [String]) -> Int32 {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: path)
    p.arguments = args
    p.standardOutput = Pipe()
    p.standardError = Pipe()
    do { try p.run() } catch { return -1 }
    p.waitUntilExit()
    return p.terminationStatus
}

class AppDelegate: NSObject, NSApplicationDelegate, URLSessionDownloadDelegate {
    var window: NSWindow!
    var phonePopup = NSPopUpButton()
    var status = NSTextField(labelWithString: "Phone select karein, phir option dabayein. Mirror chalte hue bhi option badal sakte hain.")
    var proc: Process?
    var devices: [(String, String)] = []
    var lastRecording: String?
    var qrWindow: NSWindow?
    var qrTimer: Timer?
    var qrService = ""
    var qrPassword = ""
    var qrBusy = false
    var qrTries = 0
    var qrTriedAddrs: Set<String> = []
    var setupWindow: NSWindow?
    var setupStatus = NSTextField(labelWithString: "")
    var setupProgress = NSProgressIndicator()
    var setupRetry: NSButton?
    var setupSHA = ""

    func toolsReady() -> Bool {
        let fm = FileManager.default
        return fm.isExecutableFile(atPath: scrcpyPath) && fm.isExecutableFile(atPath: adbPath)
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        if toolsReady() {
            showMain()
        } else {
            showSetup()
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    func showMain() {
        if window != nil {
            window.makeKeyAndOrderFront(nil)
            return
        }
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 560),
            styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = "PhoneMirror Pro by DreamsAppDev"
        window.center()
        let v = NSView(frame: window.contentRect(forFrameRect: window.frame))
        window.contentView = v

        func label(_ t: String, _ y: CGFloat) -> NSTextField {
            let f = NSTextField(labelWithString: t)
            f.frame = NSRect(x: 20, y: y, width: 480, height: 20)
            f.font = .boldSystemFont(ofSize: 13)
            v.addSubview(f)
            return f
        }
        func button(_ t: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ action: Selector) -> NSButton {
            let b = NSButton(title: t, target: self, action: action)
            b.frame = NSRect(x: x, y: y, width: w, height: 32)
            b.bezelStyle = .rounded
            v.addSubview(b)
            return b
        }

        _ = label("Phone:", 515)
        phonePopup.frame = NSRect(x: 80, y: 510, width: 300, height: 28)
        v.addSubview(phonePopup)
        _ = button("Refresh", 395, 508, 105, #selector(refresh))
        _ = button("Pair QR Code", 20, 465, 155, #selector(pairQR))
        _ = button("Pair Code Se", 185, 465, 155, #selector(pairPhone))
        _ = button("Connect IP:port", 350, 465, 150, #selector(connectPhone))

        _ = label("Mirror:", 430)
        _ = button("Battery Save", 20, 395, 155, #selector(battery))
        _ = button("Normal", 185, 395, 155, #selector(normal))
        _ = button("Full Screen", 350, 395, 150, #selector(full))

        _ = label("Record (YouTube / Shorts):", 360)
        _ = button("YouTube 16:9", 20, 325, 155, #selector(yt))
        _ = button("YouTube + Mic", 185, 325, 155, #selector(ytMic))
        _ = button("Shorts 9:16", 350, 325, 150, #selector(shorts))
        _ = button("Shorts + Mic", 20, 285, 155, #selector(shortsMic))
        _ = button("Tutorial + Mic", 185, 285, 155, #selector(tutorial))
        _ = button("Sirf Record", 350, 285, 150, #selector(recordOnly))

        _ = label("Aur:", 250)
        _ = button("Screenshot", 20, 215, 155, #selector(shot))
        _ = button("Phone Camera", 185, 215, 155, #selector(camera))
        let stop = button("STOP", 350, 215, 150, #selector(stopAll))
        stop.contentTintColor = .systemRed
        _ = button("Recordings Kholain", 20, 170, 240, #selector(openRec))
        _ = button("Screenshots Kholain", 275, 170, 225, #selector(openShots))

        status.frame = NSRect(x: 20, y: 95, width: 480, height: 65)
        status.maximumNumberOfLines = 4
        status.lineBreakMode = .byWordWrapping
        status.textColor = .secondaryLabelColor
        v.addSubview(status)

        let hint = NSTextField(labelWithString: "USB cable se bhi ho jata hai: USB debugging ON karke cable lagayein, Refresh dabayein. Pairing nahi lagegi, phone charge bhi hoga. Mic wali recording mein awaz phone ke mic se aati hai, phone paas rakhein.")
        hint.frame = NSRect(x: 20, y: 35, width: 480, height: 50)
        hint.maximumNumberOfLines = 3
        hint.lineBreakMode = .byWordWrapping
        hint.font = .systemFont(ofSize: 11)
        hint.textColor = .tertiaryLabelColor
        v.addSubview(hint)

        let dev = NSButton(title: "Developed by DreamsAppDev  •  dreamsappdev.com", target: self, action: #selector(openDeveloperSite))
        dev.frame = NSRect(x: 20, y: 8, width: 480, height: 20)
        dev.isBordered = false
        dev.font = .systemFont(ofSize: 11)
        dev.contentTintColor = .secondaryLabelColor
        v.addSubview(dev)

        refresh()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }


    // MARK: - First-time setup: download required tools automatically

    func showSetup() {
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 300),
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        win.title = "PhoneMirror Pro by DreamsAppDev"
        win.center()
        let v = NSView(frame: win.contentRect(forFrameRect: win.frame))
        win.contentView = v

        let title = NSTextField(labelWithString: "Setting up PhoneMirror Pro")
        title.frame = NSRect(x: 30, y: 240, width: 400, height: 26)
        title.font = .boldSystemFont(ofSize: 17)
        title.alignment = .center
        v.addSubview(title)

        let sub = NSTextField(labelWithString: "Pehli dafa zaroori tools (scrcpy + adb) official GitHub se download ho rahe hain. Ye sirf aik dafa hoga, uske baad app khud khul jayegi.")
        sub.frame = NSRect(x: 30, y: 185, width: 400, height: 50)
        sub.maximumNumberOfLines = 3
        sub.lineBreakMode = .byWordWrapping
        sub.alignment = .center
        sub.textColor = .secondaryLabelColor
        v.addSubview(sub)

        setupProgress.frame = NSRect(x: 30, y: 150, width: 400, height: 20)
        setupProgress.style = .bar
        setupProgress.minValue = 0
        setupProgress.maxValue = 100
        setupProgress.doubleValue = 0
        v.addSubview(setupProgress)

        setupStatus.frame = NSRect(x: 30, y: 105, width: 400, height: 40)
        setupStatus.maximumNumberOfLines = 2
        setupStatus.lineBreakMode = .byWordWrapping
        setupStatus.alignment = .center
        setupStatus.textColor = .secondaryLabelColor
        v.addSubview(setupStatus)

        let retry = NSButton(title: "Dobara Try Karein", target: self, action: #selector(startSetup))
        retry.frame = NSRect(x: 160, y: 60, width: 140, height: 32)
        retry.bezelStyle = .rounded
        retry.isHidden = true
        v.addSubview(retry)
        setupRetry = retry

        let dev = NSTextField(labelWithString: "Developed by DreamsAppDev  \u{2022}  dreamsappdev.com")
        dev.frame = NSRect(x: 30, y: 18, width: 400, height: 20)
        dev.alignment = .center
        dev.font = .systemFont(ofSize: 11)
        dev.textColor = .tertiaryLabelColor
        v.addSubview(dev)

        setupWindow = win
        win.makeKeyAndOrderFront(nil)
        startSetup()
    }

    @objc func startSetup() {
        setupRetry?.isHidden = true
        setupProgress.doubleValue = 0
        setupStatus.stringValue = "Download shuru ho raha hai..."
        #if arch(arm64)
        let file = "scrcpy-macos-aarch64-v5.1.tar.gz"
        setupSHA = "7b7a3323ab4936bcfee60b4312c58406a8367339f528f5d3a0b871798a8eaa26"
        #else
        let file = "scrcpy-macos-x86_64-v5.1.tar.gz"
        setupSHA = "54a6b3184c72d6fb1a0dda7cb1f38cc6c83ea76f1d8d5ff221fe1a6870a2af93"
        #endif
        guard let url = URL(string: "https://github.com/Genymobile/scrcpy/releases/download/v5.1/\(file)") else {
            setupFailed("Download link nahi bana.")
            return
        }
        let session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
        session.downloadTask(with: url).resume()
    }

    func setupFailed(_ msg: String) {
        DispatchQueue.main.async {
            self.setupStatus.stringValue = msg + " Internet check karke dobara try karein."
            self.setupRetry?.isHidden = false
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let pct = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite) * 100
        DispatchQueue.main.async {
            self.setupProgress.doubleValue = pct
            self.setupStatus.stringValue = "Download ho raha hai... \(Int(pct))%"
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("phonemirror-scrcpy.tar.gz")
        try? FileManager.default.removeItem(at: tmp)
        do {
            try FileManager.default.copyItem(at: location, to: tmp)
        } catch {
            setupFailed("Download save nahi hua.")
            return
        }
        DispatchQueue.main.async {
            self.setupProgress.doubleValue = 100
            self.setupStatus.stringValue = "Download ho gaya. Install ho raha hai..."
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            // File ki jaanch (checksum)
            guard let data = try? Data(contentsOf: tmp) else {
                self.setupFailed("Download file parhi nahi gayi.")
                return
            }
            let hex = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            if hex != self.setupSHA {
                self.setupFailed("File ki jaanch fail ho gayi.")
                return
            }
            let dir = "\(home)/.local/scrcpy-bin"
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            let code = runStatus("/usr/bin/tar", ["xzf", tmp.path, "-C", dir, "--strip-components=1"])
            if code != 0 {
                self.setupFailed("Install fail ho gaya.")
                return
            }
            for tool in [scrcpyPath, adbPath] {
                try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tool)
            }
            _ = runStatus("/usr/bin/xattr", ["-dr", "com.apple.quarantine", dir])
            if self.toolsReady() {
                DispatchQueue.main.async {
                    self.setupStatus.stringValue = "Setup ho gaya!"
                    self.setupWindow?.close()
                    self.setupWindow = nil
                    self.showMain()
                }
            } else {
                self.setupFailed("Tools install nahi hue.")
            }
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error = error {
            setupFailed("Download fail: \(error.localizedDescription)")
        }
    }

    @objc func openDeveloperSite() {
        if let url = URL(string: "https://dreamsappdev.com") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc func refresh() {
        var found: [(String, String)] = []
        let out = run(adbPath, ["devices"])
        for line in out.split(separator: "\n") {
            let parts = line.split(separator: "\t")
            if parts.count == 2 && parts[1] == "device" {
                let serial = String(parts[0])
                let model = run(adbPath, ["-s", serial, "shell", "getprop", "ro.product.model"])
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let name = model.isEmpty ? "Phone" : model
                // Same phone do tareeqon se aaye to IP wala rakho, mDNS wala chhoro.
                // Sirf mDNS wala ho (phone restart ke baad) to wohi rakho.
                if let idx = found.firstIndex(where: { $0.0.hasPrefix(name) }) {
                    if found[idx].1.contains("_adb-tls") && !serial.contains("_adb-tls") {
                        found[idx] = ("\(name) (\(serial))", serial)
                    }
                } else {
                    found.append(("\(name) (\(serial))", serial))
                }
            }
        }
        devices = found
        phonePopup.removeAllItems()
        if devices.isEmpty {
            phonePopup.addItem(withTitle: "Koi phone connected nahi")
        } else {
            phonePopup.addItems(withTitles: devices.map { $0.0 })
        }
    }

    var serial: String? {
        let i = phonePopup.indexOfSelectedItem
        return (i >= 0 && i < devices.count) ? devices[i].1 : nil
    }

    func ask(_ title: String, _ fields: [(String, String)]) -> [String]? {
        let alert = NSAlert()
        alert.messageText = title
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Cancel")
        let box = NSView(frame: NSRect(x: 0, y: 0, width: 340, height: CGFloat(fields.count * 52)))
        var inputs: [NSTextField] = []
        for (i, field) in fields.enumerated() {
            let y = CGFloat((fields.count - 1 - i) * 52)
            let lab = NSTextField(labelWithString: field.0)
            lab.frame = NSRect(x: 0, y: y + 28, width: 340, height: 18)
            lab.font = .systemFont(ofSize: 11)
            box.addSubview(lab)
            let input = NSTextField(frame: NSRect(x: 0, y: y, width: 340, height: 24))
            input.placeholderString = field.1
            box.addSubview(input)
            inputs.append(input)
        }
        alert.accessoryView = box
        if alert.runModal() != .alertFirstButtonReturn { return nil }
        return inputs.map { $0.stringValue.trimmingCharacters(in: .whitespaces) }
    }

    func randomHex(_ n: Int) -> String {
        return (0..<n).map { _ in String(format: "%x", Int.random(in: 0...15)) }.joined()
    }

    @objc func pairQR() {
        qrService = "adb-" + randomHex(10)
        qrPassword = randomHex(12)
        qrTries = 0
        qrBusy = false
        qrTriedAddrs = []
        let text = "WIFI:T:ADB;S:\(qrService);P:\(qrPassword);;"
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else {
            status.stringValue = "QR nahi bana. Pair Code Se wala tareeqa istemal karein."
            return
        }
        filter.setValue(Data(text.utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let ci = filter.outputImage else {
            status.stringValue = "QR nahi bana. Pair Code Se wala tareeqa istemal karein."
            return
        }
        let scaled = ci.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        guard let cg = CIContext().createCGImage(scaled, from: scaled.extent) else {
            status.stringValue = "QR nahi bana. Pair Code Se wala tareeqa istemal karein."
            return
        }
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 470),
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        win.title = "QR Code Se Pair Karein"
        win.center()
        let v = NSView(frame: win.contentRect(forFrameRect: win.frame))
        win.contentView = v
        let img = NSImageView(frame: NSRect(x: 40, y: 150, width: 280, height: 280))
        img.image = NSImage(cgImage: cg, size: NSSize(width: 280, height: 280))
        img.imageScaling = .scaleProportionallyUpOrDown
        v.addSubview(img)
        let lab = NSTextField(labelWithString: "Phone par: Developer options > Wireless debugging > Pair device with QR code. Phir ye QR scan karein. Phone aur Mac aik hi WiFi par hon. Scan ke baad khud pair ho jayega, intezar karein.")
        lab.frame = NSRect(x: 20, y: 55, width: 320, height: 85)
        lab.maximumNumberOfLines = 5
        lab.lineBreakMode = .byWordWrapping
        lab.alignment = .center
        v.addSubview(lab)
        let cancel = NSButton(title: "Cancel", target: self, action: #selector(cancelQR))
        cancel.frame = NSRect(x: 130, y: 15, width: 100, height: 30)
        cancel.bezelStyle = .rounded
        v.addSubview(cancel)
        qrWindow = win
        win.makeKeyAndOrderFront(nil)
        status.stringValue = "QR khul gaya hai. Phone se scan karein."
        qrTimer?.invalidate()
        qrTimer = Timer.scheduledTimer(timeInterval: 2.0, target: self, selector: #selector(qrTick), userInfo: nil, repeats: true)
    }

    @objc func cancelQR() {
        qrTimer?.invalidate()
        qrTimer = nil
        qrWindow?.close()
        qrWindow = nil
        status.stringValue = "QR pairing band kar di."
    }

    @objc func qrTick() {
        if qrBusy { return }
        qrTries += 1
        if qrTries > 45 {
            cancelQR()
            status.stringValue = "QR se phone nahi mila. Dono aik hi WiFi par hon aur QR scan ho gaya ho. Pair Code Se wala tareeqa try karein."
            return
        }
        qrBusy = true
        let svc = qrService
        let pass = qrPassword
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let out = run(adbPath, ["mdns", "services"])
            var addrs: [String] = []
            for line in out.split(separator: "\n") {
                if line.contains("adb-tls-pairing") {
                    let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
                    if let last = parts.last {
                        let addr = String(last)
                        if line.contains(svc) {
                            addrs.insert(addr, at: 0)
                        } else {
                            addrs.append(addr)
                        }
                    }
                }
            }
            var paired = false
            for addr in addrs {
                let already = DispatchQueue.main.sync { self.qrTriedAddrs.contains(addr) }
                if already { continue }
                DispatchQueue.main.sync { _ = self.qrTriedAddrs.insert(addr) }
                let pairOut = run(adbPath, ["pair", addr, pass])
                if pairOut.contains("Successfully paired") {
                    paired = true
                    break
                }
            }
            DispatchQueue.main.async {
                self.qrBusy = false
                if paired {
                    self.qrTimer?.invalidate()
                    self.qrTimer = nil
                    self.qrWindow?.close()
                    self.qrWindow = nil
                    self.finishQRPair()
                }
            }
        }
    }

    func finishQRPair() {
        refresh()
        if !devices.isEmpty {
            status.stringValue = "QR se pair aur connect ho gaya. Phone list mein aa gaya hai, option dabayein."
            return
        }
        // Khud connect try karein (mDNS connect service)
        let out = run(adbPath, ["mdns", "services"])
        for line in out.split(separator: "\n") {
            if line.contains("adb-tls-connect") {
                let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
                if let last = parts.last {
                    _ = run(adbPath, ["connect", String(last)])
                }
            }
        }
        refresh()
        if !devices.isEmpty {
            status.stringValue = "QR se pair aur connect ho gaya. Phone list mein aa gaya hai, option dabayein."
            return
        }
        // Phir bhi na ho to connect wala IP:port maangein (pairing port se alag hota hai)
        guard let vals = ask("Pair ho gaya, ab connect karein", [
            ("Connect IP:port (Wireless debugging ki main screen se)", "192.168.1.5:36187")
        ]), !vals[0].isEmpty else {
            status.stringValue = "QR se pair ho gaya. Ab Connect IP:port dabaa kar main screen wala IP:port likhein."
            return
        }
        let connOut = run(adbPath, ["connect", vals[0]])
        refresh()
        status.stringValue = connOut.contains("connected")
            ? "QR se pair aur connect ho gaya. Phone list mein aa gaya hai, option dabayein."
            : "Pair ho gaya, connect nahi hua: \(connOut.trimmingCharacters(in: .whitespacesAndNewlines))"
    }

    @objc func pairPhone() {
        guard let vals = ask("Naya phone pair karein", [
            ("Pairing IP:port (Pair device with pairing code wali screen se)", "192.168.1.5:46337"),
            ("6-digit pairing code", "123456"),
            ("Connect IP:port (Wireless debugging ki main screen se)", "192.168.1.5:36187")
        ]) else { return }
        if vals[0].isEmpty || vals[1].isEmpty {
            status.stringValue = "Pairing IP:port aur code dono likhein."
            return
        }
        let pairOut = run(adbPath, ["pair", vals[0], vals[1]])
        if !pairOut.contains("Successfully paired") {
            status.stringValue = "Pair nahi hua: \(pairOut.trimmingCharacters(in: .whitespacesAndNewlines))"
            return
        }
        if vals[2].isEmpty {
            status.stringValue = "Pair ho gaya. Ab Connect IP:port dabaa kar connect wala IP:port likhein."
            return
        }
        let connOut = run(adbPath, ["connect", vals[2]])
        refresh()
        status.stringValue = connOut.contains("connected")
            ? "Pair aur connect ho gaya. Phone list mein aa gaya hai, option dabayein."
            : "Pair ho gaya, connect nahi hua: \(connOut.trimmingCharacters(in: .whitespacesAndNewlines))"
    }

    @objc func connectPhone() {
        guard let vals = ask("Phone connect karein", [
            ("Connect IP:port (Wireless debugging ki main screen se)", "192.168.1.5:36187")
        ]) else { return }
        if vals[0].isEmpty { return }
        let out = run(adbPath, ["connect", vals[0]])
        refresh()
        status.stringValue = out.contains("connected")
            ? "Connect ho gaya. Phone list mein aa gaya hai, option dabayein."
            : "Connect nahi hua: \(out.trimmingCharacters(in: .whitespacesAndNewlines))"
    }

    func stamp() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f.string(from: Date())
    }

    func crop(_ ratio: String, _ serial: String) -> [String] {
        let out = run(adbPath, ["-s", serial, "shell", "wm", "size"])
        let nums = out.components(separatedBy: CharacterSet.decimalDigits.inverted).filter { !$0.isEmpty }
        guard nums.count >= 2, let w = Int(nums[nums.count - 2]), let h = Int(nums[nums.count - 1]) else { return [] }
        var cw = w
        var ch = h
        if ratio == "16:9" {
            cw = w
            ch = w * 9 / 16
            if ch > h { ch = h; cw = h * 16 / 9 }
        } else {
            ch = h
            cw = h * 9 / 16
            if cw > w { cw = w; ch = w * 16 / 9 }
        }
        cw = cw / 2 * 2
        ch = ch / 2 * 2
        return ["--crop=\(cw):\(ch):\((w - cw) / 2):\((h - ch) / 2)"]
    }

    func start(_ extra: [String], _ msg: String) {
        guard let s = serial else {
            status.stringValue = "Pehle phone connect karein, phir Refresh dabayein."
            return
        }
        stopProc()
        let p = Process()
        p.executableURL = URL(fileURLWithPath: scrcpyPath)
        p.arguments = ["-s", s, "--stay-awake"] + extra
        p.terminationHandler = { [weak self] done in
            DispatchQueue.main.async {
                guard let self = self, self.proc === done else { return }
                self.proc = nil
                if done.terminationStatus != 0 {
                    self.status.stringValue = "Mirror band ho gaya ya error aaya. Phone unlock aur Wireless debugging ON check kar ke Refresh dabayein, phir dobara option dabayein."
                }
            }
        }
        do {
            try p.run()
            proc = p
            status.stringValue = msg
        } catch {
            status.stringValue = "scrcpy nahi chala. Pehle purana PhoneMirror tool aik dafa chala lein."
        }
    }

    // Recording ki file sahi band ho, is liye pehle SIGINT (Ctrl+C wala tareeqa)
    // bhejo aur band honay ka intezar karo. Seedha kill karne se mp4 kharab ho sakti hai.
    func stopProc() {
        guard let p = proc, p.isRunning else { proc = nil; return }
        kill(p.processIdentifier, SIGINT)
        var waited = 0
        while p.isRunning && waited < 40 {
            Thread.sleep(forTimeInterval: 0.1)
            waited += 1
        }
        if p.isRunning { p.terminate() }
        proc = nil
    }

    func rec(_ name: String) -> [String] {
        try? FileManager.default.createDirectory(atPath: recDir, withIntermediateDirectories: true)
        let file = "\(recDir)/\(name)-\(stamp()).mp4"
        lastRecording = file
        return ["--max-size=1920", "--video-bit-rate=16M", "--max-fps=60", "--record=\(file)"]
    }

    @objc func battery() { lastRecording = nil; start(["--turn-screen-off"], "Battery Save mirror chal raha hai. Phone screen band, Mac par control.") }
    @objc func normal() { lastRecording = nil; start([], "Normal mirror chal raha hai.") }
    @objc func full() { lastRecording = nil; start(["--turn-screen-off", "--fullscreen"], "Full screen mirror. Wapas: Option+F.") }
    @objc func yt() { guard let s = serial else { return start([], "") }; start(["--turn-screen-off"] + crop("16:9", s) + rec("youtube"), "YouTube 16:9 recording chal rahi hai. Band: STOP dabayein, file Movies/PhoneMirror mein save hogi.") }
    @objc func ytMic() { guard let s = serial else { return start([], "") }; start(["--turn-screen-off"] + crop("16:9", s) + ["--audio-source=mic"] + rec("youtube-mic"), "YouTube recording, phone ke mic ki awaz ke saath. Phone paas rakhein.") }
    @objc func shorts() { guard let s = serial else { return start([], "") }; start(["--turn-screen-off"] + crop("9:16", s) + rec("shorts"), "Shorts/Reels 9:16 recording chal rahi hai.") }
    @objc func shortsMic() { guard let s = serial else { return start([], "") }; start(["--turn-screen-off"] + crop("9:16", s) + ["--audio-source=mic"] + rec("shorts-mic"), "Shorts recording, phone ke mic ki awaz ke saath. Phone paas rakhein.") }
    @objc func tutorial() { start(["--show-touches", "--audio-source=mic"] + rec("tutorial"), "Tutorial recording: tap ke nishan nazar aayenge, awaz phone ke mic se.") }
    @objc func recordOnly() { start(["--turn-screen-off", "--no-window"] + rec("record"), "Sirf recording ho rahi hai, window nahi khulegi. Band: STOP.") }
    @objc func camera() { lastRecording = nil; start(["--video-source=camera", "--camera-facing=back"], "Phone ka back camera Mac par hai.") }

    @objc func shot() {
        guard let s = serial else { status.stringValue = "Pehle phone connect karein."; return }
        try? FileManager.default.createDirectory(atPath: shotDir, withIntermediateDirectories: true)
        let file = "\(shotDir)/shot-\(stamp()).png"
        let p = Process()
        p.executableURL = URL(fileURLWithPath: adbPath)
        p.arguments = ["-s", s, "exec-out", "screencap", "-p"]
        FileManager.default.createFile(atPath: file, contents: nil)
        p.standardOutput = FileHandle(forWritingAtPath: file)
        try? p.run()
        p.waitUntilExit()
        status.stringValue = "Screenshot save ho gaya: Desktop/PhoneMirror-Shots"
    }

    @objc func openRec() {
        try? FileManager.default.createDirectory(atPath: recDir, withIntermediateDirectories: true)
        NSWorkspace.shared.open(URL(fileURLWithPath: recDir))
    }
    @objc func openShots() {
        try? FileManager.default.createDirectory(atPath: shotDir, withIntermediateDirectories: true)
        NSWorkspace.shared.open(URL(fileURLWithPath: shotDir))
    }

    @objc func stopAll() {
        let wasRecording = lastRecording
        stopProc()
        if let file = wasRecording {
            let attrs = try? FileManager.default.attributesOfItem(atPath: file)
            let size = (attrs?[.size] as? NSNumber)?.doubleValue ?? 0
            let name = (file as NSString).lastPathComponent
            if size > 0 {
                status.stringValue = "Recording save ho gayi: \(name) (\(String(format: "%.1f", size / 1048576)) MB), Movies/PhoneMirror mein. Recordings Kholain dabayein."
            } else {
                status.stringValue = "Recording file khaali hai, kuch record nahi hua. Phone unlock kar ke dobara try karein."
            }
            lastRecording = nil
        } else {
            status.stringValue = "Band kar diya."
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool {
        stopProc()
        return true
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
