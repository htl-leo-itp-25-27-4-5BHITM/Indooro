import SwiftUI
import CoreLocation
import CoreBluetooth

struct PermissionBanner: View {
    @ObservedObject var manager: BeaconManager
    var body: some View {
        if manager.trackingMode == .beacon {
            VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value8px) {
                if manager.locationAuthorization == .denied || manager.locationAuthorization == .restricted || !CLLocationManager.locationServicesEnabled() {
                    Label("Standortzugriff fehlt", systemImage: "location.slash")
                        .fixedSize(horizontal: false, vertical: true)
                    settingsButton
                }
                if manager.bluetoothState == .poweredOff || manager.bluetoothState == .unauthorized {
                    Label("Bluetooth ist aus – Ortung nicht möglich", systemImage: "antenna.radiowaves.left.and.right.slash")
                        .fixedSize(horizontal: false, vertical: true)
                    settingsButton
                }
            }
            .font(.subheadline)
            // Map overlay: same accepted cap as the map header chips, so the banner cannot cover the map.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .padding(.horizontal)
            .padding(.vertical, IndooroTokens.Spacing.value8px)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.regularMaterial)
        }
    }
    private var settingsButton: some View {
        Button("Einstellungen öffnen") {
            guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
            UIApplication.shared.open(url)
        }
        .buttonStyle(.bordered)
        .fixedSize(horizontal: false, vertical: true)
    }
}
