import Foundation
// This module has types named after some of the system calls.
#if canImport(Glibc)
import Glibc
private let closeFile = Glibc.close, writeBytes = Glibc.write, renameFile = Glibc.rename, linkFile = Glibc.link
#elseif canImport(Musl)
import Musl
private let closeFile = Musl.close, writeBytes = Musl.write, renameFile = Musl.rename, linkFile = Musl.link
#elseif canImport(Darwin)
import Darwin
private let closeFile = Darwin.close, writeBytes = Darwin.write, renameFile = Darwin.rename, linkFile = Darwin.link
#endif

// How models are saved.
//
// Each store is one text file: a header line, then one JSON object per model:
//
//     {"format":"omnikit-swiftdata","records":1,"version":1}
//     {"entity":"Bookmark","id":"…","values":{"port":70,"title":"Home"}}
//
// The file is always replaced as a whole, so a crash leaves the old or the new version. Anything
// this version of the app does not understand is written back unchanged.

/// What `@Model` generates for a class. Do not adopt it by hand.
public protocol PersistentModel: AnyObject, Hashable, Identifiable {
    init(_omniValues values: _ModelValues) throws
    func _omniEncode(to values: _ModelEncoder)
    /// `false` when a stored property cannot report edits. Such models are compared on every save.
    static var _omniReportsEveryEdit: Bool { get }
}

public enum ModelStoreError: LocalizedError {
    case missingValue(entity: String, property: String)
    case duplicateEntity(String)
    case readOnly(URL)
    case busy(URL)
    case unreadable(URL, reason: String)
    case noDirectory(URL, reason: String)
    case system(URL, action: String, code: Int32)

    public var errorDescription: String? {
        switch self {
        case .missingValue(let entity, let property):
            "\(entity).\(property) has no saved value and no default value."
        case .duplicateEntity(let name): "Two model classes are named \(name). Names must be unique in a store."
        case .readOnly(let url): "\(url.path) was opened with allowsSave: false."
        case .busy(let url): "Another process keeps \(url.path) locked."
        case .unreadable(let url, let reason):
            "\(url.path) cannot be read (\(reason)) or moved aside, so nothing is written to it."
        case .noDirectory(let url, let reason): "Could not create the folder \(url.path): \(reason)"
        case .system(let url, let action, let code):
            "Could not \(action) \(url.path): \(String(cString: strerror(code)))."
        }
    }
}

/// Names the folder that holds the app's data. The renderer sets it before it creates the app.
public enum _OmniApplication {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var storedIdentifier: String?

    public static var identifier: String {
        get {
            lock.withLock { storedIdentifier } ?? Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName
        }
        set { lock.withLock { storedIdentifier = newValue } }
    }

    /// `$XDG_DATA_HOME/<app id>`, or the same in `~/.local/share`.
    static var dataDirectory: URL {
        let environment = ProcessInfo.processInfo.environment["XDG_DATA_HOME"] ?? ""
        // The XDG specification says to ignore relative paths.
        let base = environment.hasPrefix("/") ? URL(fileURLWithPath: environment, isDirectory: true)
            : FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/share", isDirectory: true)
        return base.appendingPathComponent(identifier.replacingOccurrences(of: "/", with: "-"), isDirectory: true)
    }
}

/// Problems that no caller is there to catch.
enum _ModelLog {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var reported: Set<String> = []
    nonisolated(unsafe) static var handler: (String) -> Void = { message in
        FileHandle.standardError.write(Data("[SwiftData] \(message)\n".utf8))
    }

    static func report(_ message: String) { handler(message) }

    static func reportOnce(_ message: String) {
        if lock.withLock({ reported.insert(message).inserted }) { handler(message) }
    }
}

// MARK: - Values

private protocol _OptionalValue { static var wrappedType: Any.Type { get } }
extension Optional: _OptionalValue { static var wrappedType: Any.Type { Wrapped.self } }

/// An object can change without its owner noticing.
private func _isObject(_ type: Any.Type) -> Bool {
    ((type as? any _OptionalValue.Type)?.wrappedType ?? type) is AnyObject.Type
}

struct _ModelKey: CodingKey, Hashable {
    let stringValue: String
    var intValue: Int? { nil }
    init(_ value: String) { stringValue = value }
    init(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
}

/// Any JSON value. It keeps values that belong to another version of the app.
enum _JSONValue: Codable {
    case null, bool(Bool), integer(Int64), unsigned(UInt64), decimal(Decimal), double(Double), string(String)
    case array([_JSONValue]), object([String: _JSONValue])

    init(from decoder: any Decoder) throws {
        let value = try decoder.singleValueContainer()
        if value.decodeNil() { self = .null }
        else if let bool = try? value.decode(Bool.self) { self = .bool(bool) }
        else if let integer = try? value.decode(Int64.self) { self = .integer(integer) }
        else if let unsigned = try? value.decode(UInt64.self) { self = .unsigned(unsigned) }
        else if let string = try? value.decode(String.self) { self = .string(string) }
        else if let array = try? value.decode([_JSONValue].self) { self = .array(array) }
        else if let object = try? value.decode([String: _JSONValue].self) { self = .object(object) }
        else if let decimal = try? value.decode(Decimal.self) { self = .decimal(decimal) }
        else { self = .double(try value.decode(Double.self)) }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .integer(let value): try container.encode(value)
        case .unsigned(let value): try container.encode(value)
        case .decimal(let value): try container.encode(value)
        case .double(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }
}

/// Collects the property values of one model.
public final class _ModelEncoder {
    private let entity: String
    fileprivate var values: [String: any Encodable] = [:]
    fileprivate(set) var containsObject = false

    init(entity: String) { self.entity = entity }

    public func set<T>(_ key: String, _ value: T) {
        guard T.self is any Decodable.Type, let encodable = value as? any Encodable else {
            _ModelLog.reportOnce("\(entity).\(key) is not saved, because \(T.self) is not Codable. "
                + "Make it Codable, or mark the property @Transient.")
            return
        }
        if _isObject(T.self) { containsObject = true }
        values[key] = encodable
    }
}

/// The saved property values of one model.
public final class _ModelValues {
    private let entity: String
    private let container: KeyedDecodingContainer<_ModelKey>
    private var known: Set<String> = []
    fileprivate(set) var containsObject = false

    fileprivate init(entity: String, container: KeyedDecodingContainer<_ModelKey>) {
        self.entity = entity
        self.container = container
    }

    public func value<T>(_ key: String) throws -> T {
        if let value: T = try saved(key) { return value }
        if let type = T.self as? any ExpressibleByNilLiteral.Type { return type.init(nilLiteral: ()) as! T }
        // Relationships and other lists that are never saved start empty.
        if !(T.self is any Decodable.Type), let type = T.self as? any RangeReplaceableCollection.Type {
            return type.init() as! T
        }
        throw ModelStoreError.missingValue(entity: entity, property: key)
    }

    public func value<T>(_ key: String, default fallback: T) throws -> T { try saved(key) ?? fallback }

    private func saved<T>(_ key: String) throws -> T? {
        guard let type = T.self as? any Decodable.Type else { return nil }
        known.insert(key)
        if _isObject(T.self) { containsObject = true }
        let codingKey = _ModelKey(key)
        guard container.contains(codingKey) else { return nil }
        return try container.decode(type, forKey: codingKey) as? T
    }

    /// Values that no property asked for.
    fileprivate func unknownValues() throws -> [String: _JSONValue] {
        var result: [String: _JSONValue] = [:]
        for key in container.allKeys where !known.contains(key.stringValue) {
            result[key.stringValue] = try container.decode(_JSONValue.self, forKey: key)
        }
        return result
    }
}

// MARK: - Lines

private struct _StoreHeader: Codable {
    static let currentFormat = "omnikit-swiftdata"
    var format = currentFormat
    var records: Int
    var version = 1
}

private struct _EncodedRecord: Encodable {
    let entity: String
    let id: String
    let values: [String: any Encodable]

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: _ModelKey.self)
        try container.encode(entity, forKey: _ModelKey("entity"))
        try container.encode(id, forKey: _ModelKey("id"))
        var nested = container.nestedContainer(keyedBy: _ModelKey.self, forKey: _ModelKey("values"))
        for (key, value) in values { try nested.encode(value, forKey: _ModelKey(key)) }
    }
}

struct _DecodedRecord: Decodable {
    struct Types: @unchecked Sendable { let byEntity: [String: any PersistentModel.Type] }
    static let typesKey = CodingUserInfoKey(rawValue: "omnikit.model-types")!

    let entity: String
    let id: String
    private(set) var model: (any PersistentModel)?
    private(set) var unknownValues: [String: _JSONValue] = [:]
    private(set) var containsObject = false
    private(set) var failure: (any Error)?

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: _ModelKey.self)
        entity = try container.decode(String.self, forKey: _ModelKey("entity"))
        id = try container.decode(String.self, forKey: _ModelKey("id"))
        let nested = try container.nestedContainer(keyedBy: _ModelKey.self, forKey: _ModelKey("values"))
        let types = decoder.userInfo[Self.typesKey] as? Types
        guard let type = types?.byEntity[entity] else { return }
        do {
            let values = _ModelValues(entity: entity, container: nested)
            let model = try type.init(_omniValues: values)
            unknownValues = try values.unknownValues()
            containsObject = values.containsObject
            self.model = model
        } catch {
            failure = error
        }
    }
}

enum _StoreCoding {
    static func line(for model: any PersistentModel, entity: String, id: String,
                     unknownValues: [String: _JSONValue]) throws -> (line: Data, containsObject: Bool) {
        let encoder = _ModelEncoder(entity: entity)
        model._omniEncode(to: encoder)
        var values: [String: any Encodable] = unknownValues
        values.merge(encoder.values) { _, current in current }
        return (try json(_EncodedRecord(entity: entity, id: id, values: values)), encoder.containsObject)
    }

    static func json(_ value: some Encodable) throws -> Data {
        let encoder = JSONEncoder()
        // Sorted keys make equal models equal bytes. JSON has no line breaks inside strings.
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.nonConformingFloatEncodingStrategy = .convertToString(
            positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        return try encoder.encode(value)
    }

    static func decoder(types: [String: any PersistentModel.Type]) -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.nonConformingFloatDecodingStrategy = .convertFromString(
            positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        decoder.userInfo[_DecodedRecord.typesKey] = _DecodedRecord.Types(byEntity: types)
        return decoder
    }
}

// MARK: - File

/// One store on disk. The app's other instances may use the same file, so every save first
/// takes over what they changed. When two instances edit the same model, the last save wins.
final class _StoreFile {
    private struct Stamp: Equatable {
        let inode: UInt64, size: Int64, seconds: Int, nanoseconds: Int
    }

    private struct Contents {
        var order: [String] = []
        var lines: [String: Data] = [:]

        mutating func set(_ line: Data, for id: String) {
            if lines.updateValue(line, forKey: id) == nil { order.append(id) }
        }

        mutating func remove(_ ids: Set<String>) {
            guard ids.contains(where: { lines[$0] != nil }) else { return }
            for id in ids { lines[id] = nil }
            order.removeAll(where: ids.contains)
        }
    }

    let url: URL
    private let allowsSave: Bool
    /// The file as this instance last read or wrote it.
    private var contents = Contents()
    private var stamp: Stamp?
    /// Set when an unreadable file could be neither copied nor moved.
    private var blocked: (any Error)?

    init(url: URL, allowsSave: Bool) {
        // Replacing a symbolic link would cut it from its target.
        self.url = url.resolvingSymlinksInPath()
        self.allowsSave = allowsSave
    }

    func contains(_ id: String) -> Bool { contents.lines[id] != nil }
    func line(for id: String) -> Data? { contents.lines[id] }

    /// Reads the file. A damaged file is kept aside, and its readable records are still used.
    func load(types: [String: any PersistentModel.Type]) -> [_DecodedRecord] {
        stamp = currentStamp()
        var result = read(types: types)
        do {
            if result.damage != nil, allowsSave {
                try withLock {
                    stamp = currentStamp()
                    result = read(types: types)
                    guard let damage = result.damage else { return }
                    try keepAside(reason: damage, readable: result.contents.order.count)
                    // Put the rest in place now, so that it survives a crash before the next save.
                    try write(result.contents)
                }
            } else if let damage = result.damage {
                _ModelLog.report("\(url.path) is damaged: \(damage).")
            }
        } catch {
            blocked = error
            _ModelLog.report("\(url.path) is damaged, and nothing will be saved to it. \(error.localizedDescription)")
        }
        contents = result.contents
        for case (let record, let failure?) in result.records.map({ ($0, $0.failure) }) {
            // The record stays in the file. A later version of the app may read it again.
            _ModelLog.report("A saved \(record.entity) cannot be loaded and stays in \(url.path): "
                + Self.describe(failure))
        }
        return result.records
    }

    func save(_ changed: [(id: String, line: Data)], deleting deleted: Set<String>) throws {
        guard allowsSave else { throw ModelStoreError.readOnly(url) }
        if let blocked { throw blocked }
        try createDirectory()
        try withLock {
            var next = contents
            let onDisk = currentStamp()
            // A missing file is no reason to drop the records this instance still has.
            if onDisk != stamp, onDisk != nil {
                let result = read(types: [:])
                next = result.contents
                if let damage = result.damage {
                    try keepAside(reason: damage, readable: next.order.count)
                    for id in contents.order where next.lines[id] == nil { next.set(contents.lines[id]!, for: id) }
                }
            }
            next.remove(deleted)
            for (id, line) in changed { next.set(line, for: id) }
            try write(next)
        }
    }

    // MARK: Reading

    private func read(types: [String: any PersistentModel.Type])
        -> (contents: Contents, records: [_DecodedRecord], damage: String?) {
        var result = Contents()
        var records: [_DecodedRecord] = []
        var damage: String?
        let data: Data
        do {
            data = try Self.read(url)
        } catch ModelStoreError.system(_, _, ENOENT) {
            return (result, [], nil)
        } catch {
            return (result, [], error.localizedDescription)
        }

        var lines = data.split(separator: 10, omittingEmptySubsequences: false)
        if lines.last?.isEmpty == true { lines.removeLast() } else { damage = "the last line is cut off" }
        let decoder = _StoreCoding.decoder(types: types)
        var expected: Int?
        if let first = lines.first, let header = try? decoder.decode(_StoreHeader.self, from: Data(first)),
           header.format == _StoreHeader.currentFormat, header.version == 1 {
            expected = header.records
            lines.removeFirst()
        } else {
            damage = "it is not a store this version of the app can read"
        }
        for bytes in lines {
            let line = Data(bytes)
            guard let record = try? decoder.decode(_DecodedRecord.self, from: line), result.lines[record.id] == nil else {
                damage = damage ?? "some records are damaged"
                continue
            }
            result.set(line, for: record.id)
            records.append(record)
        }
        if let expected, expected != result.order.count { damage = damage ?? "records are missing" }
        return (result, records, damage)
    }

    private static func describe(_ error: any Error) -> String {
        guard let error = error as? DecodingError else { return error.localizedDescription }
        switch error {
        case .typeMismatch(let type, let context), .valueNotFound(let type, let context):
            return "\(context.codingPath.last?.stringValue ?? "a value") is not a valid \(type)."
        case .keyNotFound(let key, _): return "\(key.stringValue) is missing."
        case .dataCorrupted(let context):
            return "\(context.codingPath.last?.stringValue ?? "a value") is not valid."
        @unknown default: return "\(error)"
        }
    }

    private static func read(_ url: URL) throws -> Data {
        let file = open(url.path, O_RDONLY | O_CLOEXEC)
        guard file >= 0 else { throw ModelStoreError.system(url, action: "open", code: errno) }
        defer { _ = closeFile(file) }
        do {
            return try FileHandle(fileDescriptor: file, closeOnDealloc: false).readToEnd() ?? Data()
        } catch {
            throw ModelStoreError.system(url, action: "read", code: EIO)
        }
    }

    /// Gives an unreadable file a second name, so that saving cannot overwrite it.
    private func keepAside(reason: String, readable: Int) throws {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let name = "\(url.path).unreadable-\(formatter.string(from: Date()))"
        for attempt in 0..<100 {
            let aside = attempt == 0 ? name : "\(name)-\(attempt)"
            guard access(aside, F_OK) != 0 else { continue }
            guard linkFile(url.path, aside) == 0 || (try? FileManager.default.copyItem(atPath: url.path, toPath: aside)) != nil
                    || renameFile(url.path, aside) == 0 else { break }
            _ModelLog.report("\(url.path) is damaged: \(reason). It is kept as \(aside). "
                + "Records that could still be read: \(readable).")
            return
        }
        throw ModelStoreError.unreadable(url, reason: reason)
    }

    // MARK: Writing

    private func write(_ next: Contents) throws {
        var data = try _StoreCoding.json(_StoreHeader(records: next.order.count))
        data.append(10)
        for id in next.order {
            data.append(next.lines[id]!)
            data.append(10)
        }

        let temporary = url.deletingLastPathComponent()
            .appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString)")
        let file = open(temporary.path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0o600)
        guard file >= 0 else { throw ModelStoreError.system(url, action: "write", code: errno) }
        var code: Int32 = 0
        data.withUnsafeBytes { bytes in
            var offset = 0
            while offset < bytes.count {
                let count = writeBytes(file, bytes.baseAddress! + offset, bytes.count - offset)
                if count < 0, errno == EINTR { continue }
                guard count > 0 else { code = count < 0 ? errno : EIO; return }
                offset += count
            }
        }
        if code == 0, fsync(file) != 0 { code = errno }
        if closeFile(file) != 0, code == 0 { code = errno }
        if code == 0, renameFile(temporary.path, url.path) != 0 { code = errno }
        guard code == 0 else {
            unlink(temporary.path)
            throw ModelStoreError.system(url, action: "write", code: code)
        }
        // The rename itself must reach the disk too.
        let directory = open(url.deletingLastPathComponent().path, O_RDONLY | O_CLOEXEC)
        if directory >= 0 {
            fsync(directory)
            _ = closeFile(directory)
        }
        contents = next
        stamp = currentStamp()
    }

    private func createDirectory() throws {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions: 0o700])
        } catch {
            throw ModelStoreError.noDirectory(url.deletingLastPathComponent(), reason: error.localizedDescription)
        }
    }

    /// The lock sits beside the store, because saving replaces the store itself.
    private func withLock(_ body: () throws -> Void) throws {
        let path = url.path + ".lock"
        let file = open(path, O_RDWR | O_CREAT | O_CLOEXEC, 0o600)
        guard file >= 0 else { throw ModelStoreError.system(url, action: "lock", code: errno) }
        defer { _ = closeFile(file) }
        let deadline = Date().addingTimeInterval(2)
        while flock(file, LOCK_EX | LOCK_NB) != 0 {
            // Some network file systems have no locks. Saving still works there.
            guard errno == EWOULDBLOCK || errno == EINTR else { break }
            guard Date() < deadline else { throw ModelStoreError.busy(url) }
            usleep(10_000)
        }
        try body()
    }

    private func currentStamp() -> Stamp? {
        var info = stat()
        guard stat(url.path, &info) == 0 else { return nil }
        #if canImport(Darwin)
        let time = info.st_mtimespec
        #else
        let time = info.st_mtim
        #endif
        return Stamp(inode: UInt64(info.st_ino), size: Int64(info.st_size), seconds: Int(time.tv_sec),
                     nanoseconds: Int(time.tv_nsec))
    }
}
