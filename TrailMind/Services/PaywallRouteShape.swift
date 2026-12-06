import Foundation

nonisolated enum PaywallRouteShape {
    static func encode(_ path: [GeoPoint]) -> String? {
        guard path.count >= 2, path.allSatisfy({
            (-90...90).contains($0.latitude) && (-180...180).contains($0.longitude)
        }) else { return nil }

        let pointCount = min(path.count, 64)
        let meanLatitude = path.reduce(0) { $0 + $1.latitude } / Double(path.count)
        let longitudeScale = cos(meanLatitude * .pi / 180)
        let origin = path[0]
        var previousLongitude = origin.longitude
        var localLongitude = 0.0
        var points: [(x: Double, y: Double)] = []
        points.reserveCapacity(pointCount)

        // Sample evenly by index, including both endpoints. Unwrap before sampling
        // so paths across the antimeridian retain their local shape.
        for (index, point) in path.enumerated() {
            localLongitude += (point.longitude - previousLongitude).remainder(dividingBy: 360)
            previousLongitude = point.longitude
            let sampleIndex = points.count * (path.count - 1) / (pointCount - 1)
            if index == sampleIndex {
                points.append((localLongitude * longitudeScale, origin.latitude - point.latitude))
            }
        }

        let minX = points.map(\.x).min() ?? 0
        let minY = points.map(\.y).min() ?? 0
        let width = (points.map(\.x).max() ?? 0) - minX
        let height = (points.map(\.y).max() ?? 0) - minY
        let span = max(width, height)
        guard span > 0 else {
            return Array(repeating: "500,500", count: pointCount).joined(separator: " ")
        }

        return points.map { point in
            let x = Int(((point.x - minX + (span - width) / 2) / span * 1000).rounded())
            let y = Int(((point.y - minY + (span - height) / 2) / span * 1000).rounded())
            return "\(x),\(y)"
        }.joined(separator: " ")
    }
}
