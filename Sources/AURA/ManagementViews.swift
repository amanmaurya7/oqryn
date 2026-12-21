import SwiftUI
import AppKit

struct SectionHeader: View {
    let title: String
    let subtitle: String
    var body: some View {
        VStack(alignment:.leading,spacing:7) {
            Text(title).font(.system(size:32,weight:.regular,design:.serif)).tracking(-0.6)
            Text(subtitle).font(.system(size:13)).foregroundStyle(Theme.muted)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}
struct Card<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        VStack(alignment:.leading,spacing:12) { content }
            .padding(19).frame(maxWidth:.infinity,alignment:.leading)
            .background(Theme.card,in:RoundedRectangle(cornerRadius:14))
            .overlay(RoundedRectangle(cornerRadius:14).strokeBorder(Theme.line,lineWidth:1))
    }
}
struct EmptyViewNote: View {
    let icon:String
    let message:String
    var body: some View {
        VStack(spacing:13) {
            Image(systemName:icon).font(.system(size:32,weight:.light)).foregroundStyle(Theme.accent)
            Text(message).font(.system(size:13)).foregroundStyle(Theme.muted)
        }.frame(maxWidth:.infinity).padding(42)
    }
}
struct ProjectsView: View {
    @ObservedObject var model: AppModel
    @State private var edited: Project?
    @State private var deletion: Project?
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                HStack(alignment:.top) {
                    SectionHeader(title:"Projects",subtitle:"Separate your conversations, documents and instructions by workspace.")
                    Button {edited = .init(id:UUID().uuidString,name:"",instructions:"")} label:{Label("New project",systemImage:"plus")}.buttonStyle(OqrynButton(prominent:true)).disabled(model.busy)
                }
                if model.projects.isEmpty { Card { EmptyViewNote(icon:"folder.badge.plus",message:"Create your first project.") } }
                ForEach(model.projects) { project in
                    Card {
                        HStack {
                            Image(systemName:"folder.fill").font(.system(size:23)).foregroundStyle(Theme.accent)
                            VStack(alignment:.leading,spacing:5) {
                                Text(project.name).font(.system(size:17,weight:.semibold))
                                Text(project.instructions.isEmpty ? "No custom instructions" : project.instructions).foregroundStyle(Theme.muted).font(.caption).lineLimit(2)
                            }
                            Spacer()
                            Button("Open") {model.switchProject(project.id)}.buttonStyle(OqrynButton(prominent:true)).disabled(model.busy || model.importing)
                            Button {edited = project} label:{Image(systemName:"pencil")}.buttonStyle(OqrynButton()).disabled(model.busy)
                            Button {deletion = project} label:{Image(systemName:"trash")}.buttonStyle(OqrynButton()).disabled(model.busy || model.importing)
                        }
                    }
                }
            }.padding(.horizontal,36).padding(.vertical,25).frame(maxWidth:870).frame(maxWidth:.infinity)
        }.sheet(item:$edited) { project in
            ProjectEditor(project:project) { model.saveProject($0); edited = nil } onCancel:{edited = nil}
        }
        .confirmationDialog("Delete project and its local data?",isPresented:Binding(get:{deletion != nil},set:{if !$0 {deletion = nil}})) {
            Button("Delete project, chats and files",role:.destructive) {if let deletion {model.deleteProject(deletion.id)}; deletion = nil}
        } message:{Text("This removes the project’s Oqryn-managed documents and conversations.")}
    }
}
struct ProjectEditor: View {
    @State var project: Project
    let onSave: (Project)->Void
    let onCancel: ()->Void
    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            Text(project.name.isEmpty ? "New project" : "Edit project").font(.title2.bold())
            Text("Project name").font(.caption).foregroundStyle(Theme.muted)
            TextField("Name",text:$project.name).textFieldStyle(.roundedBorder)
            Text("Custom instructions").font(.caption).foregroundStyle(Theme.muted)
            TextEditor(text:$project.instructions).scrollContentBackground(.hidden).padding(8).frame(height:130).background(Theme.card,in:RoundedRectangle(cornerRadius:9))
            HStack {Spacer();Button("Cancel",action:onCancel).buttonStyle(OqrynButton()); Button("Save"){onSave(project)}.buttonStyle(OqrynButton(prominent:true)).disabled(project.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)}
        }.padding(25).frame(width:490).background(Theme.bg)
    }
}
struct KnowledgeView: View {
    @ObservedObject var model: AppModel
    let importAction: ()->Void
    @Binding var source: Evidence?
    @State private var previewDoc: Document?
    @State private var deletion: Document?
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                HStack(alignment:.top) {
                    SectionHeader(title:"Knowledge base",subtitle:"Searchable references in \(model.currentProject?.name ?? "your personal workspace").")
                    Button(action:importAction){Label("Add files",systemImage:"plus")}.buttonStyle(OqrynButton(prominent:true)).disabled(model.importing || model.temporary)
                }
                if model.importing {Card {HStack {ProgressView().controlSize(.small);Text("Parsing and indexing files…")}}}
                if model.documents.isEmpty {Card {EmptyViewNote(icon:"doc.text.magnifyingglass",message:"Add PDFs, text, Markdown, source files or Word documents.")}}
                ForEach(model.documents) {doc in
                    Card {
                        HStack(spacing:13) {
                            Image(systemName:"doc.text").font(.system(size:24)).foregroundStyle(Theme.accent)
                            VStack(alignment:.leading,spacing:6) {
                                Text(doc.name).font(.system(size:15,weight:.medium)).lineLimit(2)
                                HStack {Badge(title:"INDEXED",color:Theme.accent);Text("\(doc.chunks) excerpts").font(.caption).foregroundStyle(Theme.muted)}
                            }
                            Spacer()
                            Button("Preview"){previewDoc = doc}.buttonStyle(OqrynButton())
                            Button {model.openDocument(doc)} label:{Image(systemName:"arrow.up.right.square")}.buttonStyle(OqrynButton()).help("Open original copy")
                            Button {deletion = doc} label:{Image(systemName:"trash")}.buttonStyle(OqrynButton()).disabled(model.busy)
                        }
                    }
                }
            }.padding(.horizontal,36).padding(.vertical,25).frame(maxWidth:870).frame(maxWidth:.infinity)
        }
        .sheet(item:$previewDoc) {doc in
            VStack(alignment:.leading,spacing:12) {
                HStack {Text(doc.name).font(.title2.bold());Spacer();Button("Done"){previewDoc = nil}.buttonStyle(OqrynButton())}
                ScrollView {
                    LazyVStack(alignment:.leading,spacing:10) {
                        ForEach(model.preview(doc)) { excerpt in
                            Card {Text(excerpt.location).font(.caption).foregroundStyle(Theme.accent);Text(excerpt.text).font(.system(size:13)).textSelection(.enabled)}
                        }
                    }
                }
            }.padding(22).frame(width:650,height:520).background(Theme.bg)
        }.confirmationDialog("Remove indexed document?",isPresented:Binding(get:{deletion != nil},set:{if !$0{deletion = nil}})) {
            Button("Remove file and index",role:.destructive){if let deletion {model.deleteDocument(deletion)}; deletion = nil}
        }
    }
}
struct MemoryView: View {
    @ObservedObject var model: AppModel
    @State private var edited: Fact?
    @State private var clear = false
    @State private var deletion: Fact?
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                HStack(alignment:.top) {
                    SectionHeader(title:"Saved memory",subtitle:"Inspect and manage the personal facts Oqryn can recall.")
                    Button {edited = .init(id:UUID().uuidString,text:"",source:"Manually approved",created:Date().timeIntervalSince1970)} label:{Label("Add fact",systemImage:"plus")}.buttonStyle(OqrynButton(prominent:true))
                }
                Card {
                    Toggle("Enable saved memory",isOn:$model.memoryEnabled).toggleStyle(.switch)
                    Toggle("Recall related excerpts from older chats",isOn:$model.recallChats).toggleStyle(.switch).disabled(!model.memoryEnabled)
                    Text("Temporary conversations never use or create saved memory. Facts are stored only when you approve them here or in a chat. Forgetting a fact also turns off older-chat recall until you re-enable it.").font(.caption).foregroundStyle(Theme.muted)
                }
                if model.facts.isEmpty {Card{EmptyViewNote(icon:"brain",message:"No saved facts yet.")}}
                ForEach(model.facts) {fact in
                    Card {
                        HStack(alignment:.top) {
                            VStack(alignment:.leading,spacing:8) {
                                Text(fact.text).textSelection(.enabled)
                                Text("\(fact.source)  ·  \(Date(timeIntervalSince1970:fact.created).formatted(date:.abbreviated,time:.omitted))").font(.caption).foregroundStyle(Theme.muted)
                            }
                            Spacer()
                            Button {edited = fact} label:{Image(systemName:"pencil")}.buttonStyle(OqrynButton())
                            Button {deletion = fact} label:{Image(systemName:"trash")}.buttonStyle(OqrynButton())
                        }
                    }
                }
                if !model.facts.isEmpty {Button("Clear all saved memories"){clear = true}.buttonStyle(OqrynButton()).foregroundStyle(Theme.accent)}
            }.padding(.horizontal,36).padding(.vertical,25).frame(maxWidth:870).frame(maxWidth:.infinity)
        }
        .sheet(item:$edited) {fact in
            FactEditor(fact:fact,onSave:{model.saveFact($0);edited = nil},onCancel:{edited = nil})
        }
        .confirmationDialog("Forget fact?",isPresented:Binding(get:{deletion != nil},set:{if !$0{deletion = nil}})) {
            Button("Forget",role:.destructive){if let deletion {model.forget(deletion)};deletion = nil}
        }
        .confirmationDialog("Clear every saved fact?",isPresented:$clear) {Button("Clear saved memories",role:.destructive){model.clearFacts()}}
    }
}
struct FactEditor: View {
    @State var fact: Fact
    let onSave:(Fact)->Void
    let onCancel:()->Void
    var body: some View {
        VStack(alignment:.leading,spacing:15) {
            Text("Personal fact").font(.title2.bold())
            TextEditor(text:$fact.text).scrollContentBackground(.hidden).padding(8).frame(height:125).background(Theme.card,in:RoundedRectangle(cornerRadius:9))
            TextField("Source",text:$fact.source).textFieldStyle(.roundedBorder)
            HStack {Spacer();Button("Cancel",action:onCancel).buttonStyle(OqrynButton());Button("Save fact"){onSave(fact)}.buttonStyle(OqrynButton(prominent:true)).disabled(fact.text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)}
        }.padding(25).frame(width:480).background(Theme.bg)
    }
}
struct SettingsView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var engine: Engine
    @AppStorage("appearance") private var appearance = Appearance.light
    @State private var key = ""
    @State private var customTag = ""
    @State private var modelNames: [String] = []
    @State private var loadingModels = false
    @State private var erase = false
    @State private var eraseKeys = false
    @State private var keySaved = false
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:19) {
                SectionHeader(title:"Settings",subtitle:"Control inference, privacy, resources and local storage.")
                Card {
                    Text("Appearance").font(.headline)
                    Picker("Theme",selection:$appearance) {
                        ForEach(Appearance.allCases) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented)
                }
                Card {
                    Text("Inference provider").font(.headline)
                    Picker("Mode",selection:Binding(get:{model.provider},set:{model.selectProvider($0)})) {
                        ForEach(Provider.allCases){Text($0.rawValue).tag($0)}
                    }.disabled(!model.canSwitchModel)
                    if model.provider == .local {
                        HStack {
                            VStack(alignment:.leading,spacing:4) {
                                Text(model.selectedLocalModel?.name ?? "No local model selected").font(.system(size:15,weight:.medium))
                                Text(model.selectedLocalModel?.id ?? "Choose a model below.").font(.caption).foregroundStyle(Theme.muted)
                            }
                            Spacer()
                            if model.switchingModel { ProgressView().controlSize(.small) }
                            else if !model.model.isEmpty {
                                Button("Deselect"){model.selectLocalModel("")}.buttonStyle(OqrynButton()).disabled(!model.canSwitchModel)
                            }
                        }
                    } else {
                        Text("Cloud API requests are explicitly confirmed in chat.").font(.caption).foregroundStyle(Theme.muted)
                        TextField("Endpoint",text:$model.endpoint).textFieldStyle(.roundedBorder)
                        HStack {
                            TextField("Model identifier",text:$model.model).textFieldStyle(.roundedBorder)
                            Button(loadingModels ? "Loading…" : "List models"){
                                loadingModels = true
                                Task {defer{loadingModels = false};do{modelNames = try await model.listModels()}catch{model.error = error.localizedDescription}}
                            }.buttonStyle(OqrynButton()).disabled(loadingModels)
                        }
                        if !modelNames.isEmpty {Menu("Choose model"){ForEach(modelNames,id:\.self){name in Button(name){model.model = name}}}}
                        HStack {
                            SecureField("API key",text:$key).textFieldStyle(.roundedBorder)
                            Button(keySaved ? "Saved" : "Save to Keychain"){do{try Keychain.set(key,provider:model.provider);key = "";keySaved = true}catch{model.error = error.localizedDescription}}.buttonStyle(OqrynButton(prominent:true))
                        }
                    }
                }
                Card {
                    HStack {
                        Text("Local model library").font(.headline)
                        Spacer()
                        Button("Refresh") {engine.scanModels()}.buttonStyle(OqrynButton()).disabled(model.downloading || model.switchingModel)
                    }
                    Text("Download the models you want. Oqryn loads only one at a time when you send a message and releases it when you switch or deselect.").font(.caption).foregroundStyle(Theme.muted)
                    ForEach(model.localModels) { local in
                        let installed = engine.installedModels.contains(local.id)
                        let active = engine.runningModels.contains(local.id)
                        let selected = model.provider == .local && model.model == local.id
                        HStack(alignment:.center,spacing:12) {
                            Image(systemName:selected ? "checkmark.circle.fill" : "circle")
                                .font(.system(size:19)).foregroundStyle(selected ? Theme.accent : Theme.muted)
                            VStack(alignment:.leading,spacing:5) {
                                Text(local.name).font(.system(size:14,weight:.medium))
                                Text(local.detail).font(.caption).foregroundStyle(Theme.muted)
                                HStack(spacing:7) {
                                    if !local.downloadSize.isEmpty {Text(local.downloadSize).font(.caption).foregroundStyle(Theme.muted)}
                                    if active {Badge(title:"In memory",color:Theme.accent)}
                                    else if installed {Badge(title:"Downloaded")}
                                    if selected {Badge(title:"Selected",color:Theme.accent)}
                                }
                            }
                            Spacer()
                            if model.downloadingTag == local.id {
                                ProgressView().controlSize(.small)
                                Button("Cancel"){ model.cancelDownload() }.buttonStyle(OqrynButton())
                            } else {
                                if !installed {
                                    Button("Download"){model.download(local.id)}.buttonStyle(OqrynButton()).disabled(!model.canSwitchModel || model.busy)
                                }
                                if !selected {
                                    Button("Select"){model.selectLocalModel(local.id)}.buttonStyle(OqrynButton(prominent:installed)).disabled(!model.canSwitchModel)
                                }
                            }
                        }.padding(.vertical,6)
                        if local.id != model.localModels.last?.id { Divider().overlay(Theme.line) }
                    }
                    if model.downloading {
                        HStack {
                            ProgressView().controlSize(.small)
                            Text(engine.progress.isEmpty ? "Preparing download…" : engine.progress).font(.caption)
                            Spacer()
                            Button("Cancel download"){model.cancelDownload()}.buttonStyle(OqrynButton())
                        }
                    }
                    HStack {
                        TextField("Optional Ollama tag, e.g. gemma3:4b",text:$customTag).textFieldStyle(.roundedBorder)
                        Button("Download") {
                            let tag = customTag.trimmingCharacters(in:.whitespacesAndNewlines)
                            model.download(tag)
                        }.buttonStyle(OqrynButton()).disabled(customTag.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || !model.canSwitchModel || model.busy)
                    }
                }
                Card {
                    Text("Local model and RAM").font(.headline)
                    HStack {
                        Text("Engine")
                        Spacer()
                        Badge(title:engine.status.uppercased(),color:engine.status == "Sleeping" ? Theme.muted : Theme.accent)
                    }
                    HStack {
                        Text("Model directory")
                        Spacer()
                        Text(model.modelFolder).font(.system(size:11,design:.monospaced)).foregroundStyle(Theme.muted).lineLimit(2).textSelection(.enabled)
                        Button("Choose") {
                            let panel = NSOpenPanel();panel.canChooseDirectories = true;panel.canChooseFiles = false
                            if panel.runModal() == .OK, let path = panel.url?.path {model.modelFolder = path}
                        }.buttonStyle(OqrynButton()).disabled(model.busy || model.downloading || engine.status != "Sleeping")
                        Button("Open") {NSWorkspace.shared.open(URL(fileURLWithPath:model.modelFolder))}.buttonStyle(OqrynButton())
                    }
                    TextField("Ollama executable",text:$model.binary).textFieldStyle(.roundedBorder).disabled(engine.status != "Sleeping")
                    Picker("Context window",selection:$model.context) {Text("4,096 tokens").tag(4096);Text("8,192 tokens").tag(8192)}
                    Toggle("Low-memory mode",isOn:$model.lowMemory).toggleStyle(.switch)
                    Text("Unload weights immediately after a reply. Standard mode keeps them warm for up to 60 seconds.").font(.caption).foregroundStyle(Theme.muted)
                    Toggle("Deep reasoning",isOn:$model.thinking).toggleStyle(.switch).disabled(model.selectedLocalModel?.thinking != true)
                    Text("Physical memory: \(ProcessInfo.processInfo.physicalMemory / 1_073_741_824) GB").font(.caption).foregroundStyle(Theme.muted)
                }
                Card {
                    Text("Usage and performance").font(.headline)
                    if model.usage.isEmpty {Text("Metrics appear after the first saved response.").font(.caption).foregroundStyle(Theme.muted)}
                    ForEach(model.usage.prefix(8)) {u in
                        HStack {
                            VStack(alignment:.leading,spacing:3){Text(u.provider);Text(Date(timeIntervalSince1970:u.created).formatted()).font(.caption).foregroundStyle(Theme.muted)}
                            Spacer()
                            Text("\(u.input) in / \(u.output) out").font(.system(size:11,design:.monospaced))
                            Text(String(format:"%.1fs first · %.1fs total",u.firstToken,u.seconds)).font(.system(size:11,design:.monospaced)).foregroundStyle(Theme.accent)
                        }.font(.caption)
                    }
                }
                Card {
                    Text("Privacy and data").font(.headline)
                    Text("Chat history, index and approved facts are stored in the app’s Application Support directory. API keys are stored in Keychain. Model files live separately.").font(.caption).foregroundStyle(Theme.muted)
                    if let store = model.store {
                        Button("Open local data folder"){NSWorkspace.shared.open(store.directory)}.buttonStyle(OqrynButton())
                    }
                    Toggle("Also erase cloud API keys",isOn:$eraseKeys)
                    Button("Erase all local data"){erase = true}.buttonStyle(OqrynButton()).foregroundStyle(Theme.accent).disabled(model.busy || model.importing || model.downloading)
                }
            }.padding(.horizontal,36).padding(.vertical,25).frame(maxWidth:870).frame(maxWidth:.infinity)
        }.onChange(of:model.provider){_,_ in key = "";keySaved = false;modelNames = []}
        .confirmationDialog("Permanently erase Oqryn data?",isPresented:$erase) {
            Button("Erase conversations, projects, files and memory",role:.destructive){model.eraseAll(removeKeys:eraseKeys)}
        } message:{Text("This removes Oqryn-managed copies. Your downloaded model remains in its separate directory.")}
    }
}
