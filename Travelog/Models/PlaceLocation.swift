import Foundation
import CoreLocation

/// A picked map place stored alongside the user's own location label.
///
/// `name` and `address` are snapshots taken at pick time. They keep old
/// records readable even if the displayed label is edited later or offline.
struct PlaceLocation: Codable, Hashable {
    var name: String
    var address: String
    var latitude: Double
    var longitude: Double

    init(name: String, address: String = "", latitude: Double, longitude: Double) {
        self.name = name
        self.address = address
        self.latitude = latitude
        self.longitude = longitude
    }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var isValidCoordinate: Bool {
        latitude.isFinite
            && longitude.isFinite
            && (-90.0...90.0).contains(latitude)
            && (-180.0...180.0).contains(longitude)
    }

    var coordinateText: String {
        String(format: "%.5f, %.5f", latitude, longitude)
    }

    var displayName: String {
        let trimmedName = name.trimmed
        if !trimmedName.isEmpty { return trimmedName }
        let trimmedAddress = address.trimmed
        return trimmedAddress.isEmpty ? coordinateText : trimmedAddress
    }

    /// A readable secondary line for cards and map callouts.
    var displayAddress: String {
        let trimmedAddress = address.trimmed
        if !trimmedAddress.isEmpty, trimmedAddress != displayName {
            return trimmedAddress
        }
        return coordinateText
    }
}
