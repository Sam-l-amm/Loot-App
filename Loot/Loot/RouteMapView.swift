//
//  RouteMapView.swift
//  Loot
//

import SwiftUI
import MapKit
import CoreLocation

/// The dashboard map, with the driving route from the user through each stop in order.
struct RouteMapView: View {
    let stops: [Store]
    let origin: CLLocation?
    @State private var cameraPosition: MapCameraPosition = .userLocation(fallback: .automatic)
    @State private var routes: [MKRoute] = []

    private var taskKey: String {
        stops.map(\.id).joined(separator: ",") + (origin == nil ? "|no-origin" : "|origin")
    }

    private var routeSummary: String? {
        guard !routes.isEmpty else { return nil }
        let meters = routes.reduce(0) { $0 + $1.distance }
        let seconds = routes.reduce(0) { $0 + $1.expectedTravelTime }
        return String(format: "%.1f mi · %d min drive", meters / 1609.34, Int((seconds / 60).rounded()))
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Map(position: $cameraPosition) {
                UserAnnotation()
                ForEach(stops) { store in
                    Annotation(store.name, coordinate: store.coordinate) {
                        StoreMapPin(store: store)
                    }
                }
                ForEach(routes.indices, id: \.self) { index in
                    MapPolyline(routes[index].polyline)
                        .stroke(Color.blue, lineWidth: 6)
                }
            }

            if let summary = routeSummary {
                Text(summary)
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(.black)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(.ultraThinMaterial))
                    .padding(12)
            }
        }
        .frame(height: 290)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.border))
        .shadow(color: .black.opacity(0.06), radius: 10, y: 4)
        .task(id: taskKey) {
            await loadRoutes()
        }
    }

    private func loadRoutes() async {
        routes = []
        guard let origin, !stops.isEmpty else {
            fit()
            return
        }

        var points: [CLLocationCoordinate2D] = [origin.coordinate]
        points += stops.map(\.coordinate)

        var legs: [MKRoute] = []
        for index in 0..<(points.count - 1) {
            if let leg = await drivingRoute(from: points[index], to: points[index + 1]) {
                legs.append(leg)
            }
        }
        routes = legs
        fit()
    }

    private func drivingRoute(from start: CLLocationCoordinate2D, to end: CLLocationCoordinate2D) async -> MKRoute? {
        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: start))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: end))
        request.transportType = .automobile
        guard let response = try? await MKDirections(request: request).calculate() else { return nil }
        return response.routes.first
    }

    /// Frames the user, every stop, and the route, with room around the edges.
    private func fit() {
        var rect = MKMapRect.null
        for route in routes {
            rect = rect.union(route.polyline.boundingMapRect)
        }
        var coordinates = stops.map(\.coordinate)
        if let origin {
            coordinates.append(origin.coordinate)
        }
        for coordinate in coordinates {
            rect = rect.union(MKMapRect(origin: MKMapPoint(coordinate), size: MKMapSize(width: 0, height: 0)))
        }
        guard !rect.isNull else { return }

        let padX = max(rect.size.width * 0.25, 4_000)
        let padY = max(rect.size.height * 0.25, 4_000)
        cameraPosition = .rect(MKMapRect(
            origin: MKMapPoint(x: rect.minX - padX, y: rect.minY - padY),
            size: MKMapSize(width: rect.size.width + 2 * padX, height: rect.size.height + 2 * padY)
        ))
    }
}
