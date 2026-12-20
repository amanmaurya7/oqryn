import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

@main enum IconGenerator {
    static func main() throws {
        guard CommandLine.arguments.count == 2 else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        let output = URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
        let representations: [(Int, String)] = [
            (16,"icp4"),(32,"icp5"),(64,"icp6"),(128,"ic07"),
            (256,"ic08"),(512,"ic09"),(1024,"ic10")
        ]
        var chunks = Data()
        for (size,type) in representations {
            let png = render(size:size)
            chunks.append(Data(type.utf8))
            chunks.append(bigEndian(UInt32(png.count+8)))
            chunks.append(png)
            if size == 512 { try png.write(to:output.appendingPathComponent("Oqryn.png")) }
        }
        var icon = Data("icns".utf8)
        icon.append(bigEndian(UInt32(chunks.count+8)))
        icon.append(chunks)
        try icon.write(to:output.appendingPathComponent("Oqryn.icns"))
    }

    private static func bigEndian(_ number: UInt32) -> Data {
        var value = number.bigEndian
        return withUnsafeBytes(of:&value) { Data($0) }
    }

    private static func render(size: Int) -> Data {
        let space = CGColorSpace(name:CGColorSpace.sRGB)!
        let ctx = CGContext(data:nil,width:size,height:size,bitsPerComponent:8,
                            bytesPerRow:size*4,space:space,
                            bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        let scale = CGFloat(size)/1024
        ctx.scaleBy(x:scale,y:scale)
        let tile = CGPath(roundedRect:CGRect(x:76,y:76,width:872,height:872),
                          cornerWidth:196,cornerHeight:196,transform:nil)
        ctx.saveGState()
        ctx.setShadow(offset:CGSize(width:0,height:-10),blur:22,
                      color:CGColor(red:0.22,green:0.09,blue:0.07,alpha:0.22))
        ctx.setFillColor(CGColor(red:0.60,green:0.27,blue:0.19,alpha:1))
        ctx.addPath(tile)
        ctx.fillPath()
        ctx.restoreGState()
        ctx.addPath(tile)
        ctx.clip()
        let colors = [
            CGColor(red:0.77,green:0.40,blue:0.29,alpha:1),
            CGColor(red:0.49,green:0.20,blue:0.15,alpha:1)
        ]
        let gradient = CGGradient(colorsSpace:space,colors:colors as CFArray,locations:[0,1])!
        ctx.drawLinearGradient(gradient,start:CGPoint(x:170,y:960),
                               end:CGPoint(x:920,y:80),options:[])
        let rim = CGPath(roundedRect:CGRect(x:84,y:84,width:856,height:856),
                         cornerWidth:188,cornerHeight:188,transform:nil)
        ctx.setStrokeColor(CGColor(red:0.99,green:0.88,blue:0.78,alpha:0.25))
        ctx.setLineWidth(5)
        ctx.addPath(rim)
        ctx.strokePath()

        // The monogram uses top-down coordinates to match SwiftUI.
        ctx.saveGState()
        ctx.translateBy(x:512,y:514)
        ctx.scaleBy(x:1,y:-1)
        let markSize: CGFloat = 632
        ctx.addPath(OqrynLogo.path(in:CGRect(x:-markSize/2,y:-markSize/2,
                                          width:markSize,height:markSize)))
        ctx.setStrokeColor(CGColor(red:1.0,green:0.958,blue:0.891,alpha:1))
        ctx.setLineWidth(markSize*OqrynLogo.strokeWidth)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.strokePath()
        ctx.restoreGState()

        let bytes = NSMutableData()
        let destination = CGImageDestinationCreateWithData(bytes,UTType.png.identifier as CFString,1,nil)!
        CGImageDestinationAddImage(destination,ctx.makeImage()!,nil)
        CGImageDestinationFinalize(destination)
        return bytes as Data
    }
}
