import Foundation

public struct ArchivedTaskRecord: Codable, Sendable, Hashable {
    public let threadId: String
    public let taskId: String
    public let archivedAt: Date

    public init(threadId: String, taskId: String, archivedAt: Date = Date()) {
        self.threadId = threadId
        self.taskId = taskId
        self.archivedAt = archivedAt
    }
}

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
            created_at REAL NOT NULL,
            stage TEXT NOT NULL DEFAULT '潜在客户',
            followup_cycle_days INTEGER NOT NULL DEFAULT 30,
            last_contact_at REAL,
            next_followup_at REAL,
            updated_at REAL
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
            created_at REAL NOT NULL,
            task_id TEXT,
            quick_replies TEXT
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
            end REAL NOT NULL,
            contact_id TEXT NOT NULL DEFAULT '',
            matter_id TEXT NOT NULL DEFAULT '',
            status TEXT NOT NULL DEFAULT 'scheduled',
            location TEXT NOT NULL DEFAULT '',
            source TEXT NOT NULL DEFAULT 'manual'
        );

        CREATE TABLE IF NOT EXISTS matters (
            id TEXT PRIMARY KEY,
            contact_id TEXT NOT NULL DEFAULT '',
            title TEXT NOT NULL,
            category TEXT NOT NULL DEFAULT '其他',
            stage TEXT NOT NULL DEFAULT '在办',
            status TEXT NOT NULL DEFAULT 'active',
            court TEXT NOT NULL DEFAULT '',
            case_no TEXT NOT NULL DEFAULT '',
            summary TEXT NOT NULL DEFAULT '',
            next_deadline_at REAL,
            created_at REAL NOT NULL,
            updated_at REAL NOT NULL,
            closed_at REAL
        );

        CREATE TABLE IF NOT EXISTS deliverables (
            id TEXT PRIMARY KEY,
            type TEXT NOT NULL DEFAULT '',
            title TEXT NOT NULL DEFAULT '',
            path TEXT,
            url TEXT,
            contact_id TEXT NOT NULL DEFAULT '',
            created_at REAL NOT NULL
        );

        CREATE TABLE IF NOT EXISTS archived_tasks (
            thread_id TEXT NOT NULL,
            task_id TEXT NOT NULL,
            archived_at REAL NOT NULL,
            PRIMARY KEY (thread_id, task_id)
        );

        CREATE TABLE IF NOT EXISTS thought_maps (
            message_id TEXT PRIMARY KEY,
            thread_id TEXT NOT NULL DEFAULT 'group',
            task_id TEXT,
            payload TEXT NOT NULL,
            updated_at REAL NOT NULL
        );
        CREATE TABLE IF NOT EXISTS thought_map_versions (
            version_id TEXT PRIMARY KEY,
            message_id TEXT NOT NULL,
            saved_at REAL NOT NULL,
            payload TEXT NOT NULL
        );
        CREATE INDEX IF NOT EXISTS idx_thought_map_versions_message
            ON thought_map_versions(message_id, saved_at);
        CREATE TABLE IF NOT EXISTS custom_skills (
            id TEXT PRIMARY KEY,
            payload TEXT NOT NULL,
            updated_at REAL NOT NULL
        );
        CREATE TABLE IF NOT EXISTS favorite_skills (
            skill_id TEXT PRIMARY KEY,
            created_at REAL NOT NULL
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
            "ALTER TABLE messages ADD COLUMN thread_id TEXT NOT NULL DEFAULT 'group'",
            "ALTER TABLE messages ADD COLUMN task_id TEXT",
            "ALTER TABLE messages ADD COLUMN quick_replies TEXT",
            "ALTER TABLE messages ADD COLUMN case_items TEXT",
            "ALTER TABLE messages ADD COLUMN context_text TEXT",
            "ALTER TABLE contacts ADD COLUMN stage TEXT NOT NULL DEFAULT '潜在客户'",
            "ALTER TABLE contacts ADD COLUMN followup_cycle_days INTEGER NOT NULL DEFAULT 30",
            "ALTER TABLE contacts ADD COLUMN last_contact_at REAL",
            "ALTER TABLE contacts ADD COLUMN next_followup_at REAL",
            "ALTER TABLE contacts ADD COLUMN updated_at REAL",
            "ALTER TABLE events ADD COLUMN contact_id TEXT NOT NULL DEFAULT ''",
            "ALTER TABLE events ADD COLUMN matter_id TEXT NOT NULL DEFAULT ''",
            "ALTER TABLE events ADD COLUMN status TEXT NOT NULL DEFAULT 'scheduled'",
            "ALTER TABLE events ADD COLUMN location TEXT NOT NULL DEFAULT ''",
            "ALTER TABLE events ADD COLUMN source TEXT NOT NULL DEFAULT 'manual'"
        ]
        for sql in alters {
            try? db.exec(sql)
        }

        // 补齐旧数据的客户阶段/维护日期与事件状态。
        try? db.exec("""
        UPDATE contacts SET stage = CASE WHEN stage = '' OR stage IS NULL THEN '潜在客户' ELSE stage END,
               followup_cycle_days = CASE WHEN followup_cycle_days IS NULL OR followup_cycle_days < 1 THEN 30 ELSE followup_cycle_days END,
               updated_at = COALESCE(updated_at, last_contact_at, created_at),
               next_followup_at = COALESCE(next_followup_at,
                   (CAST(COALESCE(last_contact_at, created_at) + followup_cycle_days * 86400 AS REAL)))
        WHERE next_followup_at IS NULL
        """)
        try? db.exec("""
        UPDATE events SET status = 'scheduled' WHERE status IS NULL OR status = '';
        UPDATE events SET source = 'manual' WHERE source IS NULL OR source = '';
        """)

        // 一次性清理早期版本写入的演示数据，避免假客户/假日程出现在真实工作台。
        if try db.scalar("SELECT COUNT(*) FROM settings WHERE key = 'demo_cleanup_v2'") == 0 {
            let seededContacts = try db.query("SELECT id FROM contacts WHERE (name = '张伟' AND phone = '138-0000-1234') OR (name = '李娜' AND phone = '139-0000-5678') OR (name = '陈建国' AND company = '陈氏餐饮管理有限公司')") { $0.string(0) }
            for id in seededContacts {
                try? db.run("DELETE FROM activities WHERE contact_id = ?", [id])
                try? db.run("DELETE FROM contacts WHERE id = ?", [id])
            }
            for title in ["发送邮件：劳动仲裁材料", "发布今日视频：调岗降薪，员工能拒绝吗", "客户跟进：李娜 3 天未回复"] {
                try? db.run("DELETE FROM approvals WHERE title = ? AND status = 'pending'", [title])
            }
            for title in ["客户面谈 · 张伟", "内容选题确认", "律师函出稿 · 张伟", "合同审查 · 陈氏餐饮", "视频审片", "日终总结", "李娜面谈", "仲裁开庭准备", "法规更新检索"] {
                try? db.run("DELETE FROM events WHERE title = ? AND detail NOT LIKE '%用户%'", [title])
            }
            try? db.run("DELETE FROM messages WHERE role = 'assistant' AND assistant_id = 'chief' AND text LIKE '早上好。我是小律，你的总控助理。%'")
            for (id, _) in [("chief", ""), ("content", ""), ("client", ""), ("document", ""), ("schedule", ""), ("intel", "")] {
                try? db.run("UPDATE assistants SET current_task = '', next_task = '' WHERE id = ? AND current_task NOT LIKE '%成片%'", [id])
            }
            try? db.run("INSERT INTO settings (key, value) VALUES ('demo_cleanup_v2', '1') ON CONFLICT(key) DO UPDATE SET value = excluded.value")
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
        SELECT id, name, company, phone, wechat, email, type, tags, source, note, created_at,
               stage, followup_cycle_days, last_contact_at, next_followup_at, updated_at
        FROM contacts ORDER BY created_at DESC
        """) { row in
            let createdAt = row.date(10)
            return Contact(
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
                createdAt: createdAt,
                stage: row.string(11).isEmpty ? "潜在客户" : row.string(11),
                followupCycleDays: max(1, row.int(12) == 0 ? 30 : row.int(12)),
                lastContactAt: row.optionalDouble(13).map(Date.init(timeIntervalSince1970:)),
                nextFollowupAt: row.optionalDouble(14).map(Date.init(timeIntervalSince1970:)),
                updatedAt: row.optionalDouble(15).map(Date.init(timeIntervalSince1970:)) ?? createdAt
            )
        }
    }

    public func contact(id: String) throws -> Contact? {
        try contacts().first { $0.id == id }
    }

    public func addContact(_ contact: Contact) throws {
        var normalized = contact
        if normalized.nextFollowupAt == nil {
            let base = normalized.lastContactAt ?? normalized.createdAt
            normalized.nextFollowupAt = Calendar.current.date(byAdding: .day, value: normalized.followupCycleDays, to: base)
        }
        normalized.updatedAt = normalized.updatedAt == normalized.createdAt ? Date() : normalized.updatedAt
        try db.run("""
        INSERT INTO contacts (id, name, company, phone, wechat, email, type, tags, source, note, created_at,
                              stage, followup_cycle_days, last_contact_at, next_followup_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        """, [
            normalized.id, normalized.name, normalized.company, normalized.phone, normalized.wechat,
            normalized.email, normalized.type, normalized.tags, normalized.source, normalized.note,
            normalized.createdAt, normalized.stage, normalized.followupCycleDays,
            normalized.lastContactAt, normalized.nextFollowupAt, normalized.updatedAt
        ])
        try addActivity(ClientActivity(
            contactId: normalized.id,
            kind: "note",
            title: "创建客户",
            detail: "来源：\(normalized.source)",
            createdAt: normalized.createdAt
        ))
    }

    public func updateContact(_ contact: Contact) throws {
        var normalized = contact
        normalized.followupCycleDays = max(1, normalized.followupCycleDays)
        normalized.updatedAt = Date()
        try db.run("""
        UPDATE contacts SET name = ?, company = ?, phone = ?, wechat = ?, email = ?,
               type = ?, tags = ?, source = ?, note = ?, stage = ?,
               followup_cycle_days = ?, last_contact_at = ?, next_followup_at = ?, updated_at = ?
        WHERE id = ?
        """, [
            normalized.name, normalized.company, normalized.phone, normalized.wechat,
            normalized.email, normalized.type, normalized.tags, normalized.source,
            normalized.note, normalized.stage, normalized.followupCycleDays,
            normalized.lastContactAt, normalized.nextFollowupAt, normalized.updatedAt,
            normalized.id
        ])
    }

    /// 记录一次有效联系：刷新最近联系时间，并按维护周期滚动下次维护日期。
    @discardableResult
    public func recordContact(contactId: String, note: String = "", at date: Date = Date()) throws -> Contact? {
        guard var contact = try contact(id: contactId) else { return nil }
        contact.lastContactAt = date
        contact.nextFollowupAt = Calendar.current.date(byAdding: .day, value: contact.followupCycleDays, to: date)
        contact.updatedAt = date
        try updateContact(contact)
        try addActivity(ClientActivity(
            contactId: contactId,
            kind: "contact",
            title: note.isEmpty ? "记录联系" : "联系客户",
            detail: note,
            createdAt: date
        ))
        return contact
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
        try db.run("DELETE FROM activities WHERE contact_id = ?", [id])
        try db.run("DELETE FROM matters WHERE contact_id = ?", [id])
        try db.run("DELETE FROM contacts WHERE id = ?", [id])
    }

    // MARK: - Matters

    public func matters(contactId: String? = nil) throws -> [Matter] {
        let sql = """
        SELECT id, contact_id, title, category, stage, status, court, case_no, summary,
               next_deadline_at, created_at, updated_at, closed_at
        FROM matters
        \(contactId == nil ? "" : "WHERE contact_id = ?")
        ORDER BY CASE WHEN status = 'closed' THEN 1 ELSE 0 END, COALESCE(next_deadline_at, 9e18) ASC, created_at DESC
        """
        return try db.query(sql, contactId.map { [$0] } ?? []) { row in
            let createdAt = row.date(10)
            return Matter(
                id: row.string(0),
                contactId: row.string(1),
                title: row.string(2),
                category: row.string(3),
                stage: row.string(4),
                status: row.string(5),
                court: row.string(6),
                caseNo: row.string(7),
                summary: row.string(8),
                nextDeadlineAt: row.optionalDouble(9).map(Date.init(timeIntervalSince1970:)),
                createdAt: createdAt,
                updatedAt: row.optionalDouble(11).map(Date.init(timeIntervalSince1970:)) ?? createdAt,
                closedAt: row.optionalDouble(12).map(Date.init(timeIntervalSince1970:))
            )
        }
    }

    public func addMatter(_ matter: Matter) throws {
        try db.run("""
        INSERT INTO matters (id, contact_id, title, category, stage, status, court, case_no, summary,
                             next_deadline_at, created_at, updated_at, closed_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        """, [
            matter.id, matter.contactId, matter.title, matter.category, matter.stage,
            matter.status, matter.court, matter.caseNo, matter.summary,
            matter.nextDeadlineAt, matter.createdAt, matter.updatedAt, matter.closedAt
        ])
        if !matter.contactId.isEmpty {
            try? addActivity(ClientActivity(
                contactId: matter.contactId,
                kind: "note",
                title: "新建事项 · \(matter.title)",
                detail: matter.category + (matter.summary.isEmpty ? "" : " · \(matter.summary)"),
                createdAt: matter.createdAt
            ))
        }
    }

    public func updateMatter(_ matter: Matter) throws {
        var updated = matter
        updated.updatedAt = Date()
        if updated.status == "closed" && updated.closedAt == nil {
            updated.closedAt = Date()
        }
        try db.run("""
        UPDATE matters SET contact_id = ?, title = ?, category = ?, stage = ?, status = ?,
               court = ?, case_no = ?, summary = ?, next_deadline_at = ?,
               updated_at = ?, closed_at = ?
        WHERE id = ?
        """, [
            updated.contactId, updated.title, updated.category, updated.stage, updated.status,
            updated.court, updated.caseNo, updated.summary, updated.nextDeadlineAt,
            updated.updatedAt, updated.closedAt, updated.id
        ])
    }

    public func deleteMatter(id: String) throws {
        try db.run("DELETE FROM matters WHERE id = ?", [id])
    }

    // MARK: - Deliverables

    public func deliverables(limit: Int = 200) throws -> [DeliverableItem] {
        try db.query("""
        SELECT id, type, title, path, url, contact_id, created_at
        FROM deliverables ORDER BY created_at DESC LIMIT ?
        """, [limit]) { row in
            DeliverableItem(
                id: row.string(0),
                type: row.string(1),
                title: row.string(2),
                path: row.optionalString(3),
                url: row.optionalString(4),
                contactId: row.string(5).isEmpty ? nil : row.string(5),
                createdAt: row.date(6)
            )
        }
    }

    public func addDeliverable(_ item: DeliverableItem) throws {
        try db.run("""
        INSERT INTO deliverables (id, type, title, path, url, contact_id, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            type = excluded.type, title = excluded.title, path = excluded.path,
            url = excluded.url, contact_id = excluded.contact_id
        """, [
            item.id, item.type, item.title, item.path, item.url,
            item.contactId ?? "", item.createdAt
        ])
    }

    public func deleteDeliverable(id: String) throws {
        try db.run("DELETE FROM deliverables WHERE id = ?", [id])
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
        SELECT id, title, detail, kind, assistant_id, start, end,
               contact_id, matter_id, status, location, source
        FROM events ORDER BY start ASC
        """) { row in
            WorkEvent(
                id: row.string(0),
                title: row.string(1),
                detail: row.string(2),
                kind: row.string(3),
                assistantId: row.string(4),
                start: row.date(5),
                end: row.date(6),
                contactId: row.string(7),
                matterId: row.string(8),
                status: row.string(9).isEmpty ? "scheduled" : row.string(9),
                location: row.string(10),
                source: row.string(11).isEmpty ? "manual" : row.string(11)
            )
        }
    }

    public func addEvent(_ event: WorkEvent) throws {
        try db.run("""
        INSERT INTO events (id, title, detail, kind, assistant_id, start, end,
                            contact_id, matter_id, status, location, source)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        """, [
            event.id, event.title, event.detail, event.kind, event.assistantId,
            event.start, event.end, event.contactId, event.matterId,
            event.status, event.location, event.source
        ])
    }

    public func updateEvent(_ event: WorkEvent) throws {
        try db.run("""
        UPDATE events SET title = ?, detail = ?, kind = ?, assistant_id = ?, start = ?, end = ?,
               contact_id = ?, matter_id = ?, status = ?, location = ?, source = ?
        WHERE id = ?
        """, [
            event.title, event.detail, event.kind, event.assistantId, event.start, event.end,
            event.contactId, event.matterId, event.status, event.location, event.source,
            event.id
        ])
    }

    public func deleteEvent(id: String) throws {
        try db.run("DELETE FROM events WHERE id = ?", [id])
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
        // 取最新 limit 条，再按时间升序返回；旧实现 LIMIT 从头截断，
        // 会话超过 200 条后会让新消息从界面、Hub 同步和任务回复中消失。
        let rows = try db.query("""
        SELECT id, role, assistant_id, text, created_at, media_path, media_kind, thread_id, task_id, quick_replies, case_items, context_text
        FROM (
            SELECT id, role, assistant_id, text, created_at, media_path, media_kind, thread_id, task_id, quick_replies, case_items, context_text,
                   rowid AS rid
            FROM messages
            ORDER BY created_at DESC, rowid DESC
            LIMIT ?
        )
        ORDER BY created_at ASC, rid ASC
        """, [limit]) { row in
            let quickReplies: [String]?
            if let raw = row.optionalString(9),
               let data = raw.data(using: .utf8) {
                quickReplies = try? JSONDecoder().decode([String].self, from: data)
            } else {
                quickReplies = nil
            }
            let caseItems: [CaseSearchItem]?
            if let raw = row.optionalString(10),
               let data = raw.data(using: .utf8) {
                caseItems = try? JSONDecoder().decode([CaseSearchItem].self, from: data)
            } else {
                caseItems = nil
            }
            return ChatMessage(
                id: row.string(0),
                role: row.string(1),
                assistantId: row.optionalString(2),
                text: row.string(3),
                contextText: row.optionalString(11),
                createdAt: row.date(4),
                mediaPath: row.optionalString(5),
                mediaKind: row.optionalString(6),
                threadId: row.string(7),
                taskId: row.optionalString(8),
                quickReplies: quickReplies,
                caseItems: caseItems
            )
        }
        return rows
    }

    public func appendMessage(_ message: ChatMessage) throws {
        let quickJSON: String?
        if let quickReplies = message.quickReplies,
           let data = try? JSONEncoder().encode(quickReplies) {
            quickJSON = String(data: data, encoding: .utf8)
        } else {
            quickJSON = nil
        }
        let caseJSON: String?
        if let caseItems = message.caseItems,
           let data = try? JSONEncoder().encode(caseItems) {
            caseJSON = String(data: data, encoding: .utf8)
        } else {
            caseJSON = nil
        }
        try db.run("""
        INSERT INTO messages (id, role, assistant_id, text, created_at, media_path, media_kind, thread_id, task_id, quick_replies, case_items, context_text)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        """, [
            message.id, message.role, message.assistantId, message.text,
            message.createdAt, message.mediaPath, message.mediaKind, message.threadId,
            message.taskId, quickJSON, caseJSON, message.contextText
        ])
    }

    // MARK: - 思路脑图

    public func thoughtMap(messageId: String) throws -> ThoughtMapDocument? {
        let rows = try db.query("SELECT payload FROM thought_maps WHERE message_id = ?", [messageId]) { row in
            row.string(0)
        }
        guard let raw = rows.first, let data = raw.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(ThoughtMapDocument.self, from: data)
    }

    /// 保存思路脑图，并自动追加一条带时间与变更细节的版本记录。
    /// - Parameters:
    ///   - source: 版本来源；留空时首次生成记为 AI 生成，其余记为律师保存。
    ///   - changeNote: 额外说明（例如“恢复到某时间版本”），会显示在变更细节最前面。
    public func saveThoughtMap(
        _ map: ThoughtMapDocument,
        source: ThoughtMapVersionSource? = nil,
        changeNote: String? = nil
    ) throws {
        let previous = try? thoughtMap(messageId: map.messageId)
        let data = try JSONEncoder().encode(map)
        guard let raw = String(data: data, encoding: .utf8) else { return }
        try db.run("""
        INSERT INTO thought_maps (message_id, thread_id, task_id, payload, updated_at)
        VALUES (?, ?, ?, ?, ?)
        ON CONFLICT(message_id) DO UPDATE SET
            thread_id = excluded.thread_id,
            task_id = excluded.task_id,
            payload = excluded.payload,
            updated_at = excluded.updated_at
        """, [map.messageId, map.threadId, map.taskId, raw, map.updatedAt.timeIntervalSince1970])

        let resolvedSource: ThoughtMapVersionSource
        if let source {
            resolvedSource = source
        } else if previous == nil {
            resolvedSource = map.revisedByLawyer ? .edited : .generated
        } else {
            resolvedSource = .edited
        }
        var changes = ThoughtMapDiff.describeChanges(from: previous?.root, to: map.root)
        if let changeNote, !changeNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            changes.insert(changeNote, at: 0)
        }
        let version = ThoughtMapVersion(
            messageId: map.messageId,
            savedAt: Date(),
            root: map.root,
            source: resolvedSource,
            changeSummary: changes.joined(separator: "；"),
            changes: changes,
            revisionCount: map.revisionCount
        )
        try saveThoughtMapVersion(version)
    }

    public func saveThoughtMapVersion(_ version: ThoughtMapVersion) throws {
        let data = try JSONEncoder().encode(version)
        guard let raw = String(data: data, encoding: .utf8) else { return }
        try db.run("""
        INSERT OR REPLACE INTO thought_map_versions (version_id, message_id, saved_at, payload)
        VALUES (?, ?, ?, ?)
        """, [version.id, version.messageId, version.savedAt.timeIntervalSince1970, raw])
    }

    /// 某条思路脑图的所有时间版本，按保存时间从新到旧。
    public func thoughtMapVersions(messageId: String) throws -> [ThoughtMapVersion] {
        let rows = try db.query(
            "SELECT payload FROM thought_map_versions WHERE message_id = ? ORDER BY saved_at DESC, rowid DESC",
            [messageId]
        ) { row in row.string(0) }
        return rows.compactMap { raw in
            guard let data = raw.data(using: .utf8) else { return nil }
            return try? JSONDecoder().decode(ThoughtMapVersion.self, from: data)
        }
    }

    public func thoughtMapVersion(id: String) throws -> ThoughtMapVersion? {
        let rows = try db.query(
            "SELECT payload FROM thought_map_versions WHERE version_id = ?",
            [id]
        ) { row in row.string(0) }
        guard let raw = rows.first, let data = raw.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(ThoughtMapVersion.self, from: data)
    }

    /// 恢复到指定历史版本：把该版本脑图写回当前脑图，并追加一条“恢复历史版本”的新版本记录。
    @discardableResult
    public func restoreThoughtMap(messageId: String, versionId: String) throws -> ThoughtMapDocument? {
        guard let current = try thoughtMap(messageId: messageId),
              let target = try thoughtMapVersion(id: versionId),
              target.messageId == messageId else {
            return nil
        }
        var restored = current
        restored.root = target.root
        restored.updatedAt = Date()
        restored.revisedByLawyer = true
        restored.revisionCount = current.revisionCount + 1
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let note = "恢复到 \(formatter.string(from: target.savedAt)) 的版本"
        try saveThoughtMap(restored, source: .restored, changeNote: note)
        return restored
    }

    public func deleteThoughtMapVersions(messageId: String) throws {
        try db.run("DELETE FROM thought_map_versions WHERE message_id = ?", [messageId])
    }

    public func deleteThoughtMap(messageId: String) throws {
        try db.run("DELETE FROM thought_maps WHERE message_id = ?", [messageId])
        try db.run("DELETE FROM thought_map_versions WHERE message_id = ?", [messageId])
    }

    public func deleteThoughtMaps(threadId: String, taskId: String) throws {
        let messageIDs = try db.query(
            "SELECT message_id FROM thought_maps WHERE thread_id = ? AND task_id = ?",
            [threadId, taskId]
        ) { row in row.string(0) }
        try db.run("DELETE FROM thought_maps WHERE thread_id = ? AND task_id = ?", [threadId, taskId])
        for id in messageIDs {
            try db.run("DELETE FROM thought_map_versions WHERE message_id = ?", [id])
        }
    }

    // MARK: - 律师自定义技能

    public func customSkills() throws -> [CustomSkill] {
        let rows = try db.query("SELECT payload FROM custom_skills ORDER BY updated_at DESC, rowid DESC") { row in
            row.string(0)
        }
        return rows.compactMap { raw in
            guard let data = raw.data(using: .utf8) else { return nil }
            return try? JSONDecoder().decode(CustomSkill.self, from: data)
        }
    }

    public func customSkill(id: String) throws -> CustomSkill? {
        let rows = try db.query("SELECT payload FROM custom_skills WHERE id = ?", [id]) { row in
            row.string(0)
        }
        guard let raw = rows.first, let data = raw.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(CustomSkill.self, from: data)
    }

    public func saveCustomSkill(_ skill: CustomSkill) throws {
        let data = try JSONEncoder().encode(skill)
        guard let raw = String(data: data, encoding: .utf8) else { return }
        try db.run("""
        INSERT INTO custom_skills (id, payload, updated_at)
        VALUES (?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            payload = excluded.payload,
            updated_at = excluded.updated_at
        """, [skill.id, raw, skill.updatedAt.timeIntervalSince1970])
    }

    public func deleteCustomSkill(id: String) throws {
        try db.run("DELETE FROM custom_skills WHERE id = ?", [id])
        try db.run("DELETE FROM favorite_skills WHERE skill_id = ?", [id])
    }

    // MARK: - 常用技能收藏

    public func favoriteSkillIDs() throws -> [String] {
        try db.query("SELECT skill_id FROM favorite_skills ORDER BY created_at DESC") { row in
            row.string(0)
        }
    }

    public func setFavoriteSkill(id: String, favorite: Bool) throws {
        if favorite {
            try db.run("INSERT OR REPLACE INTO favorite_skills (skill_id, created_at) VALUES (?, ?)",
                       [id, Date().timeIntervalSince1970])
        } else {
            try db.run("DELETE FROM favorite_skills WHERE skill_id = ?", [id])
        }
    }

    /// 切换收藏状态，返回切换后是否为常用。
    @discardableResult
    public func toggleFavoriteSkill(id: String) throws -> Bool {
        let existing = try db.query("SELECT 1 FROM favorite_skills WHERE skill_id = ?", [id]) { _ in true }
        let nowFavorite = existing.isEmpty
        try setFavoriteSkill(id: id, favorite: nowFavorite)
        return nowFavorite
    }

    // MARK: - Archived chat tasks

    public func archivedTasks() throws -> [ArchivedTaskRecord] {
        try db.query("SELECT thread_id, task_id, archived_at FROM archived_tasks ORDER BY archived_at DESC") { row in
            ArchivedTaskRecord(
                threadId: row.string(0),
                taskId: row.string(1),
                archivedAt: row.date(2)
            )
        }
    }

    public func archiveTask(threadId: String, taskId: String) throws {
        try db.run("""
        INSERT OR REPLACE INTO archived_tasks (thread_id, task_id, archived_at)
        VALUES (?, ?, ?)
        """, [threadId, taskId, Date()])
    }

    public func unarchiveTask(threadId: String, taskId: String) throws {
        try db.run("DELETE FROM archived_tasks WHERE thread_id = ? AND task_id = ?", [threadId, taskId])
    }

    public func deleteMessages(ids: [String]) throws {
        guard !ids.isEmpty else { return }
        let placeholders = Array(repeating: "?", count: ids.count).joined(separator: ",")
        try db.run("DELETE FROM messages WHERE id IN (\(placeholders))", ids)
    }

    public func updateMessageText(id: String, text: String) throws {
        try db.run("UPDATE messages SET text = ? WHERE id = ?", [text, id])
    }

    public func deleteArchivedTask(threadId: String, taskId: String) throws {
        try db.run("DELETE FROM archived_tasks WHERE thread_id = ? AND task_id = ?", [threadId, taskId])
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
