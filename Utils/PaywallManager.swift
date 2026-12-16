import StoreKit
import SwiftUI

// MARK: - Store Errors

enum StoreError: LocalizedError {
    case failedVerification
    case productNotFound

    var errorDescription: String? {
        switch self {
        case .failedVerification: return "Purchase could not be verified. Please contact support."
        case .productNotFound:    return "Product not found. Please try again later."
        }
    }
}

// MARK: - Manager

final class PaywallManager: ObservableObject {
    static let shared = PaywallManager()

    @Published var isPro:         Bool      = false
    @Published var products:      [Product] = []
    @Published var isLoading:     Bool      = false
    @Published var purchaseError: String?

    private let monthlyID = "com.studyai.pro.monthly"
    private var transactionListenerTask: Task<Void, Never>?

    private init() {
        isPro = UserDefaults.standard.bool(forKey: "isPro")
        transactionListenerTask = startTransactionListener()
        Task {
            await loadProducts()
            await verifyCurrentEntitlements()
        }
    }

    deinit {
        transactionListenerTask?.cancel()
    }

    // MARK: - Background transaction listener (renewals, refunds, billing retries)

    private func startTransactionListener() -> Task<Void, Never> {
        Task.detached(priority: .background) { [weak self] in
            for await result in StoreKit.Transaction.updates {
                await self?.handle(transactionResult: result)
            }
        }
    }

    @MainActor
    private func handle(transactionResult result: VerificationResult<StoreKit.Transaction>) async {
        switch result {
        case .verified(let tx):
            await tx.finish()
            guard tx.productID == monthlyID else { return }
            if tx.revocationDate == nil {
                activate()
            } else {
                deactivate()
            }
        case .unverified:
            break
        }
    }

    // MARK: - Verify entitlements at launch & after restore

    @MainActor
    func verifyCurrentEntitlements() async {
        var hasActive = false
        for await result in StoreKit.Transaction.currentEntitlements {
            if case .verified(let tx) = result,
               tx.productID == monthlyID,
               tx.revocationDate == nil {
                hasActive = true
                break
            }
        }
        if hasActive && !isPro  { activate() }
        if !hasActive && isPro  { deactivate() }
    }

    // MARK: - Load products

    @MainActor
    func loadProducts() async {
        do {
            products = try await Product.products(for: [monthlyID])
        } catch {
            products = []
        }
    }

    // MARK: - Purchase

    @MainActor
    func purchase() async {
        purchaseError = nil
        guard let product = products.first else {
            purchaseError = StoreError.productNotFound.localizedDescription
            return
        }
        isLoading = true
        defer { isLoading = false }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                switch verification {
                case .verified(let tx):
                    await tx.finish()
                    activate()
                case .unverified:
                    throw StoreError.failedVerification
                }
            case .userCancelled:
                break
            case .pending:
                break
            @unknown default:
                break
            }
        } catch {
            purchaseError = error.localizedDescription
        }
    }

    // MARK: - Restore

    @MainActor
    func restore() async {
        purchaseError = nil
        isLoading = true
        defer { isLoading = false }
        do {
            try await StoreKit.AppStore.sync()
            await verifyCurrentEntitlements()
            if !isPro {
                purchaseError = "No active subscription found for this Apple ID."
            }
        } catch {
            purchaseError = error.localizedDescription
        }
    }

    // MARK: - Activate / Deactivate

    private func activate() {
        isPro = true
        UserDefaults.standard.set(true, forKey: "isPro")
        UserDefaults.standard.set(0,    forKey: "aiCallsUsed")
        NotificationCenter.default.post(name: .proActivated, object: nil)
    }

    private func deactivate() {
        isPro = false
        UserDefaults.standard.set(false, forKey: "isPro")
    }

    // MARK: - Convenience

    var freeCallsRemaining: Int {
        max(0, 10 - UserDefaults.standard.integer(forKey: "aiCallsUsed"))
    }
}

// MARK: - Notification Names

extension Notification.Name {
    static let showPaywall  = Notification.Name("com.studyai.showPaywall")
    static let proActivated = Notification.Name("com.studyai.proActivated")
}
