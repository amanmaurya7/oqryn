import Foundation
import Security

enum Provider: String, CaseIterable, Identifiable {
    case local = "Ollama · Local", openAI = "OpenAI compatible", anthropic = "Anthropic", gemini = "Gemini"
    var id: String { rawValue }
    var endpoint: String {
        switch self {
        case .local: return "http://127.0.0.1:11435"
        case .openAI: return "https://api.openai.com/v1"
        case .anthropic: return "https://api.anthropic.com/v1"
        case .gemini: return "https://generativelanguage.googleapis.com/v1beta"
        }
    }
    var defaultModel: String {
        switch self {
        case .local: return "qwen3.5:4b-q4_K_M"
        case .openAI: return "gpt-4.1-mini"
        case .anthropic: return "claude-sonnet-4-6"
        case .gemini: return "gemini-2.5-flash"
        }
    }
}
enum InferenceError: LocalizedError {
    case message(String)
    var errorDescription: String? { if case .message(let value) = self { return value }; return nil }
}
struct PromptMessage {
    let role: String
    let content: String
    var images: [String] = []
}
struct InferenceConfig {
    let provider: Provider
    let model: String
    let endpoint: String
    let key: String
    let context: Int
    let lowMemory: Bool
    let thinking: Bool
}
struct StreamResult {
    var input = 0
    var output = 0
}
enum Keychain {
    private static func query(_ provider: Provider) -> [String:Any] {
        [kSecClass as String:kSecClassGenericPassword, kSecAttrService as String:"com.aura.private-assistant", kSecAttrAccount as String:provider.rawValue]
    }
    static func get(_ provider: Provider) -> String {
        var q = query(provider)
        q[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary,&result) == errSecSuccess, let data = result as? Data else { return "" }
        return String(decoding:data,as:UTF8.self)
    }
    static func set(_ key: String, provider: Provider) throws {
        let q = query(provider)
        SecItemDelete(q as CFDictionary)
        guard !key.isEmpty else { return }
        var item = q
        item[kSecValueData as String] = Data(key.utf8)
        guard SecItemAdd(item as CFDictionary,nil) == errSecSuccess else { throw InferenceError.message("Keychain could not save this API key.") }
    }
}

@MainActor final class Engine: ObservableObject {
    @Published var status = "Sleeping"
    @Published private(set) var installedModels: Set<String> = []
    @Published private(set) var runningModels: Set<String> = []
    var loaded: Bool { !runningModels.isEmpty }
    @Published var progress = ""
    private var process: Process?
    private var idleTask: Task<Void,Never>?
    static let endpoint = "http://127.0.0.1:11435"
    var modelDirectory: String { didSet { scanModels() } }
    var binary: String
    init(modelDirectory: String, binary: String) {
        self.modelDirectory = modelDirectory; self.binary = binary
        scanModels()
    }
    func scanModels() { installedModels = LocalModel.installed(in:modelDirectory) }
    private func request(_ path: String, body: [String:Any]? = nil) async throws -> Data {
        var request = URLRequest(url:URL(string:Self.endpoint+path)!)
        request.timeoutInterval = 3
        if let body {
            request.httpMethod = "POST"
            request.setValue("application/json",forHTTPHeaderField:"Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject:body)
        }
        let (data,response) = try await URLSession.shared.data(for:request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw InferenceError.message("Ollama returned an error.") }
        return data
    }
    func start() async throws {
        guard status != "Releasing" && status != "Stop failed" else { throw InferenceError.message("Release the local engine before starting another model.") }
        idleTask?.cancel()
        if process?.isRunning == true {
            for _ in 0..<50 {
                if (try? await request("/api/version")) != nil { await refresh(); return }
                try await Task.sleep(for:.milliseconds(200))
            }
            throw InferenceError.message("Ollama did not become ready.")
        }
        if (try? await request("/api/version")) != nil {
            throw InferenceError.message("Port 11435 is occupied by another Ollama instance. Stop that instance before starting Oqryn.")
        }
        guard FileManager.default.isExecutableFile(atPath:binary) else { throw InferenceError.message("Ollama is missing. Set its executable path in Settings.") }
        let helper = Bundle.main.executableURL!.deletingLastPathComponent().appendingPathComponent("OqrynEngine")
        guard FileManager.default.isExecutableFile(atPath:helper.path) else { throw InferenceError.message("OqrynEngine is missing. Build the app bundle using Scripts/build.sh.") }
        try FileManager.default.createDirectory(atPath:modelDirectory,withIntermediateDirectories:true)
        let p = Process()
        p.executableURL = helper
        p.arguments = [String(getpid()),binary,modelDirectory]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run()
        process = p
        status = "Starting"
        for _ in 0..<100 {
            try Task.checkCancellation()
            if !p.isRunning { status = "Sleeping"; throw InferenceError.message("Ollama exited while starting.") }
            if (try? await request("/api/version")) != nil { status = "Ready"; await refresh(); return }
            try await Task.sleep(for:.milliseconds(200))
        }
        await release()
        throw InferenceError.message("Ollama did not become ready.")
    }
    func refresh() async {
        guard process?.isRunning == true else { status = "Sleeping"; runningModels = []; scanModels(); return }
        if let data = try? await request("/api/tags"), let json = try? JSONSerialization.jsonObject(with:data) as? [String:Any] {
            installedModels = Set((json["models"] as? [[String:Any]] ?? []).compactMap { $0["name"] as? String ?? $0["model"] as? String })
        }
        if let data = try? await request("/api/ps"), let json = try? JSONSerialization.jsonObject(with:data) as? [String:Any] {
            runningModels = Set((json["models"] as? [[String:Any]] ?? []).compactMap { $0["name"] as? String ?? $0["model"] as? String })
        }
    }
    func verifyModel(_ tag: String) async throws {
        guard !tag.isEmpty else { throw InferenceError.message("Select a local model first.") }
        try await start()
        guard installedModels.contains(tag) else { throw InferenceError.message("Download \(tag) in Settings before sending a local chat.") }
        for model in runningModels where model != tag {
            _ = try await request("/api/generate",body:["model":model,"keep_alive":0])
        }
        await refresh()
        guard runningModels.isSubset(of:[tag]) else { throw InferenceError.message("The previous model is still loaded. Release RAM and retry.") }
    }
    func pull(_ tag: String) async throws {
        guard !tag.isEmpty else { throw InferenceError.message("Select a local model first.") }
        try await start()
        var req = URLRequest(url:URL(string:Self.endpoint+"/api/pull")!)
        req.httpMethod = "POST"
        req.timeoutInterval = 3600
        req.setValue("application/json",forHTTPHeaderField:"Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject:["model":tag,"stream":true])
        status = "Downloading"
        defer { status = "Ready"; progress = "" }
        let (bytes,response) = try await URLSession.shared.bytes(for:req)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw InferenceError.message("Model download failed.") }
        for try await line in bytes.lines {
            try Task.checkCancellation()
            guard let d = line.data(using:.utf8), let json = try? JSONSerialization.jsonObject(with:d) as? [String:Any] else { continue }
            if let error = json["error"] as? String { throw InferenceError.message(error) }
            let current = json["completed"] as? Double ?? 0
            let total = json["total"] as? Double ?? 0
            progress = (json["status"] as? String ?? "Downloading") + (total > 0 ? " · \(Int(current/total*100))%" : "")
        }
        await refresh()
        guard installedModels.contains(tag) else { throw InferenceError.message("Model download did not finish.") }
    }
    func scheduleIdle(lowMemory: Bool) {
        idleTask?.cancel()
        idleTask = Task { [weak self] in
            try? await Task.sleep(for:.seconds(lowMemory ? 2 : 75))
            guard !Task.isCancelled else { return }
            self?.idleTask = nil
            await self?.release()
        }
    }
    private func unloadRunningModels() async {
        await refresh()
        for model in runningModels {
            _ = try? await request("/api/generate",body:["model":model,"keep_alive":0])
        }
        await refresh()
    }
    func release() async {
        if status == "Releasing" {
            while status == "Releasing" { try? await Task.sleep(for:.milliseconds(100)); if Task.isCancelled { return } }
            return
        }
        idleTask?.cancel()
        idleTask = nil
        guard let p = process else { runningModels = []; status = "Sleeping"; return }
        status = "Releasing"
        if p.isRunning {
            await unloadRunningModels()
            p.terminate()
            // Wait independently of request cancellation so a quick switch or
            // quit cannot launch another server before the previous one exits.
            let exited = await Task.detached(priority:.utility) {
                for _ in 0..<60 {
                    if !p.isRunning { return true }
                    try? await Task.sleep(for:.milliseconds(100))
                }
                return !p.isRunning
            }.value
            guard exited else { status = "Stop failed"; return }
        }
        process = nil
        status = "Sleeping"
        runningModels = []
        scanModels()
    }
}

enum Streaming {
    static func run(_ messages: [PromptMessage], config: InferenceConfig, onText: @escaping @MainActor (String) -> Void) async throws -> StreamResult {
        let provider = config.provider
        var url = config.endpoint.trimmingCharacters(in:CharacterSet(charactersIn:"/"))
        var body: [String:Any] = [:]
        var headers = ["Content-Type":"application/json"]
        let system = messages.filter {$0.role == "system"}.map(\.content).joined(separator:"\n")
        let chat = messages.filter {$0.role != "system"}
        switch provider {
        case .local:
            url += "/api/chat"
            body = ["model":config.model,"stream":true,"keep_alive":config.lowMemory ? 0 : 60,"options":["num_ctx":config.context,"num_predict":config.context/3],"messages":messages.map { m -> [String:Any] in
                var item: [String:Any] = ["role":m.role,"content":m.content]
                if !m.images.isEmpty { item["images"] = m.images }
                return item
            }]
            if LocalModel.named(config.model).thinking { body["think"] = config.thinking }
        case .openAI:
            url += "/chat/completions"
            headers["Authorization"] = "Bearer "+config.key
            body = ["model":config.model,"stream":true,"stream_options":["include_usage":true],"messages":messages.map { ["role":$0.role,"content":$0.content] }]
        case .anthropic:
            url += "/messages"
            headers["x-api-key"] = config.key
            headers["anthropic-version"] = "2023-06-01"
            body = ["model":config.model,"stream":true,"max_tokens":2048,"system":system,"messages":chat.map { ["role":$0.role,"content":$0.content] }]
        case .gemini:
            url += "/models/\(config.model):streamGenerateContent?alt=sse"
            headers["x-goog-api-key"] = config.key
            body = ["systemInstruction":["parts":[["text":system]]],"contents":chat.map { ["role":$0.role == "assistant" ? "model" : "user","parts":[["text":$0.content]]] }]
        }
        guard let endpoint = URL(string:url), endpoint.host != nil, provider == .local || endpoint.scheme == "https" || endpoint.host == "localhost" || endpoint.host == "127.0.0.1" else { throw InferenceError.message("Use a valid HTTPS API endpoint.") }
        if provider != .local && config.key.isEmpty { throw InferenceError.message("Set the provider API key in Settings.") }
        var req = URLRequest(url:endpoint)
        req.timeoutInterval = 300
        req.httpMethod = "POST"
        for (name,value) in headers { req.setValue(value,forHTTPHeaderField:name) }
        req.httpBody = try JSONSerialization.data(withJSONObject:body)
        let (bytes,response) = try await URLSession.shared.bytes(for:req)
        guard let http = response as? HTTPURLResponse else { throw InferenceError.message("No HTTP response.") }
        guard (200..<300).contains(http.statusCode) else {
            var error = ""
            for try await line in bytes.lines { error += line; if error.count > 1000 { break } }
            throw InferenceError.message("HTTP \(http.statusCode): \(error.prefix(1000))")
        }
        var usage = StreamResult()
        for try await line in bytes.lines {
            try Task.checkCancellation()
            let value = line.hasPrefix("data:") ? String(line.dropFirst(5)).trimmingCharacters(in:.whitespaces) : line
            guard let data = value.data(using:.utf8), let event = try? JSONSerialization.jsonObject(with:data) as? [String:Any] else { continue }
            if let error = event["error"] { throw InferenceError.message(String(describing:error)) }
            var text = ""
            switch provider {
            case .local:
                text = (event["message"] as? [String:Any])?["content"] as? String ?? ""
                usage.input = event["prompt_eval_count"] as? Int ?? usage.input
                usage.output = event["eval_count"] as? Int ?? usage.output
            case .openAI:
                let choice = (event["choices"] as? [[String:Any]])?.first
                text = (choice?["delta"] as? [String:Any])?["content"] as? String ?? ""
                if let u = event["usage"] as? [String:Any] { usage.input = u["prompt_tokens"] as? Int ?? 0; usage.output = u["completion_tokens"] as? Int ?? 0 }
            case .anthropic:
                text = (event["delta"] as? [String:Any])?["text"] as? String ?? ""
                if let u = (event["message"] as? [String:Any])?["usage"] as? [String:Any] { usage.input = u["input_tokens"] as? Int ?? 0 }
                if let u = event["usage"] as? [String:Any] { usage.output = u["output_tokens"] as? Int ?? usage.output }
            case .gemini:
                let candidate = (event["candidates"] as? [[String:Any]])?.first
                text = ((candidate?["content"] as? [String:Any])?["parts"] as? [[String:Any]])?.compactMap { $0["text"] as? String }.joined() ?? ""
                if let u = event["usageMetadata"] as? [String:Any] { usage.input = u["promptTokenCount"] as? Int ?? usage.input; usage.output = u["candidatesTokenCount"] as? Int ?? usage.output }
            }
            if !text.isEmpty { await onText(text) }
        }
        return usage
    }
}
