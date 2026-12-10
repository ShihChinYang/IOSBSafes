//
//  CheckOut.swift
//  BSafes
//
//  Created by MacBook Pro - SYang on 6/21/24.
//

import StoreKit

class Checkout {
    let delegate: ViewController
    let clientSecret: String
    let paymentUUID: UUID
    var products = [Product]()
    var productIDs = [String]()
    var transactionListener: Task<Void, Error>?

    init(forDelegate viewController: ViewController, forProduct id: String, withSecret secret: String, withPaymentUUID uuid: UUID) {
        delegate = viewController
        productIDs.append(id)
        clientSecret = secret
        paymentUUID = uuid
        transactionListener = listenForTransactions()
    }

    func purchase() {
        Task {
            await requestForProduct()
        }
    }

    @MainActor
    func requestForProduct() async {
        do {
            products = try await Product.products(for: productIDs)
            let product = products[0]
            try await purchase(product)
        } catch {
            print(error)
        }
    }

    @MainActor
    func purchase(_ product: Product) async throws {
        print("purchase \(product)")
        let result = try await product.purchase(options: [.appAccountToken(paymentUUID)])
        switch result {
        case .success(let transactionVerification):
            if await self.handle(transactionVerification: transactionVerification) == nil {
                delegate.handleCheckoutError("Invalid transaction")
            }
            return
        case .pending:
            return
        case .userCancelled:
            delegate.handleCheckoutError("Cancelled")
            return
        default:
            return
        }
    }

    // Reports a verified transaction of this checkout's product that belongs to
    // the logged-in member (appAccountToken == paymentUUID). Anything else is
    // ignored and left unfinished.
    @MainActor
    private func handle(transactionVerification result: VerificationResult <Transaction>) async -> Transaction? {
        switch result {
        case let .verified(transaction):
            guard transaction.appAccountToken == paymentUUID else {
                print("Ignoring transaction \(transaction.id): appAccountToken does not match")
                return nil
            }
            guard
                self.products.first(where: {
                    $0.id == transaction.productID
                }) != nil
            else {
                return nil
            }
            delegate.handleCheckoutResult(transaction)
            print("unfinished transaction ")
            return transaction
        default:
            return nil
        }
    }

    func listenForTransactions() -> Task <Void, Error> {
        return Task.detached {
            for await result in Transaction.updates {
                _ = await self.handle(transactionVerification: result)
            }
        }
    }

    // The member's oldest verified, unfinished transaction, if any.
    static func findUnfinishedTransaction(forPaymentUUID uuid: UUID) async -> Transaction? {
        for await result in Transaction.unfinished {
            if case let .verified(transaction) = result, transaction.appAccountToken == uuid {
                return transaction
            }
        }
        return nil
    }

    static func finishTransaction(withId id: UInt64) async -> Bool {
        for await result in Transaction.unfinished {
            if case let .verified(transaction) = result, transaction.id == id {
                await transaction.finish()
                return true
            }
        }
        return false
    }
}
