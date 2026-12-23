import Foundation

@main enum EngineIntegration {
    @MainActor static func main() async throws {
        guard CommandLine.arguments.count == 2 else { throw InferenceError.message("Provide an isolated model directory.") }
        let engine = Engine(modelDirectory:CommandLine.arguments[1],binary:"/opt/homebrew/bin/ollama")
        let first = Provider.local.defaultModel
        let second = "aura-test-alias:latest"
        func generate(_ tag: String) async throws {
            var output = ""
            let config = InferenceConfig(provider:.local,model:tag,endpoint:Engine.endpoint,key:"",context:4096,lowMemory:false,thinking:false)
            _ = try await Streaming.run([PromptMessage(role:"user",content:"Reply with only the word ready.")],config:config) { output += $0 }
            guard !output.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { throw InferenceError.message("Empty model response") }
            await engine.refresh()
            guard engine.runningModels == Set([tag]) else { throw InferenceError.message("Unexpected loaded models: \(engine.runningModels)") }
            print("PASS: \(tag) generated \(output.prefix(80)); only it is loaded")
        }
        do {
            try await engine.verifyModel(first)
            try await generate(first)
            // Same sequence as changing the selection in AppModel.
            await engine.release()
            guard engine.status == "Sleeping", engine.runningModels.isEmpty else { throw InferenceError.message("Model stayed loaded after deselection.") }
            try await engine.verifyModel(second)
            try await generate(second)
            await engine.release()
            guard engine.status == "Sleeping", engine.runningModels.isEmpty else { throw InferenceError.message("Engine is not sleeping.") }
            let endpoint = URL(string:Engine.endpoint+"/api/version")!
            if let _ = try? await URLSession.shared.data(from:endpoint) { throw InferenceError.message("Engine port still responds after release.") }
            print("PASS: deselection and switch stop the prior engine; final loopback port closed")
        } catch {
            await engine.release()
            throw error
        }
    }
}
