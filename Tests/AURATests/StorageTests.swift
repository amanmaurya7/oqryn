import Foundation

enum TestFailure: Error { case failed(String) }
func check(_ value: Bool, file: String = #file, line: Int = #line) throws {
    guard value else { throw TestFailure.failed("\(file):\(line)") }
}
func equal<T: Equatable>(_ a: T, _ b: T, file: String = #file, line: Int = #line) throws {
    guard a == b else { throw TestFailure.failed("\(file):\(line) expected \(b), got \(a)") }
}
@main
enum StorageTests {
    static func main() throws {
        try testPersistenceAndSearch()
        try testScopedIndexAndDeletion()
        try testMemoryAndErase()
        print("PASS: persistence, search, project isolation, indexing, deduplication, memory deletion and data erasure")
    }

    private static func fixture() throws -> (Storage, URL) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        return (try Storage(directory:directory),directory)
    }
    static func testPersistenceAndSearch() throws {
        let (store, directory) = try fixture()
        defer {try? FileManager.default.removeItem(at:directory)}
        let c = Conversation(id:"chat",title:"First",project:nil,updated:2)
        try store.save(Message(role:"user",text:"Swift async await"),conversation:c)
        try equal(try store.conversations(project:nil,search:"Swift").map(\.id),["chat"])
        try equal(try store.messages("chat").first?.text,"Swift async await")
        try equal(try store.episodes(query:"Swift",project:nil,excluding:nil).count,1)
        try store.deleteConversation("chat")
        try check(try store.episodes(query:"Swift",project:nil,excluding:nil).isEmpty)
    }
    static func testScopedIndexAndDeletion() throws {
        let (store,directory) = try fixture()
        defer {try? FileManager.default.removeItem(at:directory)}
        let p = Project(id:"p",name:"Test",instructions:"")
        try store.save(p)
        let url = directory.appendingPathComponent("reference.txt")
        try "The orbit of Mercury is elliptical.".write(to:url,atomically:true,encoding:.utf8)
        try store.index(url:url,project:p.id,parts:DocumentParser.parse(url))
        try equal(try store.retrieve("Mercury",project:p.id).first?.name,"reference.txt")
        try check(try store.retrieve("Mercury",project:nil).isEmpty)
        do {
            try store.index(url:url,project:p.id,parts:[("Text","Duplicate")])
            throw TestFailure.failed("Expected duplicate rejection")
        } catch StorageError.duplicate {}
        try store.deleteProject(p.id)
        try check(try store.retrieve("Mercury",project:p.id).isEmpty)
        try check(try FileManager.default.contentsOfDirectory(atPath:store.files.path).isEmpty)
    }
    static func testMemoryAndErase() throws {
        let (store,directory) = try fixture()
        defer {try? FileManager.default.removeItem(at:directory)}
        let c = Conversation(id:"c",title:"Saved chat",project:nil,updated:1)
        try store.save(Message(role:"user",text:"hello"),conversation:c)
        let fact = Fact(id:"f",text:"Uses Swift",source:"Approved",created:1)
        try store.save(fact)
        try equal(try store.facts().count,1)
        try store.forget(fact.id)
        try check(try store.facts().isEmpty)
        try equal(try store.messages(c.id).count,1)
        try store.erase()
        try check(try store.conversations(project:nil).isEmpty)
    }
}
