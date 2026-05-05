public final class RevFox: @unchecked Sendable {
    public static let shared = RevFox()

    public func initialize(_ configuration: RevFoxConfiguration) throws {
        guard self.configuration == nil else {
            throw RevFoxError(
                code: "already_initialized",
                message: "RevFox is already initialized."
            )
        }
        
        try configuration.validate()
        
        self.configuration = configuration
    }
    
    public func setCustomer(id: String)

    private var configuration: RevFoxConfiguration?

    public var isInitialized: Bool {
        configuration != nil
    }

    private init() {}

    
}
