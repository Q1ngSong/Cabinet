import Foundation
import ObjectiveC
import Darwin

/// Observes MenuBarAgent's actual acknowledgement; it never acquires a restriction.
@MainActor
final class NativeVisibilityRestrictionMonitor: NSObject {
    private(set) var inactive: Bool?
    private var connection: NSObject?
    private var observer: RestrictionCallback?
    private var generation = UUID()
    private static let framework = dlopen("/System/Library/PrivateFrameworks/MenuBarClientCore.framework/MenuBarClientCore", RTLD_NOW | RTLD_LOCAL)

    func start() {
        guard connection == nil else { return }
        generation = UUID(); inactive = nil
        guard let framework = Self.framework,
              let zero = dlsym(framework, "$s17MenuBarClientCore28MBVisibilityRestrictionStateO8inactiveyA2CmFWC"),
              let one = dlsym(framework, "$s17MenuBarClientCore28MBVisibilityRestrictionStateO6activeyA2CmFWC"),
              zero.load(as: UInt32.self) == 0, one.load(as: UInt32.self) == 1,
              let serverProtocol = objc_getProtocol("MBVisibilityRestrictionXPCServer"),
              let clientProtocol = objc_getProtocol("MBVisibilityRestrictionXPCClient"),
              let protocolType = NSClassFromString("BSObjCProtocol"),
              let interfaceType = NSClassFromString("BSServiceInterface"),
              let endpointType = NSClassFromString("BSServiceConnectionEndpoint"),
              let connectionType = NSClassFromString("BSServiceConnection") else { return }
        let method = protocol_getMethodDescription(clientProtocol, NSSelectorFromString("visibilityRestrictionsDidChange:"), true, true)
        guard let encoding = method.types, String(cString: encoding) == "Vv24@0:8@16" else { return }
        class_addProtocol(RestrictionCallback.self, clientProtocol)
        let token = generation
        let callback = RestrictionCallback { [weak self] value in
            guard let self, generation == token else { return }
            inactive = value == 0 ? true : value == 1 ? false : nil
        }
        let service = "com.apple.MenuBarAgent.visibility-restriction" as NSString
        guard let server = Self.object(protocolType, "protocolForProtocol:", serverProtocol),
              let client = Self.object(protocolType, "protocolForProtocol:", clientProtocol) else { return }
        var interfaceConfigured = false
        let configureInterface: @convention(block) (NSObject) -> Void = { configuration in
            interfaceConfigured = Self.send(configuration, "setServer:", server)
                && Self.send(configuration, "setClient:", client)
        }
        guard let interface = Self.object(interfaceType, "interfaceWithIdentifier:configurator:", service, configureInterface as AnyObject),
              interfaceConfigured,
              let endpoint = Self.object(endpointType, "endpointForMachName:service:instance:",
                                         "com.apple.MenuBarAgent.systemservices" as NSString, service, nil),
              let connection = Self.object(connectionType, "connectionWithEndpoint:", endpoint) else { return }
        var configured = false
        let invalidated: @convention(block) (NSObject) -> Void = { [weak self] _ in
            Task { @MainActor in
                guard let self, self.generation == token else { return }
                self.inactive = nil
                self.connection = nil
                self.observer = nil
            }
        }
        let configure: @convention(block) (NSObject) -> Void = { configuration in
            configured = Self.send(configuration, "setInterface:", interface)
                && Self.send(configuration, "setInterfaceTarget:", callback)
                && Self.send(configuration, "setTargetQueue:", DispatchQueue.main)
                && Self.send(configuration, "setInvalidationHandler:", invalidated as AnyObject)
        }
        guard Self.send(connection, "configureConnection:", configure as AnyObject), configured else {
            _ = Self.send(connection, "invalidate"); return
        }
        self.connection = connection
        observer = callback
        if !Self.send(connection, "activate") { stop() }
    }

    func stop() {
        generation = UUID(); inactive = nil
        if let connection { _ = Self.send(connection, "invalidate") }
        connection = nil; observer = nil
    }

    private static func implementation(_ target: AnyObject, _ name: String, arguments: Int, result: CChar) -> IMP? {
        let selector = NSSelectorFromString(name)
        guard let type = object_getClass(target), let method = class_getInstanceMethod(type, selector),
              method_getNumberOfArguments(method) == arguments + 2 else { return nil }
        let returnType = method_copyReturnType(method)
        defer { free(returnType) }
        guard returnType.pointee == result else { return nil }
        for index in 2..<(arguments + 2) {
            guard let type = method_copyArgumentType(method, UInt32(index)) else { return nil }
            let valid = type.pointee == 64
            free(type)
            guard valid else { return nil }
        }
        return method_getImplementation(method)
    }

    private static func object(_ target: AnyObject, _ name: String, _ a: AnyObject?, _ b: AnyObject? = nil,
                               _ c: AnyObject? = nil) -> NSObject? {
        let count = name.filter { $0 == ":" }.count
        guard let imp = implementation(target, name, arguments: count, result: 64) else { return nil }
        let selector = NSSelectorFromString(name)
        switch count {
        case 1:
            typealias Call = @convention(c) (AnyObject, Selector, AnyObject?) -> AnyObject?
            return unsafeBitCast(imp, to: Call.self)(target, selector, a) as? NSObject
        case 2:
            typealias Call = @convention(c) (AnyObject, Selector, AnyObject?, AnyObject?) -> AnyObject?
            return unsafeBitCast(imp, to: Call.self)(target, selector, a, b) as? NSObject
        case 3:
            typealias Call = @convention(c) (AnyObject, Selector, AnyObject?, AnyObject?, AnyObject?) -> AnyObject?
            return unsafeBitCast(imp, to: Call.self)(target, selector, a, b, c) as? NSObject
        default: return nil
        }
    }

    private static func send(_ target: NSObject, _ name: String, _ value: AnyObject? = nil) -> Bool {
        let count = name.filter { $0 == ":" }.count
        guard count <= 1, let imp = implementation(target, name, arguments: count, result: 118) else { return false }
        if count == 0 {
            typealias Call = @convention(c) (AnyObject, Selector) -> Void
            unsafeBitCast(imp, to: Call.self)(target, NSSelectorFromString(name))
        } else {
            typealias Call = @convention(c) (AnyObject, Selector, AnyObject?) -> Void
            unsafeBitCast(imp, to: Call.self)(target, NSSelectorFromString(name), value)
        }
        return true
    }
}

@MainActor
private final class RestrictionCallback: NSObject {
    let changed: (NSNumber) -> Void
    init(_ changed: @escaping (NSNumber) -> Void) { self.changed = changed }
    @objc(visibilityRestrictionsDidChange:)
    func visibilityRestrictionsDidChange(_ state: NSNumber) { changed(state) }
}
