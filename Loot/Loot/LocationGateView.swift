//
//  LocationGateView.swift
//  Loot
//

import SwiftUI

/// Covers the dashboard on launch, on return from background, and each time the
/// user comes back to Home. It clears itself once a location fix arrives, so
/// there is no extra Continue step.
struct LocationGateView: View {
    @EnvironmentObject var location: LocationManager
    @EnvironmentObject var appState: AppState

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 24) {
                Spacer()

                LootChestLogo(size: 160)

                VStack(spacing: 10) {
                    Text(headline)
                        .font(.display(30))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)

                    Text(detail)
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                }

                Spacer()

                actions
            }
            .padding(28)
        }
        .onAppear {
            location.refreshLocation()
        }
        .onChange(of: location.location) { _, newValue in
            if newValue != nil {
                appState.unlockDashboard()
            }
        }
        .task {
            // Don't hold the user here waiting for a GPS fix.
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            if location.isAuthorized {
                appState.unlockDashboard()
            }
        }
    }

    private var headline: String {
        switch location.authorization {
        case .notDetermined: "Allow location"
        case .denied, .restricted: "Location is off"
        default: "Finding stores near you"
        }
    }

    private var detail: String {
        switch location.authorization {
        case .notDetermined:
            "Loot shows stores near you on the map. Allow location to get started."
        case .denied, .restricted:
            "Turn on location in Settings to see stores near you, or continue without it."
        default:
            "Your map updates each time you open Loot."
        }
    }

    @ViewBuilder
    private var actions: some View {
        switch location.authorization {
        case .notDetermined:
            gateButton("Allow Location") {
                location.requestAccess()
            }
        case .denied, .restricted:
            gateButton("Open Settings") {
                openSettings()
            }
            Button("Continue without location") {
                appState.unlockDashboard()
            }
            .font(.subheadline)
            .foregroundColor(.white.opacity(0.7))
        default:
            ProgressView()
                .tint(.white)
                .scaleEffect(1.2)
        }
    }

    private func gateButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .foregroundColor(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(Capsule().fill(Color.white))
        }
        .buttonStyle(.plain)
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}
