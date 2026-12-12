import Foundation
import Darwin

// The supervisor is deliberately independent of the UI. It watches its original
// parent and owns a dedicated process group containing Ollama and its runners.
guard CommandLine.arguments.count == 4,
      let owner = Int32(CommandLine.arguments[1]), owner > 1 else { exit(64) }
let binary = CommandLine.arguments[2]
let models = CommandLine.arguments[3]
let environment = ProcessInfo.processInfo.environment.merging([
    "OLLAMA_HOST":"127.0.0.1:11435",
    "OLLAMA_MODELS":models,
    "OLLAMA_MAX_LOADED_MODELS":"1",
    "OLLAMA_NUM_PARALLEL":"1",
    "OLLAMA_KEEP_ALIVE":"60s",
    "OLLAMA_CONTEXT_LENGTH":"4096",
    "OLLAMA_NO_CLOUD":"1"
]) { _, new in new }

var attributes: posix_spawnattr_t?
posix_spawnattr_init(&attributes)
posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETPGROUP))
posix_spawnattr_setpgroup(&attributes, 0)
var argv: [UnsafeMutablePointer<CChar>?] = [strdup(binary),strdup("serve"),nil]
var envp: [UnsafeMutablePointer<CChar>?] = environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
var child: pid_t = 0
let result = posix_spawn(&child,binary,nil,&attributes,&argv,&envp)
posix_spawnattr_destroy(&attributes)
argv.forEach { free($0) }
envp.forEach { free($0) }
guard result == 0 else { exit(70) }

signal(SIGTERM, SIG_IGN)
signal(SIGINT, SIG_IGN)
let terminate = DispatchSource.makeSignalSource(signal:SIGTERM,queue:.global())
let interrupt = DispatchSource.makeSignalSource(signal:SIGINT,queue:.global())
let lock = NSLock()
var stopping = false
func stop() {
    lock.lock()
    guard !stopping else { lock.unlock(); return }
    stopping = true
    lock.unlock()
    kill(-child,SIGTERM)
    Thread.sleep(forTimeInterval:1.2)
    kill(-child,SIGKILL)
    var status: Int32 = 0
    _ = waitpid(child,&status,0)
    exit(0)
}
terminate.setEventHandler { stop() }
interrupt.setEventHandler { stop() }
terminate.resume()
interrupt.resume()
while true {
    if getppid() != owner { stop() }
    var status: Int32 = 0
    if waitpid(child,&status,WNOHANG) == child { kill(-child,SIGTERM); exit(0) }
    Thread.sleep(forTimeInterval:0.35)
}
