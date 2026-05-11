import SwiftUI

struct ContentView: View {
    @StateObject private var ble = BLECarClient()

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Text(ble.stateText)
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)

                if ble.connectedName == nil {
                    HStack {
                        Button(ble.isScanning ? "停止扫描" : "扫描设备") {
                            if ble.isScanning {
                                ble.stopScan()
                            } else {
                                ble.startScan()
                            }
                        }
                        .buttonStyle(.borderedProminent)
                    }

                    List(ble.discovered, id: \.identifier) { p in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(p.name ?? "未命名")
                                    .font(.headline)
                                Text(p.identifier.uuidString)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("连接") {
                                ble.connect(p)
                            }
                        }
                    }
                } else {
                    Text("已连接：\(ble.connectedName ?? "")")
                        .font(.headline)

                    VStack(spacing: 20) {
                        HoldCommandPad(ble: ble, label: "前进", command: "F")
                        HStack(spacing: 20) {
                            HoldCommandPad(ble: ble, label: "左转", command: "L")
                            HoldCommandPad(ble: ble, label: "停止", command: "S", color: .red)
                            HoldCommandPad(ble: ble, label: "右转", command: "R")
                        }
                        HoldCommandPad(ble: ble, label: "后退", command: "B")
                    }
                    .padding()

                    Button("断开连接", role: .destructive) {
                        ble.disconnect()
                    }
                }

                Spacer(minLength: 0)
            }
            .navigationTitle("蓝牙小车")
        }
    }

}

/// 按下发送指令、松手发送停止，避免 DragGesture 连续触发。
private struct HoldCommandPad: View {
    @ObservedObject var ble: BLECarClient
    let label: String
    let command: String
    var color: Color = .blue

    @State private var holding = false

    var body: some View {
        Text(label)
            .font(.headline)
            .foregroundStyle(.white)
            .frame(width: 88, height: 88)
            .background(color.gradient)
            .clipShape(Circle())
            .shadow(radius: 4, y: 3)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        if !holding {
                            holding = true
                            ble.sendCommand(command)
                        }
                    }
                    .onEnded { _ in
                        holding = false
                        ble.sendCommand("S")
                    }
            )
    }
}
