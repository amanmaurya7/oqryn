import Foundation
import PDFKit
import Vision
import AppKit

enum DocumentParser {
    static func parse(_ url: URL) throws -> [(String,String)] {
        let ext = url.pathExtension.lowercased()
        var sections: [(String,String)] = []
        if ext == "pdf" {
            guard let pdf = PDFDocument(url:url) else { throw StorageError.emptyFile }
            for index in 0..<pdf.pageCount {
                guard let page = pdf.page(at:index) else { continue }
                var text = page.string ?? ""
                if text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {
                    let bounds = page.bounds(for:.mediaBox)
                    let scale = min(2, 2200 / max(bounds.width,bounds.height,1))
                    let image = page.thumbnail(of:NSSize(width:bounds.width*scale,height:bounds.height*scale),for:.mediaBox)
                    var rect = NSRect(origin:.zero,size:image.size)
                    if let cg = image.cgImage(forProposedRect:&rect,context:nil,hints:nil) {
                        let request = VNRecognizeTextRequest()
                        request.recognitionLevel = .accurate
                        try VNImageRequestHandler(cgImage:cg).perform([request])
                        text = request.results?.compactMap { $0.topCandidates(1).first?.string }.joined(separator:"\n") ?? ""
                    }
                }
                sections.append(("Page \(index+1)",text))
            }
        } else if ext == "docx" {
            let process = Process()
            process.executableURL = URL(fileURLWithPath:"/usr/bin/unzip")
            process.arguments = ["-p",url.path,"word/document.xml"]
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { throw StorageError.emptyFile }
            let delegate = WordXML()
            let parser = XMLParser(data:data)
            parser.delegate = delegate
            guard parser.parse() else { throw StorageError.emptyFile }
            sections = [("Document",delegate.text)]
        } else {
            let data = try Data(contentsOf:url)
            guard let value = String(data:data,encoding:.utf8) ?? String(data:data,encoding:.utf16) else { throw StorageError.emptyFile }
            if ext == "md" || ext == "markdown" {
                var heading = "Introduction"
                var buffer: [String] = []
                for line in value.components(separatedBy:.newlines) {
                    if line.hasPrefix("#") {
                        sections.append((heading,buffer.joined(separator:"\n")))
                        heading = line.trimmingCharacters(in:CharacterSet(charactersIn:"# "))
                        buffer = []
                    }
                    buffer.append(line)
                }
                sections.append((heading,buffer.joined(separator:"\n")))
            } else { sections = [("Text",value)] }
        }
        var result: [(String,String)] = []
        for (location, text) in sections {
            let chars = Array(text)
            var offset = 0
            var part = 1
            while offset < chars.count {
                let end = min(offset+2000,chars.count)
                let chunk = String(chars[offset..<end]).trimmingCharacters(in:.whitespacesAndNewlines)
                if !chunk.isEmpty { result.append(("\(location) / excerpt \(part)",chunk)) }
                if end == chars.count { break }
                offset = max(offset+1,end-240)
                part += 1
            }
        }
        return result
    }
}

private final class WordXML: NSObject, XMLParserDelegate {
    var text = ""
    var inside = false
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String:String]) {
        if elementName == "w:t" { inside = true }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { if inside { text += string } }
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if elementName == "w:t" { inside = false }
        if elementName == "w:p" { text += "\n" }
    }
}
