import Foundation
import SQLite3

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

public enum DatabaseError: Error, LocalizedError {
    case open(String)
    case prepare(String)
    case step(String)

    public var errorDescription: String? {
        switch self {
        case .open(let message): return "数据库打开失败：\(message)"
        case .prepare(let message): return "SQL 解析失败：\(message)"
        case .step(let message): return "SQL 执行失败：\(message)"
        }
    }
}

public final class Database {
    private var handle: OpaquePointer?

    public init(path: String) throws {
        var pointer: OpaquePointer?
        let rc = sqlite3_open(path, &pointer)
        guard rc == SQLITE_OK, let pointer else {
            let message = pointer.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown"
            if let pointer { sqlite3_close(pointer) }
            throw DatabaseError.open(message)
        }
        handle = pointer
        try exec("PRAGMA journal_mode=WAL;")
        try exec("PRAGMA foreign_keys=ON;")
        try exec("PRAGMA busy_timeout=3000;")
    }

    deinit {
        if let handle {
            sqlite3_close(handle)
        }
    }

    public func exec(_ sql: String) throws {
        guard let handle else { throw DatabaseError.open("connection closed") }
        var errorPointer: UnsafeMutablePointer<CChar>?
        let rc = sqlite3_exec(handle, sql, nil, nil, &errorPointer)
        if rc != SQLITE_OK {
            let message = errorPointer.map { String(cString: $0) } ?? "unknown"
            sqlite3_free(errorPointer)
            throw DatabaseError.step(message)
        }
    }

    public func query<T>(_ sql: String, _ params: [Any?] = [], map: (Row) -> T) throws -> [T] {
        guard let handle else { throw DatabaseError.open("connection closed") }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else {
            throw DatabaseError.prepare(String(cString: sqlite3_errmsg(handle)))
        }
        defer { sqlite3_finalize(statement) }
        try bind(statement, params)

        var rows: [T] = []
        while true {
            let rc = sqlite3_step(statement)
            if rc == SQLITE_ROW {
                if let statement {
                    rows.append(map(Row(statement: statement)))
                }
            } else if rc == SQLITE_DONE {
                break
            } else {
                throw DatabaseError.step(String(cString: sqlite3_errmsg(handle)))
            }
        }
        return rows
    }

    public func run(_ sql: String, _ params: [Any?] = []) throws {
        guard let handle else { throw DatabaseError.open("connection closed") }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else {
            throw DatabaseError.prepare(String(cString: sqlite3_errmsg(handle)))
        }
        defer { sqlite3_finalize(statement) }
        try bind(statement, params)
        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw DatabaseError.step(String(cString: sqlite3_errmsg(handle)))
        }
    }

    public func scalar(_ sql: String, _ params: [Any?] = []) throws -> Int {
        try query(sql, params) { $0.int(0) }.first ?? 0
    }

    private func bind(_ statement: OpaquePointer?, _ params: [Any?]) throws {
        guard let statement else { return }
        for (offset, param) in params.enumerated() {
            let index = Int32(offset + 1)
            switch param {
            case nil:
                sqlite3_bind_null(statement, index)
            case let value as String:
                sqlite3_bind_text(statement, index, value, -1, SQLITE_TRANSIENT)
            case let value as Bool:
                sqlite3_bind_int(statement, index, value ? 1 : 0)
            case let value as Int:
                sqlite3_bind_int64(statement, index, Int64(value))
            case let value as Int64:
                sqlite3_bind_int64(statement, index, value)
            case let value as Double:
                sqlite3_bind_double(statement, index, value)
            case let value as Date:
                sqlite3_bind_double(statement, index, value.timeIntervalSince1970)
            default:
                sqlite3_bind_text(statement, index, String(describing: param ?? ""), -1, SQLITE_TRANSIENT)
            }
        }
    }
}

public struct Row {
    let statement: OpaquePointer

    public func string(_ index: Int32) -> String {
        guard let pointer = sqlite3_column_text(statement, index) else { return "" }
        return String(cString: pointer)
    }

    public func optionalString(_ index: Int32) -> String? {
        guard sqlite3_column_type(statement, index) != SQLITE_NULL,
              let pointer = sqlite3_column_text(statement, index) else {
            return nil
        }
        return String(cString: pointer)
    }

    public func int(_ index: Int32) -> Int {
        Int(sqlite3_column_int64(statement, index))
    }

    public func double(_ index: Int32) -> Double {
        sqlite3_column_double(statement, index)
    }

    public func optionalDouble(_ index: Int32) -> Double? {
        guard sqlite3_column_type(statement, index) != SQLITE_NULL else { return nil }
        return sqlite3_column_double(statement, index)
    }

    public func bool(_ index: Int32) -> Bool {
        int(index) != 0
    }

    public func date(_ index: Int32) -> Date {
        Date(timeIntervalSince1970: double(index))
    }
}
