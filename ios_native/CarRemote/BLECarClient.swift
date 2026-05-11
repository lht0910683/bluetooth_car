import Combine
import CoreBluetooth
import Foundation

/// 与常见 BLE 串口模块（如 HM-10 / AT-09）及本仓库 C++ 模拟器一致的写入特征 UUID。
private let kWriteCharacteristicUUID = CBUUID(string: "FFE1")

final class BLECarClient: NSObject, ObservableObject {
    @Published private(set) var stateText = "蓝牙未就绪"
    @Published private(set) var discovered: [CBPeripheral] = []
    @Published private(set) var connectedName: String?
    @Published private(set) var isScanning = false

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var writeCharacteristic: CBCharacteristic?
    private var expectedServiceDiscoveryCount = 0
    private var completedCharacteristicDiscoveryCount = 0

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    func startScan() {
        guard central.state == .poweredOn else {
            stateText = "请先打开蓝牙"
            return
        }
        discovered.removeAll()
        isScanning = true
        stateText = "正在扫描…"
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
    }

    func stopScan() {
        central.stopScan()
        isScanning = false
        if peripheral == nil {
            stateText = "已停止扫描"
        }
    }

    func connect(_ p: CBPeripheral) {
        stopScan()
        peripheral = p
        p.delegate = self
        stateText = "正在连接…"
        central.connect(p, options: nil)
    }

    func disconnect() {
        if let p = peripheral {
            central.cancelPeripheralConnection(p)
        }
        peripheral = nil
        writeCharacteristic = nil
        connectedName = nil
        stateText = "已断开"
    }

    /// 发送单字节指令：F/B/L/R/S（与 Flutter 示例一致）
    func sendCommand(_ ascii: String) {
        guard let ch = writeCharacteristic, let p = peripheral else {
            stateText = "未连接或未找到可写特征"
            return
        }
        guard let data = ascii.data(using: .utf8) else { return }
        let props = ch.properties
        let withoutResponse = props.contains(.writeWithoutResponse)
        let withResponse = props.contains(.write)
        if withoutResponse {
            p.writeValue(data, for: ch, type: .withoutResponse)
        } else if withResponse {
            p.writeValue(data, for: ch, type: .withResponse)
        } else {
            stateText = "当前特征不支持写入"
        }
    }
}

extension BLECarClient: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            stateText = "蓝牙已打开，可开始扫描"
        case .poweredOff:
            stateText = "蓝牙已关闭"
        case .unauthorized:
            stateText = "未授权使用蓝牙（请在设置中允许）"
        case .unsupported:
            stateText = "此设备不支持 BLE"
        default:
            stateText = "蓝牙状态：\(central.state.rawValue)"
        }
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        if !discovered.contains(where: { $0.identifier == peripheral.identifier }) {
            discovered.append(peripheral)
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        connectedName = peripheral.name ?? "未命名设备"
        stateText = "已连接，正在发现服务…"
        peripheral.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        stateText = "连接失败：\(error?.localizedDescription ?? "未知错误")"
        self.peripheral = nil
        connectedName = nil
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        writeCharacteristic = nil
        self.peripheral = nil
        connectedName = nil
        stateText = error == nil ? "已断开连接" : "断开：\(error!.localizedDescription)"
    }
}

extension BLECarClient: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let error {
            stateText = "发现服务失败：\(error.localizedDescription)"
            return
        }
        guard let services = peripheral.services, !services.isEmpty else {
            stateText = "未发现任何 BLE 服务"
            return
        }
        expectedServiceDiscoveryCount = services.count
        completedCharacteristicDiscoveryCount = 0
        stateText = "正在查找可写特征 FFE1…"
        for s in services {
            peripheral.discoverCharacteristics(nil, for: s)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        if let error {
            stateText = "发现特征失败：\(error.localizedDescription)"
            return
        }
        defer {
            completedCharacteristicDiscoveryCount += 1
            if writeCharacteristic == nil,
               completedCharacteristicDiscoveryCount >= expectedServiceDiscoveryCount,
               expectedServiceDiscoveryCount > 0
            {
                stateText = "未找到可写特征 FFE1，请确认设备为 BLE 且协议匹配"
            }
        }
        guard let chars = service.characteristics else { return }
        for c in chars {
            let uuidStr = c.uuid.uuidString.uppercased()
            let isFfe1 = c.uuid == kWriteCharacteristicUUID
                || uuidStr.contains("FFE1")
            let canWrite = c.properties.contains(.write) || c.properties.contains(.writeWithoutResponse)
            if isFfe1, canWrite {
                writeCharacteristic = c
                stateText = "已就绪，可发送 F/B/L/R/S"
                return
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        if let error {
            stateText = "写入失败：\(error.localizedDescription)"
        }
    }
}
