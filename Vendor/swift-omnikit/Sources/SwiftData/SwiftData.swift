// SwiftData for platforms that do not have it.
//
// Models are saved as described in OmniUICore/SwiftDataStore.swift. Relationships, unique
// attributes, migration plans and CloudKit are not supported.

@_exported import Foundation
import OmniUICore

@attached(member, names: named(init), named(_omniEncode), named(_omniReportsEveryEdit))
@attached(memberAttribute)
@attached(extension, conformances: Identifiable, Hashable, PersistentModel, names: arbitrary)
public macro Model() = #externalMacro(module: "SwiftDataMacros", type: "ModelMacro")

/// Marks a stored property that is not saved. It needs a default value.
@attached(peer)
public macro Transient() = #externalMacro(module: "SwiftDataMacros", type: "TransientMacro")

/// Added by `@Model`. Do not use it directly.
@attached(accessor, names: named(willSet), named(didSet))
public macro _ModelProperty() = #externalMacro(module: "SwiftDataMacros", type: "ModelPropertyMacro")

public typealias PersistentModel = OmniUICore.PersistentModel
public typealias _ModelValues = OmniUICore._ModelValues
public typealias _ModelEncoder = OmniUICore._ModelEncoder
public typealias _ModelEdits = OmniUICore._ModelEdits

public typealias SortOrder = OmniUICore.SortOrder
public typealias Query = OmniUICore.Query
public typealias FetchDescriptor = OmniUICore.FetchDescriptor

public typealias Schema = OmniUICore.Schema
public typealias ModelConfiguration = OmniUICore.ModelConfiguration
public typealias ModelContainer = OmniUICore.ModelContainer
public typealias ModelContext = OmniUICore.ModelContext
