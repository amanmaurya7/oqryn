import Foundation

@main enum ModelCatalogTests {
    static func main() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at:root) }
        let tags = [
            "manifests/registry.ollama.ai/library/qwen3.5/4b-q4_K_M",
            "manifests/registry.ollama.ai/library/qwen3.5/9b-q4_K_M",
            "manifests-v2/registry.ollama.ai/team/custom/latest"
        ]
        for tag in tags {
            let file = root.appendingPathComponent(tag)
            try fm.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true)
            try "{}".write(to:file,atomically:true,encoding:.utf8)
        }
        let installed = LocalModel.installed(in:root.path)
        precondition(installed == Set(["qwen3.5:4b-q4_K_M","qwen3.5:9b-q4_K_M","team/custom:latest"]))
        let catalog = LocalModel.catalog(installed:installed)
        precondition(catalog.count == LocalModel.recommended.count+1)
        precondition(catalog.last?.id == "team/custom:latest")
        precondition(LocalModel.canonicalTag(" gemma3 ") == "gemma3:latest")
        precondition(LocalModel.canonicalTag("registry:5000/team/model:4b") == "registry:5000/team/model:4b")
        precondition(LocalModel.canonicalTag("") == "")
        print("PASS: installed models, recommended options, custom model tags, canonical tags")
    }
}
