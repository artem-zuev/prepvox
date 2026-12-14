import AppKit
import SwiftUI

let blueTop = Color(red: 0x1E / 255, green: 0x73 / 255, blue: 0xE8 / 255)
let blueBottom = Color(red: 0x0E / 255, green: 0x47 / 255, blue: 0xA8 / 255)

func roundedRect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, radius: CGFloat, style: RoundedCornerStyle = .circular) -> Path {
    Path(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerRadius: radius, style: style)
}

let icon = Canvas { context, _ in
    context.fill(
        roundedRect(100, 100, 824, 824, radius: 185.4, style: .continuous),
        with: .linearGradient(Gradient(colors: [blueTop, blueBottom]), startPoint: CGPoint(x: 100, y: 100), endPoint: CGPoint(x: 924, y: 924))
    )
    context.drawLayer { letter in
        letter.fill(roundedRect(256, 192, 128, 640, radius: 64), with: .color(.white))
        letter.fill(roundedRect(256, 192, 512, 448, radius: 208), with: .color(.white))
        letter.fill(Path(CGRect(x: 320, y: 192, width: 144, height: 208)), with: .color(.white))
        letter.blendMode = .destinationOut
        letter.fill(roundedRect(384, 320, 256, 192, radius: 96), with: .color(.black))
        letter.fill(Path { tail in
            tail.addLines([CGPoint(x: 448, y: 470), CGPoint(x: 448, y: 576), CGPoint(x: 544, y: 490)])
            tail.closeSubpath()
        }, with: .color(.black))
    }
}
.frame(width: 1024, height: 1024)

let iconset = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

try MainActor.assumeIsolated {
    for points in [16, 32, 128, 256, 512] {
        for scale in [1, 2] {
            let renderer = ImageRenderer(content: icon)
            renderer.scale = CGFloat(points * scale) / 1024
            let suffix = scale == 2 ? "@2x" : ""
            let png = NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])!
            try png.write(to: iconset.appendingPathComponent("icon_\(points)x\(points)\(suffix).png"))
        }
    }
}
