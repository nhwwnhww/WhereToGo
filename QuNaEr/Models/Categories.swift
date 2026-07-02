enum TripPlaceCategory: String, CaseIterable, Codable, Identifiable {
    case attraction
    case restaurant
    case hotel
    case transport
    case shopping
    case other

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .attraction:
            "景点"
        case .restaurant:
            "餐饮"
        case .hotel:
            "住宿"
        case .transport:
            "交通"
        case .shopping:
            "购物"
        case .other:
            "其他"
        }
    }

    var iconName: String {
        switch self {
        case .attraction:
            "camera.fill"
        case .restaurant:
            "fork.knife"
        case .hotel:
            "bed.double.fill"
        case .transport:
            "car.fill"
        case .shopping:
            "bag.fill"
        case .other:
            "ellipsis.circle"
        }
    }

    var sortOrder: Int {
        switch self {
        case .attraction:
            0
        case .restaurant:
            1
        case .hotel:
            2
        case .transport:
            3
        case .shopping:
            4
        case .other:
            5
        }
    }
}

enum ExpenseCategory: String, CaseIterable, Codable, Identifiable {
    case transport
    case fuel
    case accommodation
    case food
    case ticket
    case shopping
    case other

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .transport:
            "交通"
        case .fuel:
            "油费"
        case .accommodation:
            "住宿"
        case .food:
            "餐饮"
        case .ticket:
            "门票"
        case .shopping:
            "购物"
        case .other:
            "其他"
        }
    }

    var iconName: String {
        switch self {
        case .transport:
            "car.fill"
        case .fuel:
            "fuelpump.fill"
        case .accommodation:
            "bed.double.fill"
        case .food:
            "fork.knife"
        case .ticket:
            "ticket.fill"
        case .shopping:
            "bag.fill"
        case .other:
            "ellipsis.circle"
        }
    }

    var sortOrder: Int {
        switch self {
        case .transport:
            0
        case .fuel:
            1
        case .accommodation:
            2
        case .food:
            3
        case .ticket:
            4
        case .shopping:
            5
        case .other:
            7
        }
    }
}
