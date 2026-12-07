import IndooroModels

/// Guidance to one searched product (target card, "Route starten"). The map already previews the route
/// as soon as a target is set, so this state is what makes the start visible. It belongs to exactly one
/// product: selecting another target or clearing it ends the guidance.
struct TargetGuidance: Equatable {
    private(set) var productID: Int?

    mutating func start(_ product: Product) {
        productID = product.id
    }

    mutating func end() {
        productID = nil
    }

    mutating func targetChanged(to product: Product?) {
        if product?.id != productID { end() }
    }

    func isActive(for product: Product) -> Bool {
        productID == product.id
    }

    /// Stop text: the shelf when it is known, otherwise the product name.
    static func stopText(productName: String, shelfText: String?) -> String {
        "Weg zu \(shelfText ?? productName)"
    }
}
