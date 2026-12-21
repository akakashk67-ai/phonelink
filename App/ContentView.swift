import SwiftUI

struct ContentView: View {
    @EnvironmentObject var server: LinkServer
    @State private var portText = ""

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Status")) {
                    Text(server.status)
                    Text("Requests received: \(server.requestCount)")
                    Text("Last: \(server.lastRequest)").font(.footnote)
                }
                Section(header: Text("Open this on Android Chrome (same network)")) {
                    if server.addresses.isEmpty {
                        Text("No network address found. Join the Android hotspot or Wi-Fi.")
                    }
                    ForEach(server.addresses) { a in
                        VStack(alignment: .leading) {
                            Text("http://\(a.ip):\(String(server.port))")
                            Text(a.interface).font(.caption).foregroundColor(.secondary)
                        }
                    }
                    Button("Refresh addresses") { server.start() }
                }
                Section(header: Text("Settings")) {
                    HStack {
                        Text("Port")
                        TextField("Port", text: $portText).keyboardType(.numberPad)
                        Button("Apply") {
                            if let p = Int(portText) { server.apply(port: p) }
                        }
                    }
                }
            }
            .navigationTitle("PhoneLink")
        }
        .navigationViewStyle(.stack)
        .onAppear {
            portText = String(server.port)
            UIApplication.shared.isIdleTimerDisabled = true
        }
    }
}
