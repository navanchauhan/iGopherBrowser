import Foundation

// A small, portable SwiftData-like surface: `Schema`, `ModelContainer`, `ModelContext` and
// `@Query`. SwiftDataStore.swift describes how models are saved.

public enum SortOrder: Sendable {
    case forward
    case reverse
}

public struct Schema: @unchecked Sendable {
    public let modelTypes: [Any.Type]

    public init(_ modelTypes: [Any.Type]) {
        self.modelTypes = modelTypes
    }
}

public struct ModelConfiguration: Sendable {
    public let name: String
    public let schema: Schema?
    public let url: URL
    public let isStoredInMemoryOnly: Bool
    public let allowsSave: Bool

    /// Saves in the app's data folder as `<name>.store`, or `default.store` without a name.
    public init(_ name: String? = nil, schema: Schema? = nil, isStoredInMemoryOnly: Bool = false,
                allowsSave: Bool = true) {
        let fileName = (name ?? "default").replacingOccurrences(of: "/", with: "-") + ".store"
        self.name = name ?? "default"
        self.schema = schema
        self.url = isStoredInMemoryOnly ? URL(fileURLWithPath: "/dev/null")
            : _OmniApplication.dataDirectory.appendingPathComponent(fileName)
        self.isStoredInMemoryOnly = isStoredInMemoryOnly
        self.allowsSave = allowsSave
    }

    public init(_ name: String? = nil, schema: Schema? = nil, url: URL, allowsSave: Bool = true) {
        self.name = name ?? url.deletingPathExtension().lastPathComponent
        self.schema = schema
        self.url = url
        self.isStoredInMemoryOnly = false
        self.allowsSave = allowsSave
    }
}

/// Holds the models of a schema. Unless a configuration says otherwise they are read from disk
/// when the container is created, and changes are saved shortly after they happen, on `save()`,
/// and when the app quits.
///
/// With several configurations, each model is stored in the first one whose schema lists it.
public final class ModelContainer: @unchecked Sendable {
    public let schema: Schema
    public let configurations: [ModelConfiguration]
    public let mainContext: ModelContext
    private let store: _ModelStore

    public init(for schema: Schema, configurations: [ModelConfiguration] = []) throws {
        self.schema = schema
        self.configurations = configurations.isEmpty ? [ModelConfiguration(schema: schema)] : configurations
        self.store = try _ModelStore(schema: schema, configurations: self.configurations)
        self.mainContext = ModelContext(schema: schema, store: store)
    }

    public convenience init(for modelTypes: any PersistentModel.Type..., configurations: ModelConfiguration...) throws {
        try self.init(for: Schema(modelTypes), configurations: configurations)
    }

    public convenience init(for modelTypes: [Any.Type], inMemory: Bool = false) throws {
        let schema = Schema(modelTypes)
        let cfg = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory)
        try self.init(for: schema, configurations: [cfg])
    }

    public func makeContext() -> ModelContext {
        ModelContext(schema: schema, store: store)
    }
}

/// Selects and sorts models, for `ModelContext.fetch(_:)`.
public struct FetchDescriptor<T: PersistentModel> {
    public var predicate: Predicate<T>?
    public var sortBy: [SortDescriptor<T>]
    public var fetchLimit: Int?

    public init(predicate: Predicate<T>? = nil, sortBy: [SortDescriptor<T>] = []) {
        self.predicate = predicate
        self.sortBy = sortBy
    }
}

/// Works on the models of a container. All contexts of a container share the same objects.
public final class ModelContext: @unchecked Sendable {
    private let schema: Schema?
    private let allowedTypeIDs: Set<ObjectIdentifier>?
    private let store: _ModelStore
    private let observerID: UUID
    private let lock = NSLock()
    private let runtimeLock = NSLock()
    private var runtimes: [ObjectIdentifier: WeakRuntime] = [:]

    private final class WeakRuntime: @unchecked Sendable {
        weak var value: _UIRuntime?

        init(_ value: _UIRuntime) {
            self.value = value
        }
    }

    public init(schema: Schema? = nil) {
        self.schema = schema
        self.allowedTypeIDs = schema.map { Set($0.modelTypes.map(ObjectIdentifier.init)) }
        self.store = _ModelStore()
        self.observerID = UUID()
        // Capture the runtime at registration time so notifications work even when
        // called outside a build/action context.  Fall back to _current for lazy resolution.
        store.registerObserver(id: observerID) { [weak self, weak capturedRuntime = _UIRuntime._current] in
            self?._notifyRuntimes(capturedRuntime: capturedRuntime)
        }
    }

    init(schema: Schema? = nil, store: _ModelStore) {
        self.schema = schema
        self.allowedTypeIDs = schema.map { Set($0.modelTypes.map(ObjectIdentifier.init)) }
        self.store = store
        self.observerID = UUID()
        store.registerObserver(id: observerID) { [weak self, weak capturedRuntime = _UIRuntime._current] in
            self?._notifyRuntimes(capturedRuntime: capturedRuntime)
        }
    }

    deinit {
        store.unregisterObserver(id: observerID)
    }

    private func _isAllowedType<T: AnyObject>(_ type: T.Type) -> Bool {
        guard let allowedTypeIDs else { return true }
        return allowedTypeIDs.contains(ObjectIdentifier(type))
    }

    public func insert<T: AnyObject>(_ model: T) {
        lock.lock()
        defer { lock.unlock() }
        guard _isAllowedType(T.self) else {
            _ModelLog.reportOnce("\(T.self) was not inserted, because it is not part of the schema.")
            return
        }
        store.insert(model)
    }

    public func delete<T: AnyObject>(_ model: T) {
        lock.lock()
        defer { lock.unlock() }
        store.delete(model)
    }

    public func fetch<T: AnyObject>(_ type: T.Type = T.self) -> [T] {
        lock.lock()
        defer { lock.unlock() }
        guard _isAllowedType(T.self) else { return [] }
        return store.fetch(type)
    }

    public func fetch<T: PersistentModel>(_ descriptor: FetchDescriptor<T>) throws -> [T] {
        var models = fetch(T.self)
        if let predicate = descriptor.predicate { models = try models.filter(predicate.evaluate) }
        if !descriptor.sortBy.isEmpty { models.sort(using: descriptor.sortBy) }
        return descriptor.fetchLimit.map { Array(models.prefix($0)) } ?? models
    }

    /// Writes every change to disk before it returns, property edits included.
    public func save() throws {
        try store.save()
    }

    /// Forgets all models and unsaved changes. What is saved on disk stays there.
    public func reset() {
        lock.lock()
        defer { lock.unlock() }
        store.reset()
    }

    func _bindRuntime(_ runtime: _UIRuntime) {
        runtimeLock.lock()
        runtimes[ObjectIdentifier(runtime)] = WeakRuntime(runtime)
        runtimeLock.unlock()
    }

    private func _notifyRuntimes(capturedRuntime: _UIRuntime?) {
        var live: [_UIRuntime] = []
        var stale: [ObjectIdentifier] = []
        runtimeLock.lock()
        for (id, weakRuntime) in runtimes {
            if let runtime = weakRuntime.value {
                live.append(runtime)
            } else {
                stale.append(id)
            }
        }
        for id in stale {
            runtimes.removeValue(forKey: id)
        }
        runtimeLock.unlock()

        var didNotify = false
        if let capturedRuntime {
            capturedRuntime._markDirtyFromModelContext()
            didNotify = true
        }
        for runtime in live where runtime !== capturedRuntime {
            runtime._markDirtyFromModelContext()
            didNotify = true
        }
        if !didNotify {
            _UIRuntime._current?._markDirtyFromModelContext()
        }
    }
}

/// Receives the edits that `@Model` properties report.
public enum _ModelEdits {
    private struct Owner { weak var store: _ModelStore? }
    private static let lock = NSLock()
    /// Stores keep their models alive, so an identifier stays valid until it is removed here.
    nonisolated(unsafe) private static var owners: [ObjectIdentifier: Owner] = [:]

    public static func record(_ model: AnyObject) {
        let id = ObjectIdentifier(model)
        lock.withLock { owners[id]?.store }?.markEdited(id)
    }

    static func watch(_ ids: [ObjectIdentifier], for store: _ModelStore) {
        lock.withLock { for id in ids { owners[id] = Owner(store: store) } }
    }

    static func unwatch(_ ids: some Sequence<ObjectIdentifier>) {
        lock.withLock { for id in ids { owners[id] = nil } }
    }
}

/// The objects of a container, and the files they are saved in. Models must be used on one
/// thread at a time. That is the main thread for everything a view does.
final class _ModelStore: @unchecked Sendable {
    /// A model that is saved to a file.
    private final class Entry {
        let model: any PersistentModel
        let id: String
        let file: _StoreFile
        let number: Int
        let unknownValues: [String: _JSONValue]
        /// Its edits may go unnoticed, so it is compared with the file on every save.
        var isAlwaysCompared: Bool

        init(model: any PersistentModel, id: String, file: _StoreFile, number: Int,
             unknownValues: [String: _JSONValue] = [:], containsObject: Bool = false) {
            self.model = model
            self.id = id
            self.file = file
            self.number = number
            self.unknownValues = unknownValues
            isAlwaysCompared = containsObject || !type(of: model)._omniReportsEveryEdit
        }
    }

    private static let autosaveDelay = 0.5

    // Recursive, because a model may touch another one while it is encoded.
    private let lock = NSRecursiveLock()
    private var storage: [ObjectIdentifier: [AnyObject]] = [:]
    private var observers: [UUID: () -> Void] = [:]

    private var files: [(file: _StoreFile, types: Set<ObjectIdentifier>?)] = []
    private var entries: [ObjectIdentifier: Entry] = [:]
    private var edited: Set<ObjectIdentifier> = []
    private var deleted: [ObjectIdentifier: Set<String>] = [:]
    private var nextNumber = 0
    private var isAutosaveScheduled = false
    private var lastAutosaveError: String?
    private var terminationObserver: (any NSObjectProtocol)?

    init() {}

    init(schema: Schema, configurations: [ModelConfiguration]) throws {
        var types: [String: any PersistentModel.Type] = [:]
        for case let type as any PersistentModel.Type in schema.modelTypes {
            if let other = types.updateValue(type, forKey: Self.entity(type)), other != type {
                throw ModelStoreError.duplicateEntity(Self.entity(type))
            }
        }
        for configuration in configurations {
            let listed = configuration.schema.map { Set($0.modelTypes.map { ObjectIdentifier($0) }) }
            guard !configuration.isStoredInMemoryOnly else { continue }
            let file = _StoreFile(url: configuration.url, allowsSave: configuration.allowsSave)
            files.append((file, listed))
            for record in file.load(types: types) {
                guard let model = record.model else { continue }
                let id = ObjectIdentifier(model)
                storage[ObjectIdentifier(type(of: model)), default: []].append(model)
                entries[id] = Entry(model: model, id: record.id, file: file, number: takeNumber(),
                                    unknownValues: record.unknownValues, containsObject: record.containsObject)
            }
        }
        guard !files.isEmpty else { return }
        _ModelEdits.watch(Array(entries.keys), for: self)
        terminationObserver = NotificationCenter.default.addObserver(
            forName: Notification.Name("NSApplicationWillTerminateNotification"), object: nil, queue: nil
        ) { [weak self] _ in self?.saveAutomatically() }
    }

    deinit {
        if let terminationObserver { NotificationCenter.default.removeObserver(terminationObserver) }
        _ModelEdits.unwatch(entries.keys)
        saveAutomatically()
    }

    func registerObserver(id: UUID, _ observer: @escaping () -> Void) {
        lock.lock()
        defer { lock.unlock() }
        observers[id] = observer
    }

    func unregisterObserver(id: UUID) {
        lock.lock()
        defer { lock.unlock() }
        observers.removeValue(forKey: id)
    }

    func insert<T: AnyObject>(_ model: T) {
        lock.lock()
        let key = ObjectIdentifier(T.self)
        var arr = storage[key] ?? []
        if !arr.contains(where: { $0 === model }) {
            arr.append(model)
            storage[key] = arr
            trackInsertion(of: model)
            let callbacks = Array(observers.values)
            lock.unlock()
            callbacks.forEach { $0() }
            return
        }
        lock.unlock()
    }

    func delete<T: AnyObject>(_ model: T) {
        lock.lock()
        let key = ObjectIdentifier(T.self)
        guard var arr = storage[key] else {
            lock.unlock()
            return
        }
        let originalCount = arr.count
        arr.removeAll(where: { $0 === model })
        storage[key] = arr
        let changed = arr.count != originalCount
        if changed { trackDeletion(of: model) }
        let callbacks = changed ? Array(observers.values) : []
        lock.unlock()
        callbacks.forEach { $0() }
    }

    func fetch<T: AnyObject>(_ type: T.Type) -> [T] {
        lock.lock()
        defer { lock.unlock() }
        let key = ObjectIdentifier(type)
        return (storage[key] ?? []).compactMap { $0 as? T }
    }

    func reset() {
        lock.lock()
        storage.removeAll(keepingCapacity: true)
        _ModelEdits.unwatch(entries.keys)
        entries.removeAll()
        edited.removeAll()
        deleted.removeAll()
        let callbacks = Array(observers.values)
        lock.unlock()
        callbacks.forEach { $0() }
    }

    // MARK: Saving

    private static func entity(_ type: any PersistentModel.Type) -> String { String(describing: type) }

    private func takeNumber() -> Int {
        defer { nextNumber += 1 }
        return nextNumber
    }

    private func trackInsertion(of model: AnyObject) {
        let type = ObjectIdentifier(type(of: model))
        guard let file = files.first(where: { $0.types?.contains(type) ?? true })?.file else { return }
        guard let persistent = model as? any PersistentModel else {
            _ModelLog.reportOnce("\(Swift.type(of: model)) is not saved, because it is not an @Model class "
                + "or was inserted outside its actor.")
            return
        }
        let id = ObjectIdentifier(model)
        entries[id] = Entry(model: persistent, id: UUID().uuidString, file: file, number: takeNumber())
        edited.insert(id)
        _ModelEdits.watch([id], for: self)
        scheduleAutosave()
    }

    private func trackDeletion(of model: AnyObject) {
        let id = ObjectIdentifier(model)
        guard let entry = entries.removeValue(forKey: id) else { return }
        edited.remove(id)
        _ModelEdits.unwatch([id])
        guard entry.file.contains(entry.id) else { return }
        deleted[ObjectIdentifier(entry.file), default: []].insert(entry.id)
        scheduleAutosave()
    }

    fileprivate func markEdited(_ id: ObjectIdentifier) {
        lock.withLock {
            guard entries[id] != nil else { return }
            edited.insert(id)
            scheduleAutosave()
        }
    }

    /// Starts counting at the first change, so steady editing cannot postpone it.
    private func scheduleAutosave() {
        guard !isAutosaveScheduled else { return }
        isAutosaveScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.autosaveDelay) { [weak self] in
            self?.saveAutomatically()
        }
    }

    private func saveAutomatically() {
        do {
            try save()
            lastAutosaveError = nil
        } catch {
            // The changes stay pending. The next change, and quitting, try again.
            let message = error.localizedDescription
            if message != lastAutosaveError { _ModelLog.report("Changes could not be saved. \(message)") }
            lastAutosaveError = message
        }
    }

    func save() throws {
        lock.lock()
        defer { lock.unlock() }
        isAutosaveScheduled = false
        var firstError: (any Error)?
        for (file, _) in files {
            let pending = entries.filter { id, entry in
                entry.file === file && (entry.isAlwaysCompared || edited.contains(id))
            }.sorted { $0.value.number < $1.value.number }
            let removed = deleted[ObjectIdentifier(file)] ?? []
            var changes: [(id: String, line: Data)] = []
            var encoded: [ObjectIdentifier] = []
            for (id, entry) in pending {
                do {
                    let (line, containsObject) = try _StoreCoding.line(
                        for: entry.model, entity: Self.entity(type(of: entry.model)), id: entry.id,
                        unknownValues: entry.unknownValues)
                    if containsObject { entry.isAlwaysCompared = true }
                    if line != file.line(for: entry.id) { changes.append((entry.id, line)) }
                    encoded.append(id)
                } catch {
                    // One model that cannot be encoded must not keep the others from being saved.
                    firstError = firstError ?? error
                }
            }
            do {
                if !changes.isEmpty || !removed.isEmpty { try file.save(changes, deleting: removed) }
                edited.subtract(encoded)
                deleted[ObjectIdentifier(file)] = nil
            } catch {
                firstError = firstError ?? error
            }
        }
        if let firstError { throw firstError }
    }
}

@propertyWrapper
public struct Query<Element: AnyObject> {
    private let sort: ((Element, Element) -> Bool)?

    public init() {
        self.sort = nil
    }

    public init<V>(sort: KeyPath<Element, V>, order: SortOrder = .forward) where V: Comparable {
        self.sort = { lhs, rhs in
            let l = lhs[keyPath: sort]
            let r = rhs[keyPath: sort]
            switch order {
            case .forward:
                return l < r
            case .reverse:
                return l > r
            }
        }
    }

    public var wrappedValue: [Element] {
        let runtime = _UIRuntime._current
        let env = _UIRuntime._currentEnvironment ?? runtime?._baseEnvironment
        let ctx = env?.modelContext
        var items = ctx?.fetch(Element.self) ?? []
        if let sort {
            items.sort(by: sort)
        }
        return items
    }
}
