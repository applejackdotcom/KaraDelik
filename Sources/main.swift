import AppKit
import SwiftUI

if CommandLine.arguments.count > 2, CommandLine.arguments[1] == "--snapshot" {
    // README görseli: KaraDelik --snapshot cikti.png
    let model = HoleModel()
    model.total = 42
    model.phase = 2.1
    let view = HoleRootView(model: model)
        .padding(30)
        .background(LinearGradient(colors: [Color(red: 0.1, green: 0.11, blue: 0.2), Color(red: 0.03, green: 0.03, blue: 0.07)],
                                   startPoint: .top, endPoint: .bottom))
    MainActor.assumeIsolated {
        let r = ImageRenderer(content: view)
        r.scale = 2
        if let cg = r.cgImage {
            let rep = NSBitmapImageRep(cgImage: cg)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
        }
    }
    exit(0)
}

if CommandLine.arguments.count > 1, CommandLine.arguments[1].hasPrefix("--") {
    CLI.run(CommandLine.arguments)
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
