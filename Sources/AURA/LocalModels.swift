import Foundation

struct LocalModel: Identifiable, Hashable {
    let id: String
    let name: String
    let detail: String
    let downloadSize: String
    let vision: Bool
    let thinking: Bool

    static let recommended = [
        LocalModel(id:"qwen3.5:4b-q4_K_M",name:"Qwen 3.5 4B",detail:"Balanced everyday chat, documents and coding",downloadSize:"3.3 GB",vision:true,thinking:true),
        LocalModel(id:"qwen3.5:2b-q4_K_M",name:"Qwen 3.5 2B",detail:"Fast responses with lower memory use",downloadSize:"~2 GB",vision:true,thinking:true),
        LocalModel(id:"qwen3.5:9b-q4_K_M",name:"Qwen 3.5 9B",detail:"More capacity for complex questions and reasoning",downloadSize:"~6.6 GB",vision:true,thinking:true),
        LocalModel(id:"qwen2.5-coder:7b-instruct-q4_K_M",name:"Qwen 2.5 Coder 7B",detail:"Specialized for programming and debugging",downloadSize:"4.7 GB",vision:false,thinking:false)
    ]

    static func canonicalTag(_ raw: String) -> String {
        let tag = raw.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !tag.isEmpty else { return "" }
        return tag.split(separator:"/").last?.contains(":") == true ? tag : tag+":latest"
    }

    static func named(_ tag: String) -> LocalModel {
        recommended.first(where: {$0.id == tag}) ?? LocalModel(
            id:tag,name:tag,detail:"Locally installed Ollama model",downloadSize:"",vision:false,thinking:false)
    }

    static func catalog(installed: Set<String>) -> [LocalModel] {
        let extra = installed.subtracting(recommended.map(\.id)).sorted()
        return recommended + extra.map(named)
    }

    // Read just the manifest paths. No server or model needs to be loaded to
    // show the installed library in the picker.
    static func installed(in directory: String) -> Set<String> {
        let manager = FileManager.default
        var tags = Set<String>()
        for folder in ["manifests","manifests-v2"] {
            let root = URL(fileURLWithPath:directory).appendingPathComponent(folder,isDirectory:true)
            guard let entries = manager.enumerator(at:root,includingPropertiesForKeys:[.isRegularFileKey],options:[.skipsHiddenFiles]) else { continue }
            for case let file as URL in entries {
                guard (try? file.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile) == true else { continue }
                let rootPath = root.resolvingSymlinksInPath().pathComponents
                let path = file.resolvingSymlinksInPath().pathComponents
                guard path.starts(with:rootPath) else { continue }
                let relative = Array(path.dropFirst(rootPath.count))
                guard relative.count >= 4 else { continue }
                let registry = relative[0]
                var name = Array(relative.dropLast().dropFirst())
                if registry == "registry.ollama.ai" {
                    if name.first == "library" { name.removeFirst() }
                } else { name.insert(registry,at:0) }
                guard !name.isEmpty, let tag = relative.last else { continue }
                tags.insert(name.joined(separator:"/")+":"+tag)
            }
        }
        return tags
    }
}
