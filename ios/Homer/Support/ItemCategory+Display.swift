import HomerContracts

extension ItemCategory {
    var displayName: String {
        switch self {
        case .furniture: return "Furniture"
        case .appliance: return "Appliances"
        case .electronics: return "Electronics"
        case .boxes: return "Boxes"
        case .decor: return "Decor"
        case .kitchenware: return "Kitchenware"
        case .books: return "Books"
        case .clothing: return "Clothing"
        case .outdoor: return "Outdoor"
        case .fitness: return "Fitness"
        case .tools: return "Tools"
        case .other, .unrecognized: return "Other"
        }
    }

    var displayIcon: String {
        switch self {
        case .furniture: return "sofa"
        case .appliance: return "refrigerator"
        case .electronics: return "tv"
        case .boxes: return "shippingbox"
        case .decor: return "lamp.table"
        case .kitchenware: return "fork.knife"
        case .books: return "books.vertical"
        case .clothing: return "tshirt"
        case .outdoor: return "tree"
        case .fitness: return "dumbbell"
        case .tools: return "wrench.and.screwdriver"
        case .other, .unrecognized: return "square.on.square"
        }
    }
}
