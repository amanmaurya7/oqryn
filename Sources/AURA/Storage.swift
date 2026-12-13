import Foundation
import CSQLite
import CryptoKit

struct Conversation: Identifiable, Hashable {
    let id: String
    var title: String
    let project: String?
    var updated: Double
    var resetAt: Double = 0
}
struct Message: Identifiable, Codable, Hashable {
    var id = UUID().uuidString
    var role: String
    var text: String
    var sources: [Evidence] = []
    var created = Date().timeIntervalSince1970
}
struct Project: Identifiable, Hashable {
    let id: String
    var name: String
    var instructions: String
}
struct Fact: Identifiable, Hashable {
    let id: String
    var text: String
    var source: String
    var created: Double
}
struct Document: Identifiable, Hashable {
    let id: String
    let name: String
    let path: String
    let project: String?
    let chunks: Int
    let hash: String
}
struct Evidence: Identifiable, Codable, Hashable {
    let id: String
    let document: String
    let name: String
    let location: String
    let text: String
    var citation: String { "\(name) · \(location)" }
}
struct Usage: Identifiable {
    let id: String
    let provider: String
    let input: Int
    let output: Int
    let seconds: Double
    let firstToken: Double
    let created: Double
}

enum StorageError: LocalizedError {
    case database(String), duplicate, emptyFile
    var errorDescription: String? {
        switch self {
        case .database(let value): return value
        case .duplicate: return "This file is already indexed in this workspace."
        case .emptyFile: return "No readable text was found in this file."
        }
    }
}

final class Storage {
    private var db: OpaquePointer?
    let directory: URL
    let files: URL
    private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    init(directory: URL) throws {
        self.directory = directory
        files = directory.appendingPathComponent("Files", isDirectory: true)
        try FileManager.default.createDirectory(at: files, withIntermediateDirectories: true)
        guard sqlite3_open_v2(directory.appendingPathComponent("aura.sqlite").path, &db, SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK else {
            throw StorageError.database("Unable to open the local database.")
        }
        try execute("PRAGMA journal_mode=WAL")
        try execute("PRAGMA foreign_keys=ON")
        try execute("PRAGMA busy_timeout=5000")
        try execute("""
        CREATE TABLE IF NOT EXISTS projects(id TEXT PRIMARY KEY, name TEXT NOT NULL, instructions TEXT NOT NULL DEFAULT '');
        CREATE TABLE IF NOT EXISTS conversations(id TEXT PRIMARY KEY, title TEXT NOT NULL, project_id TEXT REFERENCES projects(id) ON DELETE CASCADE, updated REAL NOT NULL, reset_at REAL NOT NULL DEFAULT 0);
        CREATE TABLE IF NOT EXISTS messages(id TEXT PRIMARY KEY, conversation_id TEXT NOT NULL REFERENCES conversations(id) ON DELETE CASCADE, role TEXT NOT NULL, body TEXT NOT NULL, sources TEXT NOT NULL DEFAULT '[]', created REAL NOT NULL);
        CREATE INDEX IF NOT EXISTS messages_conversation ON messages(conversation_id,created);
        CREATE INDEX IF NOT EXISTS conversations_project ON conversations(project_id,updated);
        CREATE TABLE IF NOT EXISTS memories(id TEXT PRIMARY KEY, body TEXT NOT NULL, source TEXT NOT NULL, created REAL NOT NULL);
        CREATE TABLE IF NOT EXISTS documents(id TEXT PRIMARY KEY, name TEXT NOT NULL, path TEXT NOT NULL, project_id TEXT REFERENCES projects(id) ON DELETE CASCADE, hash TEXT NOT NULL, chunk_count INTEGER NOT NULL);
        CREATE TABLE IF NOT EXISTS chunks(id TEXT PRIMARY KEY, document_id TEXT NOT NULL REFERENCES documents(id) ON DELETE CASCADE, location TEXT NOT NULL, body TEXT NOT NULL);
        CREATE VIRTUAL TABLE IF NOT EXISTS chunk_search USING fts5(id UNINDEXED, body, tokenize='unicode61');
        CREATE TRIGGER IF NOT EXISTS chunk_insert AFTER INSERT ON chunks BEGIN INSERT INTO chunk_search(id,body) VALUES(new.id,new.body); END;
        CREATE TRIGGER IF NOT EXISTS chunk_delete AFTER DELETE ON chunks BEGIN DELETE FROM chunk_search WHERE id=old.id; END;
        CREATE VIRTUAL TABLE IF NOT EXISTS message_search USING fts5(id UNINDEXED, body, tokenize='unicode61');
        CREATE TRIGGER IF NOT EXISTS message_insert AFTER INSERT ON messages BEGIN INSERT INTO message_search(id,body) VALUES(new.id,new.body); END;
        CREATE TRIGGER IF NOT EXISTS message_update AFTER UPDATE OF body ON messages BEGIN DELETE FROM message_search WHERE id=old.id; INSERT INTO message_search(id,body) VALUES(new.id,new.body); END;
        CREATE TRIGGER IF NOT EXISTS message_delete AFTER DELETE ON messages BEGIN DELETE FROM message_search WHERE id=old.id; END;
        CREATE TABLE IF NOT EXISTS usage(id TEXT PRIMARY KEY, provider TEXT NOT NULL, input INTEGER, output INTEGER, seconds REAL, first_token REAL, created REAL);
        PRAGMA user_version=1;
        """)
    }
    deinit { sqlite3_close(db) }

    private func error() -> StorageError { .database(String(cString: sqlite3_errmsg(db))) }
    func execute(_ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw error() }
    }
    @discardableResult private func statement(_ sql: String, _ values: [String?] = [], rows: ((OpaquePointer) -> Void)? = nil) throws -> Int {
        var handle: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &handle, nil) == SQLITE_OK, let handle else { throw error() }
        defer { sqlite3_finalize(handle) }
        for (index, value) in values.enumerated() {
            if let value { sqlite3_bind_text(handle, Int32(index+1), value, -1, transient) }
            else { sqlite3_bind_null(handle, Int32(index+1)) }
        }
        while true {
            let status = sqlite3_step(handle)
            if status == SQLITE_ROW { rows?(handle) }
            else if status == SQLITE_DONE { return Int(sqlite3_changes(db)) }
            else { throw error() }
        }
    }
    private func transaction(_ operation: () throws -> Void) throws {
        try execute("BEGIN IMMEDIATE")
        do { try operation(); try execute("COMMIT") }
        catch { try? execute("ROLLBACK"); throw error }
    }
    private func str(_ row: OpaquePointer, _ col: Int32) -> String { sqlite3_column_text(row, col).map { String(cString: $0) } ?? "" }
    private func optional(_ row: OpaquePointer, _ col: Int32) -> String? { sqlite3_column_type(row, col) == SQLITE_NULL ? nil : str(row,col) }

    func projects() throws -> [Project] {
        var result: [Project] = []
        try statement("SELECT id,name,instructions FROM projects ORDER BY name COLLATE NOCASE") { r in
            result.append(.init(id: self.str(r,0),name: self.str(r,1),instructions: self.str(r,2)))
        }
        return result
    }
    func save(_ project: Project) throws {
        try statement("INSERT INTO projects VALUES(?,?,?) ON CONFLICT(id) DO UPDATE SET name=excluded.name,instructions=excluded.instructions", [project.id,project.name,project.instructions])
    }
    func deleteProject(_ id: String) throws {
        let paths = try documents(project: id).map(\.path)
        try statement("DELETE FROM projects WHERE id=?", [id])
        for path in paths { try? FileManager.default.removeItem(at: files.appendingPathComponent(path)) }
    }
    func conversations(project: String?, search: String = "") throws -> [Conversation] {
        var result: [Conversation] = []
        var sql = "SELECT c.id,c.title,c.project_id,c.updated,c.reset_at FROM conversations c WHERE c.project_id IS ?"
        var args: [String?] = [project]
        if !search.isEmpty {
            sql += " AND (c.title LIKE ? COLLATE NOCASE OR EXISTS(SELECT 1 FROM messages m WHERE m.conversation_id=c.id AND m.body LIKE ? COLLATE NOCASE))"
            args += ["%\(search)%","%\(search)%"]
        }
        sql += " ORDER BY c.updated DESC LIMIT 250"
        try statement(sql,args) { r in
            result.append(.init(id: self.str(r,0),title: self.str(r,1),project: self.optional(r,2),updated: sqlite3_column_double(r,3),resetAt: sqlite3_column_double(r,4)))
        }
        return result
    }
    func save(_ c: Conversation) throws {
        try statement("INSERT INTO conversations VALUES(?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET title=excluded.title,updated=excluded.updated,reset_at=excluded.reset_at", [c.id,c.title,c.project,String(c.updated),String(c.resetAt)])
    }
    func deleteConversation(_ id: String) throws { try statement("DELETE FROM conversations WHERE id=?", [id]) }
    func messages(_ id: String, limit: Int = 500, before: Double? = nil) throws -> [Message] {
        var result: [Message] = []
        let sql = "SELECT id,role,body,sources,created FROM messages WHERE conversation_id=? AND created<? ORDER BY created DESC LIMIT ?"
        try statement(sql,[id,String(before ?? Double.greatestFiniteMagnitude),String(limit)]) { r in
            let data = Data(self.str(r,3).utf8)
            result.append(.init(id: self.str(r,0),role: self.str(r,1),text: self.str(r,2),sources: (try? JSONDecoder().decode([Evidence].self,from:data)) ?? [],created: sqlite3_column_double(r,4)))
        }
        return result.reversed()
    }
    func save(_ m: Message, conversation: Conversation) throws {
        let encoded = String(decoding: try JSONEncoder().encode(m.sources), as: UTF8.self)
        try transaction {
            try save(conversation)
            try statement("INSERT INTO messages VALUES(?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET body=excluded.body,sources=excluded.sources", [m.id,conversation.id,m.role,m.text,encoded,String(m.created)])
        }
    }
    func truncate(_ conversation: String, after date: Double) throws {
        try statement("DELETE FROM messages WHERE conversation_id=? AND created>=?", [conversation,String(date)])
    }
    func episodes(query: String, project: String?, excluding: String?) throws -> [String] {
        guard let match = fts(query) else { return [] }
        var result: [String] = []
        try statement("SELECT m.body FROM message_search s JOIN messages m ON m.id=s.id JOIN conversations c ON c.id=m.conversation_id WHERE message_search MATCH ? AND c.project_id IS ? AND c.id IS NOT ? ORDER BY bm25(message_search) LIMIT 3", [match,project,excluding]) { result.append(String(self.str($0,0).prefix(450))) }
        return result
    }
    func facts() throws -> [Fact] {
        var result: [Fact] = []
        try statement("SELECT id,body,source,created FROM memories ORDER BY created DESC") { r in
            result.append(.init(id: self.str(r,0),text:self.str(r,1),source:self.str(r,2),created:sqlite3_column_double(r,3)))
        }
        return result
    }
    func save(_ f: Fact) throws {
        try statement("INSERT INTO memories VALUES(?,?,?,?) ON CONFLICT(id) DO UPDATE SET body=excluded.body,source=excluded.source", [f.id,f.text,f.source,String(f.created)])
    }
    func forget(_ id: String) throws { try statement("DELETE FROM memories WHERE id=?", [id]) }
    func clearFacts() throws { try execute("DELETE FROM memories") }
    func documents(project: String?) throws -> [Document] {
        var result: [Document] = []
        try statement("SELECT id,name,path,project_id,chunk_count,hash FROM documents WHERE project_id IS ? ORDER BY name", [project]) { r in
            result.append(.init(id:self.str(r,0),name:self.str(r,1),path:self.str(r,2),project:self.optional(r,3),chunks:Int(sqlite3_column_int(r,4)),hash:self.str(r,5)))
        }
        return result
    }
    func index(url: URL, project: String?, parts: [(String,String)]) throws {
        guard !parts.isEmpty else { throw StorageError.emptyFile }
        let hash = SHA256.hash(data: try Data(contentsOf:url)).map { String(format:"%02x",$0) }.joined()
        guard !(try documents(project:project)).contains(where:{$0.hash == hash}) else { throw StorageError.duplicate }
        let id = UUID().uuidString
        let path = id + "-" + url.lastPathComponent
        let destination = files.appendingPathComponent(path)
        try FileManager.default.copyItem(at:url,to:destination)
        do {
            try transaction {
                try statement("INSERT INTO documents VALUES(?,?,?,?,?,?)", [id,url.lastPathComponent,path,project,hash,String(parts.count)])
                for (location, content) in parts {
                    try statement("INSERT INTO chunks VALUES(?,?,?,?)", [UUID().uuidString,id,location,content])
                }
            }
        } catch { try? FileManager.default.removeItem(at:destination); throw error }
    }
    func deleteDocument(_ doc: Document) throws {
        try statement("DELETE FROM documents WHERE id=?", [doc.id])
        try? FileManager.default.removeItem(at:files.appendingPathComponent(doc.path))
    }
    func preview(_ doc: Document) throws -> [Evidence] {
        var result: [Evidence] = []
        try statement("SELECT id,location,body FROM chunks WHERE document_id=? ORDER BY rowid", [doc.id]) { r in
            result.append(.init(id:self.str(r,0),document:doc.id,name:doc.name,location:self.str(r,1),text:self.str(r,2)))
        }
        return result
    }
    private func fts(_ query: String) -> String? {
        let words = query.lowercased().split { !$0.isLetter && !$0.isNumber && $0 != "_" }
        let stop = Set(["what","the","and","are","with","from","this","that","can","you","how","about","for","is","of","a","to","my","in"])
        let terms = Array(Set(words.map(String.init).filter { $0.count > 1 && !stop.contains($0) })).sorted().prefix(20)
        return terms.isEmpty ? nil : terms.map { "\"\($0)\"" }.joined(separator:" OR ")
    }
    func retrieve(_ query: String, project: String?) throws -> [Evidence] {
        guard let match = fts(query) else { return [] }
        var result: [Evidence] = []
        try statement("SELECT c.id,d.id,d.name,c.location,c.body FROM chunk_search s JOIN chunks c ON c.id=s.id JOIN documents d ON d.id=c.document_id WHERE chunk_search MATCH ? AND d.project_id IS ? ORDER BY bm25(chunk_search) LIMIT 15", [match,project]) { r in
            result.append(.init(id:self.str(r,0),document:self.str(r,1),name:self.str(r,2),location:self.str(r,3),text:self.str(r,4)))
        }
        var seen = Set<String>()
        return Array(result.filter { seen.insert($0.text).inserted }.prefix(4))
    }
    func addUsage(_ u: Usage) throws {
        try statement("INSERT INTO usage VALUES(?,?,?,?,?,?,?)", [u.id,u.provider,String(u.input),String(u.output),String(u.seconds),String(u.firstToken),String(u.created)])
    }
    func usage() throws -> [Usage] {
        var result: [Usage] = []
        try statement("SELECT * FROM usage ORDER BY created DESC LIMIT 100") { r in
            result.append(.init(id:self.str(r,0),provider:self.str(r,1),input:Int(sqlite3_column_int(r,2)),output:Int(sqlite3_column_int(r,3)),seconds:sqlite3_column_double(r,4),firstToken:sqlite3_column_double(r,5),created:sqlite3_column_double(r,6)))
        }
        return result
    }
    func erase() throws {
        try transaction { try execute("DELETE FROM conversations; DELETE FROM projects; DELETE FROM memories; DELETE FROM documents; DELETE FROM usage;") }
        for file in try FileManager.default.contentsOfDirectory(at:files,includingPropertiesForKeys:nil) { try FileManager.default.removeItem(at:file) }
        try execute("PRAGMA wal_checkpoint(TRUNCATE); VACUUM;")
    }
}
