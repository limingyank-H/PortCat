import Foundation

/// Classification is intentionally independent of the port number. A single
/// service may own both IPv4 and IPv6 sockets. Only recognized development
/// commands are eligible for stopping; a folder or runtime is not sufficient.
enum Catalog {
    static func python(_ name: String) -> Bool {
        let n = name.lowercased()
        return n.range(of: #"^python(w)?([0-9.]+)?$"#, options: .regularExpression) != nil
    }

    static func runtime(_ name: String) -> Bool {
        let n = name.lowercased()
        return python(n) || n.hasPrefix("next-server") ||
            ["node","nodejs","ruby","php","bun","deno","java","dotnet","uvicorn","gunicorn",
             "flask","streamlit","gradio","http-server","vite","jupyter","webpack","caddy"].contains(n)
    }
    static func match(_ process: Listener, _ sample: ProcessInfoSample, _ argv: [String]) -> Service {
        let id = sample.identity, cwd = id.directory
        let exe = (id.executable as NSString).lastPathComponent.lowercased()
        let py = python(exe), node = ["node","nodejs"].contains(exe)
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let leaf = (cwd as NSString).lastPathComponent
        let projectName = !cwd.isEmpty && cwd != home && cwd != "/" ? leaf : ""
        let ssl = argv.contains("--https") || argv.contains("--ssl-certfile") || argv.contains("--tls-cert")
        func make(_ kind: Project, _ entry: String, browse: Bool = true, trust: Bool = false, name: String? = nil) -> Service {
            let label = name ?? (projectName.isEmpty ? entry : projectName)
            let title = label.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }
            return Service(process: process, identity: id, parent: sample.parent, memory: sample.memory,
                project: kind, name: String(String.UnicodeScalarView(title)), commandLabel: entry,
                canBrowse: browse && process.ports.count == 1, trusted: trust, https: ssl)
        }
        func other() -> Service { make(.other, process.name, browse:false, name:process.name) }
        let flags: Set<String> = py ? ["-B","-u","-O","-OO","-s","-E","-I","-S","-q"] :
            ["--watch","--enable-source-maps","--preserve-symlinks","--no-warnings"]
        let args = Array(argv.dropFirst().drop(while: { flags.contains($0) }))
        let entry = args.first ?? ""
        let lower = entry.lowercased()
        let script = (lower as NSString).lastPathComponent
        let module = entry == "-m" ? args.dropFirst().first ?? "" : ""
        let insideApp = id.executable.contains(".app/Contents/") &&
            !(py && id.executable.hasSuffix("/Python.app/Contents/MacOS/Python"))
        let systemLocations = ["/System/", "/Library/", "/Applications/", "/usr/libexec/", "/private/var/db/"]
        let toolLocations = ["/.vscode/", "/.vscode-server/", "/.cursor/", "/.codex/", "/.claude/", "/.config/", ".app/Contents/"]
        guard !insideApp, !systemLocations.contains(where: { cwd.hasPrefix($0) }),
              !toolLocations.contains(where: { cwd.lowercased().contains($0) || lower.contains($0) })
        else { return other() }
        let userProject = cwd.hasPrefix(home + "/") && !cwd.hasPrefix(home + "/.") &&
            !cwd.hasPrefix(home + "/Library/") && !cwd.contains("/node_modules/") && !cwd.contains(".app/")
        if py && module == "http.server" {
            var name = projectName
            if let idx = args.firstIndex(where: { $0 == "-d" || $0 == "--directory" }), args.indices.contains(idx+1) {
                let folder = (args[idx+1] as NSString).lastPathComponent
                if !["", "/", ".", ".."].contains(folder) { name = folder }
            }
            return make(.staticWeb, "Python http.server",trust:!args.contains("--cgi"),
                        name:name.isEmpty ? "本机网页预览" : name)
        }
        let pyTool = module.isEmpty ? script : module
        if py && ["uvicorn","flask","gunicorn","streamlit","gradio","django","jupyter","jupyterlab","nicegui"].contains(pyTool) {
            return make(.python, pyTool)
        }
        if py && script == "manage.py" && args.contains("runserver") { return make(.python,"Django") }
        if node || exe == "bun" {
            let vite = lower.hasSuffix("/vite/bin/vite.js") || lower.hasSuffix("/.bin/vite")
            let staticNode = lower.hasSuffix("/http-server/bin/http-server") || lower.hasSuffix("/serve/build/main.js") ||
                             lower.hasSuffix("/.bin/http-server") || lower.hasSuffix("/.bin/serve")
            if vite { return make(.node, args.contains("preview") ? "Vite preview" : "Vite",trust:node) }
            if staticNode { return make(.node,"Node 静态预览",trust:node) }
            if ["vite","vite.js","http-server","serve","next","astro","nuxt","webpack-dev-server","live-server","parcel"].contains(script) {
                return make(.node,script)
            }
        }
        if exe.hasPrefix("next-server") || process.name.lowercased().hasPrefix("next-server") { return make(.node,"Next.js") }
        if exe == "php" && entry == "-S" { return make(.php,"PHP 本地服务器",trust:true) }
        if exe == "ruby" && args.contains("server") { return make(.dev,"Ruby") }
        let hint = ["server","demo","preview","app.py","main.py","index.js","backend","frontend","dev."].contains { script.contains($0) }
        let webScript = ["py","ts","js","mjs","cjs","php","rb"].contains((script as NSString).pathExtension)
        if (py || node || ["bun","deno"].contains(exe)) && webScript && !entry.hasPrefix("-") && (userProject || hint) {
            return make(py ? .python : .node,script,browse:hint || userProject)
        }
        if runtime(exe) && userProject {
            return make(.dev,process.name,browse:false)
        }
        if userProject && id.executable.hasPrefix(cwd + "/") &&
            ["demo","preview","prototype","测试","原型","看板"].contains(where: { cwd.lowercased().contains($0) }) {
            return make(.dev,process.name,browse:false)
        }
        return other()
    }
}
