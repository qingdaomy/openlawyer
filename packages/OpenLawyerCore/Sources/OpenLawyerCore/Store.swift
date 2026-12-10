import Foundation

public final class Store {
    public let db: Database
    public let path: String

    // MARK: - Lifecycle

    public init(path: String) throws {
        self.path = path
        db = try Database(path: path)
        try migrate()
        if try db.scalar("SELECT COUNT(*) FROM assistants") == 0 {
            try SeedData.apply(to: self)
        }
        try SeedData.seedEvents(self)
    }

    public static func defaultPath() throws -> String {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let directory = base.appendingPathComponent("OpenLawyer", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent("openlawyer.sqlite").path
    }

    public static func defaultStore() throws -> Store {
        try Store(path: try defaultPath())
    }

    public static func inMemory() throws -> Store {
        try Store(path: ":memory:")
    }

    // MARK: - Schema

    private func migrate() throws {
        try db.exec("""
        CREATE TABLE IF NOT EXISTS assistants (
            id TEXT PRIMARY KEY,
            role_key TEXT NOT NULL,
            name TEXT NOT NULL,
            symbol TEXT NOT NULL,
            tagline TEXT NOT NULL,
            trust_level TEXT NOT NULL DEFAULT 'assist',
            enabled INTEGER NOT NULL DEFAULT 1,
            sort_order INTEGER NOT NULL DEFAULT 0
        );

        CREATE TABLE IF NOT EXISTS contacts (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            company TEXT NOT NULL DEFAULT '',
            phone TEXT NOT NULL DEFAULT '',
            wechat TEXT NOT NULL DEFAULT '',
            email TEXT NOT NULL DEFAULT '',
            type TEXT NOT NULL DEFAULT '',
            tags TEXT NOT NULL DEFAULT '',
            source TEXT NOT NULL DEFAULT '',
            note TEXT NOT NULL DEFAULT '',
            created_at REAL NOT NULL
        );

        CREATE TABLE IF NOT EXISTS documents (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            type TEXT NOT NULL DEFAULT '',
            body TEXT NOT NULL DEFAULT '',
            tags TEXT NOT NULL DEFAULT '',
            created_at REAL NOT NULL
        );

        CREATE TABLE IF NOT EXISTS recipes (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            scenario TEXT NOT NULL DEFAULT '',
            prompt TEXT NOT NULL DEFAULT '',
            variables TEXT NOT NULL DEFAULT '[]',
            checklist TEXT NOT NULL DEFAULT '[]',
            version INTEGER NOT NULL DEFAULT 1,
            created_at REAL NOT NULL
        );

        CREATE TABLE IF NOT EXISTS runs (
            id TEXT PRIMARY KEY,
            recipe_id TEXT NOT NULL,
            recipe_name TEXT NOT NULL DEFAULT '',
            inputs TEXT NOT NULL DEFAULT '{}',
            output TEXT NOT NULL DEFAULT '',
            model TEXT NOT NULL DEFAULT '',
            status TEXT NOT NULL DEFAULT 'done',
            created_at REAL NOT NULL
        );

        CREATE TABLE IF NOT EXISTS approvals (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            detail TEXT NOT NULL DEFAULT '',
            kind TEXT NOT NULL DEFAULT '',
            status TEXT NOT NULL DEFAULT 'pending',
            created_at REAL NOT NULL,
            decided_at REAL
        );

        CREATE TABLE IF NOT EXISTS briefs (
            date TEXT PRIMARY KEY,
            payload TEXT NOT NULL,
            created_at REAL NOT NULL
        );

        CREATE TABLE IF NOT EXISTS messages (
            id TEXT PRIMARY KEY,
            role TEXT NOT NULL,
            assistant_id TEXT,
            text TEXT NOT NULL,
            created_at REAL NOT NULL
        );

        CREATE TABLE IF NOT EXISTS settings (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
        );

        CREATE TABLE IF NOT EXISTS activities (
            id TEXT PRIMARY KEY,
            contact_id TEXT NOT NULL,
            kind TEXT NOT NULL DEFAULT 'note',
            title TEXT NOT NULL,
            detail TEXT NOT NULL DEFAULT '',
            created_at REAL NOT NULL
        );

        CREATE TABLE IF NOT EXISTS events (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            detail TEXT NOT NULL DEFAULT '',
            kind TEXT NOT NULL DEFAULT 'schedule',
            assistant_id TEXT NOT NULL DEFAULT '',
            start REAL NOT NULL,
            end REAL NOT NULL
        );
        """)

        // 轻量迁移：为已有数据库补列，重复执行时忽略错误
        let alters = [
            "ALTER TABLE assistants ADD COLUMN current_task TEXT NOT NULL DEFAULT ''",
            "ALTER TABLE assistants ADD COLUMN next_task TEXT NOT NULL DEFAULT ''",
            "ALTER TABLE assistants ADD COLUMN last_active_at REAL",
            "ALTER TABLE assistants ADD COLUMN auto_days TEXT NOT NULL DEFAULT '工作日'",
            "ALTER TABLE assistants ADD COLUMN auto_start TEXT NOT NULL DEFAULT '09:00'",
            "ALTER TABLE assistants ADD COLUMN auto_end TEXT NOT NULL DEFAULT '18:00'",
            "ALTER TABLE assistants ADD COLUMN auto_cadence TEXT NOT NULL DEFAULT '每小时'",
            "ALTER TABLE messages ADD COLUMN media_path TEXT",
            "ALTER TABLE messages ADD COLUMN media_kind TEXT",
            "ALTER TABLE messages ADD COLUMN thread_id TEXT NOT NULL DEFAULT 'group'"
        ]
        for sql in alters {
            try? db.exec(sql)
        }

        let activity: [(String, String, String)] = [
            ("chief", "整理今日待办", "等待你的下一步指令"),
            ("content", "监控昨日视频数据", "08:00 选题确认"),
            ("client", "跟进张伟的仲裁材料", "10:00 提醒李娜"),
            ("document", "为张伟准备律师函", "等待你确认发送"),
            ("schedule", "检查今日日程冲突", "16:30 提醒选题会"),
            ("intel", "抓取今日法规动态", "12:30 推送快讯")
        ]
        try? db.exec("""
        INSERT INTO activities (id, contact_id, kind, title, detail, created_at)
        SELECT hex(randomblob(16)), id, 'note', '创建客户', '来源：' || source, created_at
        FROM contacts
        WHERE id NOT IN (SELECT contact_id FROM activities)
        """)

        for (id, current, next) in activity {
            try? db.run(
                "UPDATE assistants SET current_task = ?, next_task = ? WHERE id = ? AND current_task = ''",
                [current, next, id]
            )
        }
    }

    // MARK: - Assistants

    public func assistants() throws -> [Assistant] {
        try db.query("""
        SELECT id, role_key, name, symbol, tagline, trust_level, enabled, sort_order,
               current_task, next_task, last_active_at, auto_days, auto_start, auto_end, auto_cadence
        FROM assistants ORDER BY sort_order ASC
        """) { row in
            Assistant(
                id: row.string(0),
                roleKey: row.string(1),
                name: row.string(2),
                symbol: row.string(3),
                tagline: row.string(4),
                trustLevel: TrustLevel(rawValue: row.string(5)) ?? .assist,
                enabled: row.bool(6),
                sortOrder: row.int(7),
                currentTask: row.string(8),
                nextTask: row.string(9),
                lastActiveAt: row.optionalDouble(10).map(Date.init(timeIntervalSince1970:)),
                autoDays: row.string(11),
                autoStart: row.string(12),
                autoEnd: row.string(13),
                autoCadence: row.string(14)
            )
        }
    }

    public func updateAssistant(_ assistant: Assistant) throws {
        try db.run("""
        UPDATE assistants SET name = ?, trust_level = ?, enabled = ?,
               current_task = ?, next_task = ?,
               auto_days = ?, auto_start = ?, auto_end = ?, auto_cadence = ?
        WHERE id = ?
        """, [
            assistant.name, assistant.trustLevel.rawValue, assistant.enabled,
            assistant.currentTask, assistant.nextTask,
            assistant.autoDays, assistant.autoStart, assistant.autoEnd, assistant.autoCadence,
            assistant.id
        ])
    }

    // MARK: - Team preference

    public func teamConfigured() -> Bool {
        (try? db.scalar("SELECT COUNT(*) FROM settings WHERE key = 'team_configured' AND value = '1'")) == 1
    }

    public func setTeamConfigured(_ value: Bool) throws {
        try db.run("""
        INSERT INTO settings (key, value) VALUES ('team_configured', ?)
        ON CONFLICT(key) DO UPDATE SET value = excluded.value
        """, [value ? "1" : "0"])
    }

    // MARK: - Contacts

    public func contacts() throws -> [Contact] {
        try db.query("""
        SELECT id, name, company, phone, wechat, email, type, tags, source, note, created_at
        FROM contacts ORDER BY created_at DESC
        """) { row in
            Contact(
                id: row.string(0),
                name: row.string(1),
                company: row.string(2),
                phone: row.string(3),
                wechat: row.string(4),
                email: row.string(5),
                type: row.string(6),
                tags: row.string(7),
                source: row.string(8),
                note: row.string(9),
                createdAt: row.date(10)
            )
        }
    }

    public func addContact(_ contact: Contact) throws {
        try db.run("""
        INSERT INTO contacts (id, name, company, phone, wechat, email, type, tags, source, note, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        """, [
            contact.id, contact.name, contact.company, contact.phone, contact.wechat,
            contact.email, contact.type, contact.tags, contact.source, contact.note,
            contact.createdAt
        ])
        try addActivity(ClientActivity(
            contactId: contact.id,
            kind: "note",
            title: "创建客户",
            detail: "来源：\(contact.source)",
            createdAt: contact.createdAt
        ))
    }

    // MARK: - Activities

    public func activities(for contactId: String) throws -> [ClientActivity] {
        try db.query("""
        SELECT id, contact_id, kind, title, detail, created_at
        FROM activities WHERE contact_id = ? ORDER BY created_at DESC
        """, [contactId]) { row in
            ClientActivity(
                id: row.string(0),
                contactId: row.string(1),
                kind: row.string(2),
                title: row.string(3),
                detail: row.string(4),
                createdAt: row.date(5)
            )
        }
    }

    public func addActivity(_ activity: ClientActivity) throws {
        try db.run("""
        INSERT INTO activities (id, contact_id, kind, title, detail, created_at)
        VALUES (?, ?, ?, ?, ?, ?)
        """, [
            activity.id, activity.contactId, activity.kind,
            activity.title, activity.detail, activity.createdAt
        ])
    }

    public func deleteContact(id: String) throws {
        try db.run("DELETE FROM contacts WHERE id = ?", [id])
    }

    // MARK: - Documents

    public func documents() throws -> [KnowledgeDocument] {
        try db.query("""
        SELECT id, title, type, body, tags, created_at
        FROM documents ORDER BY created_at DESC
        """) { row in
            KnowledgeDocument(
                id: row.string(0),
                title: row.string(1),
                type: row.string(2),
                body: row.string(3),
                tags: row.string(4),
                createdAt: row.date(5)
            )
        }
    }

    public func addDocument(_ document: KnowledgeDocument) throws {
        try db.run("""
        INSERT INTO documents (id, title, type, body, tags, created_at)
        VALUES (?, ?, ?, ?, ?, ?)
        """, [document.id, document.title, document.type, document.body, document.tags, document.createdAt])
    }

    public func deleteDocument(id: String) throws {
        try db.run("DELETE FROM documents WHERE id = ?", [id])
    }

    // MARK: - Recipes

    public func recipes() throws -> [Recipe] {
        try db.query("""
        SELECT id, name, scenario, prompt, variables, checklist, version, created_at
        FROM recipes ORDER BY created_at ASC
        """) { row in
            Recipe(
                id: row.string(0),
                name: row.string(1),
                scenario: row.string(2),
                prompt: row.string(3),
                variables: Self.decode([RecipeVariable].self, from: row.string(4)) ?? [],
                checklist: Self.decode([String].self, from: row.string(5)) ?? [],
                version: row.int(6),
                createdAt: row.date(7)
            )
        }
    }

    public func addRecipe(_ recipe: Recipe) throws {
        try db.run("""
        INSERT INTO recipes (id, name, scenario, prompt, variables, checklist, version, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        """, [
            recipe.id, recipe.name, recipe.scenario, recipe.prompt,
            Self.encode(recipe.variables), Self.encode(recipe.checklist),
            recipe.version, recipe.createdAt
        ])
    }

    // MARK: - Runs

    public func runs(limit: Int = 30) throws -> [GenerationRun] {
        try db.query("""
        SELECT id, recipe_id, recipe_name, inputs, output, model, status, created_at
        FROM runs ORDER BY created_at DESC LIMIT ?
        """, [limit]) { row in
            GenerationRun(
                id: row.string(0),
                recipeId: row.string(1),
                recipeName: row.string(2),
                inputs: Self.decode([String: String].self, from: row.string(3)) ?? [:],
                output: row.string(4),
                model: row.string(5),
                status: row.string(6),
                createdAt: row.date(7)
            )
        }
    }

    public func addRun(_ run: GenerationRun) throws {
        try db.run("""
        INSERT INTO runs (id, recipe_id, recipe_name, inputs, output, model, status, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        """, [
            run.id, run.recipeId, run.recipeName, Self.encode(run.inputs),
            run.output, run.model, run.status, run.createdAt
        ])
    }

    // MARK: - Events

    public func events() throws -> [WorkEvent] {
        try db.query("""
        SELECT id, title, detail, kind, assistant_id, start, end
        FROM events ORDER BY start ASC
        """) { row in
            WorkEvent(
                id: row.string(0),
                title: row.string(1),
                detail: row.string(2),
                kind: row.string(3),
                assistantId: row.string(4),
                start: row.date(5),
                end: row.date(6)
            )
        }
    }

    public func addEvent(_ event: WorkEvent) throws {
        try db.run("""
        INSERT INTO events (id, title, detail, kind, assistant_id, start, end)
        VALUES (?, ?, ?, ?, ?, ?, ?)
        """, [event.id, event.title, event.detail, event.kind, event.assistantId, event.start, event.end])
    }

    // MARK: - Approvals

    public func approvals() throws -> [Approval] {
        try db.query("""
        SELECT id, title, detail, kind, status, created_at, decided_at
        FROM approvals ORDER BY created_at DESC
        """) { row in
            Approval(
                id: row.string(0),
                title: row.string(1),
                detail: row.string(2),
                kind: row.string(3),
                status: row.string(4),
                createdAt: row.date(5),
                decidedAt: row.optionalDouble(6).map(Date.init(timeIntervalSince1970:))
            )
        }
    }

    public func addApproval(_ approval: Approval) throws {
        try db.run("""
        INSERT INTO approvals (id, title, detail, kind, status, created_at)
        VALUES (?, ?, ?, ?, ?, ?)
        """, [approval.id, approval.title, approval.detail, approval.kind, approval.status, approval.createdAt])
    }

    public func decideApproval(id: String, status: String) throws {
        try db.run("UPDATE approvals SET status = ?, decided_at = ? WHERE id = ?", [status, Date(), id])
    }

    public func pendingApprovalCount() throws -> Int {
        try db.scalar("SELECT COUNT(*) FROM approvals WHERE status = 'pending'")
    }

    // MARK: - Brief

    public func brief(for date: String) throws -> Brief? {
        let rows = try db.query("SELECT payload FROM briefs WHERE date = ?", [date]) { $0.string(0) }
        guard let raw = rows.first else { return nil }
        return Self.decode(Brief.self, from: raw)
    }

    public func saveBrief(_ brief: Brief) throws {
        try db.run("""
        INSERT INTO briefs (date, payload, created_at) VALUES (?, ?, ?)
        ON CONFLICT(date) DO UPDATE SET payload = excluded.payload, created_at = excluded.created_at
        """, [brief.date, Self.encode(brief), brief.createdAt])
    }

    public func latestBrief() throws -> Brief? {
        let rows = try db.query("SELECT payload FROM briefs ORDER BY date DESC LIMIT 1") { $0.string(0) }
        guard let raw = rows.first else { return nil }
        return Self.decode(Brief.self, from: raw)
    }

    // MARK: - Messages

    public func messages(limit: Int = 200) throws -> [ChatMessage] {
        let rows = try db.query("""
        SELECT id, role, assistant_id, text, created_at, media_path, media_kind, thread_id
        FROM messages ORDER BY created_at ASC LIMIT ?
        """, [limit]) { row in
            ChatMessage(
                id: row.string(0),
                role: row.string(1),
                assistantId: row.optionalString(2),
                text: row.string(3),
                createdAt: row.date(4),
                mediaPath: row.optionalString(5),
                mediaKind: row.optionalString(6),
                threadId: row.string(7)
            )
        }
        return rows
    }

    public func appendMessage(_ message: ChatMessage) throws {
        try db.run("""
        INSERT INTO messages (id, role, assistant_id, text, created_at, media_path, media_kind, thread_id)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        """, [
            message.id, message.role, message.assistantId, message.text,
            message.createdAt, message.mediaPath, message.mediaKind, message.threadId
        ])
    }

    // MARK: - Settings

    public func loadSettings() throws -> AppSettings {
        let rows = try db.query("SELECT value FROM settings WHERE key = 'app'") { $0.string(0) }
        guard let raw = rows.first, var settings = Self.decode(AppSettings.self, from: raw) else {
            return .default
        }
        settings.apiKey = LLMKeyStore.value()
        return settings
    }

    public func saveSettings(_ settings: AppSettings) throws {
        var stored = settings
        stored.apiKey = ""
        try db.run("""
        INSERT INTO settings (key, value) VALUES ('app', ?)
        ON CONFLICT(key) DO UPDATE SET value = excluded.value
        """, [Self.encode(stored)])

        LLMKeyStore.set(settings.apiKey)
    }

    // MARK: - Stats

    public func counts() throws -> (contacts: Int, documents: Int, recipes: Int) {
        (
            try db.scalar("SELECT COUNT(*) FROM contacts"),
            try db.scalar("SELECT COUNT(*) FROM documents"),
            try db.scalar("SELECT COUNT(*) FROM recipes")
        )
    }

    // MARK: - Helpers

    static func encode<T: Encodable>(_ value: T) -> String {
        guard let data = try? JSONEncoder().encode(value) else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }

    static func decode<T: Decodable>(_ type: T.Type, from string: String) -> T? {
        guard let data = string.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
