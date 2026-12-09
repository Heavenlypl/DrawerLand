import AppKit
import CoreGraphics

let output = CommandLine.arguments[1]
let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
func ink(_ hex: UInt32, _ opacity: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: opacity)
}
func rect(_ x: CGFloat,_ y: CGFloat,_ w: CGFloat,_ h: CGFloat) -> CGRect {
    CGRect(x:x,y:y,width:w,height:h)
}
func render(_ pixels: Int) -> Data {
    let c = CGContext(data:nil,width:pixels,height:pixels,bitsPerComponent:8,bytesPerRow:0,space:colorSpace,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.scaleBy(x:CGFloat(pixels)/128,y:CGFloat(pixels)/128)
    func rounded(_ box: CGRect, _ radius: CGFloat, _ color: UInt32) {
        c.setFillColor(ink(color)); c.addPath(CGPath(roundedRect:box,cornerWidth:radius,cornerHeight:radius,transform:nil)); c.fillPath()
    }
    func poly(_ pts: [CGPoint], _ color: UInt32) {
        guard let first = pts.first else {return}
        c.setFillColor(ink(color)); c.move(to:first); for p in pts.dropFirst(){ c.addLine(to:p) }; c.closePath(); c.fillPath()
    }
    c.setFillColor(ink(0x102640,0.18)); c.fillEllipse(in:rect(9,8,110,15))
    rounded(rect(10,15,108,58),12,0x0C203A)
    rounded(rect(14,19,100,51),9,0x2662AF)
    rounded(rect(18,69,92,12),6,0x0D2444)
    rounded(rect(20,68,88,10),4,0x3D81CE)
    c.saveGState()
    let face = rect(15,21,98,43)
    c.addPath(CGPath(roundedRect:face,cornerWidth:8,cornerHeight:8,transform:nil)); c.clip()
    let gradient = CGGradient(colorsSpace:colorSpace,colors:[ink(0x5EAAEA),ink(0x2861B7)] as CFArray,locations:[0,1])!
    c.drawLinearGradient(gradient,start:CGPoint(x:15,y:60),end:CGPoint(x:44,y:21),options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
    c.restoreGState()
    rounded(rect(18,59,92,4),2,0xA1D4F6)
    rounded(rect(42,33,44,13),5,0x13325B)
    rounded(rect(46,37,36,6),3,0xF5D87D)
    rounded(rect(21,27,9,3),1.5,0xA4D7FF)
    rounded(rect(32,27,4,3),1.5,0xA4D7FF)
    // An original stack of documents, without a borrowed emblem or product logo.
    rounded(rect(29,70,72,37),6,0x102640)
    rounded(rect(31,72,68,33),5,0x8BBEE9)
    rounded(rect(37,76,58,39),6,0x1B3F6A)
    rounded(rect(39,78,54,35),5,0xF5F7F9)
    rounded(rect(46,102,40,4),2,0xE2B55D)
    rounded(rect(46,94,34,3),1.5,0x5990BB)
    rounded(rect(46,87,26,3),1.5,0x5990BB)
    return NSBitmapImageRep(cgImage:c.makeImage()!).representation(using:.png,properties:[:])!
}
for n in [16,32,128,256,512] {
    for s in [1,2] {
        let suffix = s==2 ? "@2x" : ""
        let name = "icon_\(n)x\(n)\(suffix).png"
        try render(n*s).write(to:URL(fileURLWithPath:output).appendingPathComponent(name))
    }
}

