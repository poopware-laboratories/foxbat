// draw-svg.swift IN.svg SIZE OUT.png|OUT.rgba [MARGIN]      on a Mac
import AppKit
let a = CommandLine.arguments, size = Int(a[2])!
let img = NSImage(contentsOfFile: a[1])!
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: size*4, bitsPerPixel: 32)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let m = CGFloat(a.count > 4 ? Double(a[4])! : 0) * CGFloat(size)
let s = img.size, f = (CGFloat(size) - 2*m) / max(s.width, s.height)
img.draw(in: NSRect(x: (CGFloat(size)-s.width*f)/2, y: (CGFloat(size)-s.height*f)/2, width: s.width*f, height: s.height*f))
if a[3].hasSuffix(".rgba") { FileManager.default.createFile(atPath: a[3], contents: Data(bytes: rep.bitmapData!, count: size*size*4)) }
else { try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[3])) }
