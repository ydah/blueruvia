import CoreBluetooth
import Foundation

final class JSONWriter {
    private let queue = DispatchQueue(label: "blueruvia.core_bluetooth.writer")

    func send(_ payload: [String: Any]) {
        queue.sync {
            guard
                let data = try? JSONSerialization.data(withJSONObject: payload, options: []),
                let line = String(data: data, encoding: .utf8)?
                    .appending("\n")
                    .data(using: .utf8)
            else {
                return
            }

            FileHandle.standardOutput.write(line)
        }
    }
}

struct QueuedAction {
    let requestId: String
    let work: () -> Void
}

enum PendingKind {
    case scan
    case connect(String)
    case disconnect(String)
    case discoverServices(String)
    case discoverIncludedServices(String, String)
    case discoverCharacteristics(String, String)
    case readCharacteristic(String, String, String)
    case writeCharacteristic(String, String, String)
    case subscribeCharacteristic(String, String, String)
    case unsubscribeCharacteristic(String, String, String)
    case discoverDescriptors(String, String, String)
    case readDescriptor(String, String, String, String)
    case writeDescriptor(String, String, String, String)
}

struct PendingOperation {
    let requestId: String
    let kind: PendingKind
}

final class Bridge: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    private let writer = JSONWriter()
    private lazy var central = CBCentralManager(delegate: self, queue: nil)

    private var queuedActions: [QueuedAction] = []
    private var pendingOperation: PendingOperation? {
        didSet {
            resetOperationTimer()
        }
    }
    private var scanTimer: DispatchSourceTimer?
    private var operationTimer: DispatchSourceTimer?

    private var peripherals: [String: CBPeripheral] = [:]
    private var discoveredDevices: [String: [String: Any]] = [:]
    private var services: [String: CBService] = [:]
    private var characteristics: [String: CBCharacteristic] = [:]
    private var descriptors: [String: CBDescriptor] = [:]
    private var subscribedCharacteristics = Set<String>()
    private let operationTimeout: TimeInterval = 10.0

    func start() {
        _ = central

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            while let line = readLine() {
                guard
                    let data = line.data(using: .utf8),
                    let message = try? JSONSerialization.jsonObject(with: data, options: []) as? [String: Any]
                else {
                    continue
                }

                DispatchQueue.main.async {
                    self?.handle(request: message)
                }
            }

            DispatchQueue.main.async {
                exit(0)
            }
        }

        RunLoop.main.run()
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            let actions = queuedActions
            queuedActions.removeAll()
            actions.forEach { $0.work() }
        case .unknown, .resetting:
            break
        case .poweredOff:
            failQueuedActions(code: "invalid_state", message: "Bluetooth is powered off")
        case .unauthorized:
            failQueuedActions(code: "security", message: bluetoothUnauthorizedMessage())
        case .unsupported:
            failQueuedActions(code: "unsupported", message: "CoreBluetooth is not supported on this device")
        @unknown default:
            failQueuedActions(code: "unsupported", message: "Unsupported CoreBluetooth state")
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let deviceAddress = peripheral.identifier.uuidString.lowercased()
        peripherals[deviceAddress] = peripheral

        let payload = serializeDevice(peripheral: peripheral, advertisementData: advertisementData, rssi: RSSI)
        discoveredDevices[deviceAddress] = payload
        sendEvent(name: "device_found", payload: payload)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        let deviceAddress = peripheral.identifier.uuidString.lowercased()
        peripheral.delegate = self

        guard case .connect(deviceAddress) = pendingOperation?.kind else {
            return
        }

        sendPendingResponse(["ok": true])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        let deviceAddress = peripheral.identifier.uuidString.lowercased()
        guard case .connect(deviceAddress) = pendingOperation?.kind else {
            return
        }

        sendPendingError(code: "connection", message: error?.localizedDescription ?? "Failed to connect to the peripheral")
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        let deviceAddress = peripheral.identifier.uuidString.lowercased()
        clearCachedObjects(deviceAddress: deviceAddress)

        if case .disconnect(deviceAddress) = pendingOperation?.kind {
            sendPendingResponse(["ok": true])
            return
        }

        sendEvent(
            name: "device_disconnected",
            payload: [
                "device_address": deviceAddress,
                "message": error?.localizedDescription as Any
            ]
        )
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        let deviceAddress = peripheral.identifier.uuidString.lowercased()
        guard case .discoverServices(deviceAddress) = pendingOperation?.kind else {
            return
        }

        if let error {
            sendPendingError(code: "network", message: error.localizedDescription)
            return
        }

        let payload = Array(peripheral.services ?? []).map { service in
            cache(service: service)
            return serialize(service: service)
        }
        sendPendingResponse(payload)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverIncludedServicesFor service: CBService, error: Error?) {
        guard let context = serviceContext(service) else {
            return
        }

        let deviceAddress = context.deviceAddress
        let serviceUUID = context.serviceUUID
        guard case .discoverIncludedServices(deviceAddress, serviceUUID) = pendingOperation?.kind else {
            return
        }

        if let error {
            sendPendingError(code: "network", message: error.localizedDescription)
            return
        }

        let payload = Array(service.includedServices ?? []).map { includedService in
            cache(service: includedService)
            return serialize(service: includedService)
        }
        sendPendingResponse(payload)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let context = serviceContext(service) else {
            return
        }

        let deviceAddress = context.deviceAddress
        let serviceUUID = context.serviceUUID
        guard case .discoverCharacteristics(deviceAddress, serviceUUID) = pendingOperation?.kind else {
            return
        }

        if let error {
            sendPendingError(code: "network", message: error.localizedDescription)
            return
        }

        let payload = Array(service.characteristics ?? []).map { characteristic in
            cache(characteristic: characteristic)
            return serialize(characteristic: characteristic)
        }
        sendPendingResponse(payload)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let context = characteristicContext(characteristic) else {
            return
        }

        let deviceAddress = context.deviceAddress
        let serviceUUID = context.serviceUUID
        let characteristicUUID = context.characteristicUUID

        if case .readCharacteristic(deviceAddress, serviceUUID, characteristicUUID) = pendingOperation?.kind {
            if let error {
                sendPendingError(code: "network", message: error.localizedDescription)
            } else {
                sendPendingResponse(["value": (characteristic.value ?? Data()).base64EncodedString()])
            }
            return
        }

        let key = characteristicKey(deviceAddress: deviceAddress, serviceUUID: serviceUUID, characteristicUUID: characteristicUUID)
        guard subscribedCharacteristics.contains(key), error == nil else {
            return
        }

        sendEvent(
            name: "characteristic_value_changed",
            payload: [
                "device_address": deviceAddress,
                "service_uuid": serviceUUID,
                "characteristic_uuid": characteristicUUID,
                "value": (characteristic.value ?? Data()).base64EncodedString()
            ]
        )
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let context = characteristicContext(characteristic) else {
            return
        }

        let deviceAddress = context.deviceAddress
        let serviceUUID = context.serviceUUID
        let characteristicUUID = context.characteristicUUID
        guard case .writeCharacteristic(deviceAddress, serviceUUID, characteristicUUID) = pendingOperation?.kind else {
            return
        }

        if let error {
            sendPendingError(code: "network", message: error.localizedDescription)
        } else {
            sendPendingResponse(["ok": true])
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard let context = characteristicContext(characteristic) else {
            return
        }

        let deviceAddress = context.deviceAddress
        let serviceUUID = context.serviceUUID
        let characteristicUUID = context.characteristicUUID
        let key = characteristicKey(deviceAddress: deviceAddress, serviceUUID: serviceUUID, characteristicUUID: characteristicUUID)

        if case .subscribeCharacteristic(deviceAddress, serviceUUID, characteristicUUID) = pendingOperation?.kind {
            if let error {
                sendPendingError(code: "network", message: error.localizedDescription)
            } else {
                subscribedCharacteristics.insert(key)
                sendPendingResponse(["ok": true])
            }
            return
        }

        if case .unsubscribeCharacteristic(deviceAddress, serviceUUID, characteristicUUID) = pendingOperation?.kind {
            if let error {
                sendPendingError(code: "network", message: error.localizedDescription)
            } else {
                subscribedCharacteristics.remove(key)
                sendPendingResponse(["ok": true])
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverDescriptorsFor characteristic: CBCharacteristic, error: Error?) {
        guard let context = characteristicContext(characteristic) else {
            return
        }

        let deviceAddress = context.deviceAddress
        let serviceUUID = context.serviceUUID
        let characteristicUUID = context.characteristicUUID
        guard case .discoverDescriptors(deviceAddress, serviceUUID, characteristicUUID) = pendingOperation?.kind else {
            return
        }

        if let error {
            sendPendingError(code: "network", message: error.localizedDescription)
            return
        }

        let payload = Array(characteristic.descriptors ?? []).map { descriptor in
            cache(descriptor: descriptor)
            return serialize(descriptor: descriptor)
        }
        sendPendingResponse(payload)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor descriptor: CBDescriptor, error: Error?) {
        guard let context = descriptorContext(descriptor) else {
            return
        }

        let deviceAddress = context.deviceAddress
        let serviceUUID = context.serviceUUID
        let characteristicUUID = context.characteristicUUID
        let descriptorUUID = context.descriptorUUID
        guard case .readDescriptor(deviceAddress, serviceUUID, characteristicUUID, descriptorUUID) = pendingOperation?.kind else {
            return
        }

        if let error {
            sendPendingError(code: "network", message: error.localizedDescription)
        } else {
            sendPendingResponse(["value": descriptorValue(descriptor.value).base64EncodedString()])
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor descriptor: CBDescriptor, error: Error?) {
        guard let context = descriptorContext(descriptor) else {
            return
        }

        let deviceAddress = context.deviceAddress
        let serviceUUID = context.serviceUUID
        let characteristicUUID = context.characteristicUUID
        let descriptorUUID = context.descriptorUUID
        guard case .writeDescriptor(deviceAddress, serviceUUID, characteristicUUID, descriptorUUID) = pendingOperation?.kind else {
            return
        }

        if let error {
            sendPendingError(code: "network", message: error.localizedDescription)
        } else {
            sendPendingResponse(["ok": true])
        }
    }

    private func handle(request: [String: Any]) {
        guard
            let requestId = request["id"] as? String,
            let action = request["action"] as? String
        else {
            return
        }

        let params = request["params"] as? [String: Any] ?? [:]

        switch action {
        case "start_scan":
            handleStartScan(requestId: requestId, params: params)
        case "stop_scan":
            handleStopScan(requestId: requestId)
        case "cancel":
            handleCancel(requestId: requestId, params: params)
        case "connect":
            handleConnect(requestId: requestId, params: params)
        case "disconnect":
            handleDisconnect(requestId: requestId, params: params)
        case "discover_services":
            handleDiscoverServices(requestId: requestId, params: params)
        case "discover_included_services":
            handleDiscoverIncludedServices(requestId: requestId, params: params)
        case "discover_characteristics":
            handleDiscoverCharacteristics(requestId: requestId, params: params)
        case "read_characteristic":
            handleReadCharacteristic(requestId: requestId, params: params)
        case "write_characteristic":
            handleWriteCharacteristic(requestId: requestId, params: params)
        case "subscribe_characteristic":
            handleSubscribeCharacteristic(requestId: requestId, params: params)
        case "unsubscribe_characteristic":
            handleUnsubscribeCharacteristic(requestId: requestId, params: params)
        case "discover_descriptors":
            handleDiscoverDescriptors(requestId: requestId, params: params)
        case "read_descriptor":
            handleReadDescriptor(requestId: requestId, params: params)
        case "write_descriptor":
            handleWriteDescriptor(requestId: requestId, params: params)
        default:
            sendError(id: requestId, code: "unsupported", message: "Unknown action: \(action)")
        }
    }

    private func handleStartScan(requestId: String, params: [String: Any]) {
        performWhenPoweredOn(requestId: requestId) {
            guard self.pendingOperation == nil else {
                self.sendError(id: requestId, code: "invalid_state", message: "Another CoreBluetooth operation is already in progress")
                return
            }

            self.discoveredDevices.removeAll()
            self.pendingOperation = PendingOperation(requestId: requestId, kind: .scan)

            let uuids = (params["service_uuids"] as? [String] ?? []).map(CBUUID.init(string:))
            let timeout = (params["timeout"] as? NSNumber)?.doubleValue ?? 10.0
            self.central.scanForPeripherals(
                withServices: uuids.isEmpty ? nil : uuids,
                options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
            )

            self.scanTimer?.cancel()
            let timer = DispatchSource.makeTimerSource(queue: .main)
            timer.schedule(deadline: .now() + timeout)
            timer.setEventHandler { [weak self] in
                self?.finishScan()
            }
            self.scanTimer = timer
            timer.resume()
        }
    }

    private func handleStopScan(requestId: String) {
        central.stopScan()
        finishScan()
        sendResponse(id: requestId, result: ["ok": true])
    }

    private func handleCancel(requestId: String, params: [String: Any]) {
        let targetRequestId = params["request_id"] as? String
        if pendingOperation?.requestId == targetRequestId {
            cancelPendingOperation()
        }

        sendResponse(id: requestId, result: ["ok": true])
    }

    private func handleConnect(requestId: String, params: [String: Any]) {
        performWhenPoweredOn(requestId: requestId) {
            guard self.pendingOperation == nil else {
                self.sendError(id: requestId, code: "invalid_state", message: "Another CoreBluetooth operation is already in progress")
                return
            }

            guard
                let deviceAddress = params["device_address"] as? String,
                let peripheral = self.peripheral(deviceAddress: deviceAddress)
            else {
                self.sendError(id: requestId, code: "not_found", message: "Peripheral not found")
                return
            }

            if peripheral.state == .connected {
                peripheral.delegate = self
                self.sendResponse(id: requestId, result: ["ok": true])
                return
            }

            self.pendingOperation = PendingOperation(requestId: requestId, kind: .connect(deviceAddress))
            self.central.connect(peripheral, options: nil)
        }
    }

    private func handleDisconnect(requestId: String, params: [String: Any]) {
        performWhenPoweredOn(requestId: requestId) {
            guard self.pendingOperation == nil else {
                self.sendError(id: requestId, code: "invalid_state", message: "Another CoreBluetooth operation is already in progress")
                return
            }

            guard
                let deviceAddress = params["device_address"] as? String,
                let peripheral = self.peripheral(deviceAddress: deviceAddress)
            else {
                self.sendError(id: requestId, code: "not_found", message: "Peripheral not found")
                return
            }

            if peripheral.state == .disconnected {
                self.sendResponse(id: requestId, result: ["ok": true])
                return
            }

            self.pendingOperation = PendingOperation(requestId: requestId, kind: .disconnect(deviceAddress))
            self.central.cancelPeripheralConnection(peripheral)
        }
    }

    private func handleDiscoverServices(requestId: String, params: [String: Any]) {
        performWhenPoweredOn(requestId: requestId) {
            guard self.pendingOperation == nil else {
                self.sendError(id: requestId, code: "invalid_state", message: "Another CoreBluetooth operation is already in progress")
                return
            }

            guard
                let deviceAddress = params["device_address"] as? String,
                let peripheral = self.connectedPeripheral(deviceAddress: deviceAddress)
            else {
                self.sendError(id: requestId, code: "invalid_state", message: "Peripheral is not connected")
                return
            }

            peripheral.delegate = self
            self.pendingOperation = PendingOperation(requestId: requestId, kind: .discoverServices(deviceAddress))
            peripheral.discoverServices(nil)
        }
    }

    private func handleDiscoverIncludedServices(requestId: String, params: [String: Any]) {
        performWhenPoweredOn(requestId: requestId) {
            guard self.pendingOperation == nil else {
                self.sendError(id: requestId, code: "invalid_state", message: "Another CoreBluetooth operation is already in progress")
                return
            }

            guard
                let deviceAddress = params["device_address"] as? String,
                let serviceUUID = params["service_uuid"] as? String,
                let service = self.service(deviceAddress: deviceAddress, serviceUUID: serviceUUID)
            else {
                self.sendError(id: requestId, code: "not_found", message: "Service not found")
                return
            }

            guard let peripheral = service.peripheral else {
                self.sendError(id: requestId, code: "invalid_state", message: "Service is detached from its peripheral")
                return
            }

            peripheral.delegate = self
            self.pendingOperation = PendingOperation(
                requestId: requestId,
                kind: .discoverIncludedServices(deviceAddress, self.canonicalUUID(serviceUUID))
            )
            peripheral.discoverIncludedServices(nil, for: service)
        }
    }

    private func handleDiscoverCharacteristics(requestId: String, params: [String: Any]) {
        performWhenPoweredOn(requestId: requestId) {
            guard self.pendingOperation == nil else {
                self.sendError(id: requestId, code: "invalid_state", message: "Another CoreBluetooth operation is already in progress")
                return
            }

            guard
                let deviceAddress = params["device_address"] as? String,
                let serviceUUID = params["service_uuid"] as? String,
                let service = self.service(deviceAddress: deviceAddress, serviceUUID: serviceUUID)
            else {
                self.sendError(id: requestId, code: "not_found", message: "Service not found")
                return
            }

            guard let peripheral = service.peripheral else {
                self.sendError(id: requestId, code: "invalid_state", message: "Service is detached from its peripheral")
                return
            }

            peripheral.delegate = self
            self.pendingOperation = PendingOperation(
                requestId: requestId,
                kind: .discoverCharacteristics(deviceAddress, self.canonicalUUID(serviceUUID))
            )
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }

    private func handleReadCharacteristic(requestId: String, params: [String: Any]) {
        performWhenPoweredOn(requestId: requestId) {
            guard self.pendingOperation == nil else {
                self.sendError(id: requestId, code: "invalid_state", message: "Another CoreBluetooth operation is already in progress")
                return
            }

            guard
                let deviceAddress = params["device_address"] as? String,
                let serviceUUID = params["service_uuid"] as? String,
                let characteristicUUID = params["characteristic_uuid"] as? String,
                let characteristic = self.characteristic(
                    deviceAddress: deviceAddress,
                    serviceUUID: serviceUUID,
                    characteristicUUID: characteristicUUID
                )
            else {
                self.sendError(id: requestId, code: "not_found", message: "Characteristic not found")
                return
            }

            guard let service = characteristic.service, let peripheral = service.peripheral else {
                self.sendError(id: requestId, code: "invalid_state", message: "Characteristic is detached from its peripheral")
                return
            }

            peripheral.delegate = self
            self.pendingOperation = PendingOperation(
                requestId: requestId,
                kind: .readCharacteristic(
                    deviceAddress,
                    self.canonicalUUID(serviceUUID),
                    self.canonicalUUID(characteristicUUID)
                )
            )
            peripheral.readValue(for: characteristic)
        }
    }

    private func handleWriteCharacteristic(requestId: String, params: [String: Any]) {
        performWhenPoweredOn(requestId: requestId) {
            guard self.pendingOperation == nil else {
                self.sendError(id: requestId, code: "invalid_state", message: "Another CoreBluetooth operation is already in progress")
                return
            }

            guard
                let deviceAddress = params["device_address"] as? String,
                let serviceUUID = params["service_uuid"] as? String,
                let characteristicUUID = params["characteristic_uuid"] as? String,
                let dataString = params["data"] as? String,
                let data = Data(base64Encoded: dataString),
                let withResponse = params["with_response"] as? Bool,
                let characteristic = self.characteristic(
                    deviceAddress: deviceAddress,
                    serviceUUID: serviceUUID,
                    characteristicUUID: characteristicUUID
                )
            else {
                self.sendError(id: requestId, code: "not_found", message: "Characteristic not found")
                return
            }

            let type: CBCharacteristicWriteType = withResponse ? .withResponse : .withoutResponse
            guard let service = characteristic.service, let peripheral = service.peripheral else {
                self.sendError(id: requestId, code: "invalid_state", message: "Characteristic is detached from its peripheral")
                return
            }

            peripheral.delegate = self

            if !withResponse && !peripheral.canSendWriteWithoutResponse {
                self.sendError(
                    id: requestId,
                    code: "invalid_state",
                    message: "Peripheral cannot send write without response right now"
                )
                return
            }

            if withResponse {
                self.pendingOperation = PendingOperation(
                    requestId: requestId,
                    kind: .writeCharacteristic(
                        deviceAddress,
                        self.canonicalUUID(serviceUUID),
                        self.canonicalUUID(characteristicUUID)
                    )
                )
            }

            peripheral.writeValue(data, for: characteristic, type: type)

            if !withResponse {
                self.sendResponse(id: requestId, result: ["ok": true])
            }
        }
    }

    private func handleSubscribeCharacteristic(requestId: String, params: [String: Any]) {
        performWhenPoweredOn(requestId: requestId) {
            guard self.pendingOperation == nil else {
                self.sendError(id: requestId, code: "invalid_state", message: "Another CoreBluetooth operation is already in progress")
                return
            }

            guard
                let deviceAddress = params["device_address"] as? String,
                let serviceUUID = params["service_uuid"] as? String,
                let characteristicUUID = params["characteristic_uuid"] as? String,
                let characteristic = self.characteristic(
                    deviceAddress: deviceAddress,
                    serviceUUID: serviceUUID,
                    characteristicUUID: characteristicUUID
                )
            else {
                self.sendError(id: requestId, code: "not_found", message: "Characteristic not found")
                return
            }

            guard let service = characteristic.service, let peripheral = service.peripheral else {
                self.sendError(id: requestId, code: "invalid_state", message: "Characteristic is detached from its peripheral")
                return
            }

            peripheral.delegate = self
            self.pendingOperation = PendingOperation(
                requestId: requestId,
                kind: .subscribeCharacteristic(
                    deviceAddress,
                    self.canonicalUUID(serviceUUID),
                    self.canonicalUUID(characteristicUUID)
                )
            )
            peripheral.setNotifyValue(true, for: characteristic)
        }
    }

    private func handleUnsubscribeCharacteristic(requestId: String, params: [String: Any]) {
        performWhenPoweredOn(requestId: requestId) {
            guard self.pendingOperation == nil else {
                self.sendError(id: requestId, code: "invalid_state", message: "Another CoreBluetooth operation is already in progress")
                return
            }

            guard
                let deviceAddress = params["device_address"] as? String,
                let serviceUUID = params["service_uuid"] as? String,
                let characteristicUUID = params["characteristic_uuid"] as? String,
                let characteristic = self.characteristic(
                    deviceAddress: deviceAddress,
                    serviceUUID: serviceUUID,
                    characteristicUUID: characteristicUUID
                )
            else {
                self.sendError(id: requestId, code: "not_found", message: "Characteristic not found")
                return
            }

            guard let service = characteristic.service, let peripheral = service.peripheral else {
                self.sendError(id: requestId, code: "invalid_state", message: "Characteristic is detached from its peripheral")
                return
            }

            peripheral.delegate = self
            self.pendingOperation = PendingOperation(
                requestId: requestId,
                kind: .unsubscribeCharacteristic(
                    deviceAddress,
                    self.canonicalUUID(serviceUUID),
                    self.canonicalUUID(characteristicUUID)
                )
            )
            peripheral.setNotifyValue(false, for: characteristic)
        }
    }

    private func handleDiscoverDescriptors(requestId: String, params: [String: Any]) {
        performWhenPoweredOn(requestId: requestId) {
            guard self.pendingOperation == nil else {
                self.sendError(id: requestId, code: "invalid_state", message: "Another CoreBluetooth operation is already in progress")
                return
            }

            guard
                let deviceAddress = params["device_address"] as? String,
                let serviceUUID = params["service_uuid"] as? String,
                let characteristicUUID = params["characteristic_uuid"] as? String,
                let characteristic = self.characteristic(
                    deviceAddress: deviceAddress,
                    serviceUUID: serviceUUID,
                    characteristicUUID: characteristicUUID
                )
            else {
                self.sendError(id: requestId, code: "not_found", message: "Characteristic not found")
                return
            }

            guard let service = characteristic.service, let peripheral = service.peripheral else {
                self.sendError(id: requestId, code: "invalid_state", message: "Characteristic is detached from its peripheral")
                return
            }

            peripheral.delegate = self
            self.pendingOperation = PendingOperation(
                requestId: requestId,
                kind: .discoverDescriptors(
                    deviceAddress,
                    self.canonicalUUID(serviceUUID),
                    self.canonicalUUID(characteristicUUID)
                )
            )
            peripheral.discoverDescriptors(for: characteristic)
        }
    }

    private func handleReadDescriptor(requestId: String, params: [String: Any]) {
        performWhenPoweredOn(requestId: requestId) {
            guard self.pendingOperation == nil else {
                self.sendError(id: requestId, code: "invalid_state", message: "Another CoreBluetooth operation is already in progress")
                return
            }

            guard
                let deviceAddress = params["device_address"] as? String,
                let serviceUUID = params["service_uuid"] as? String,
                let characteristicUUID = params["characteristic_uuid"] as? String,
                let descriptorUUID = params["descriptor_uuid"] as? String,
                let descriptor = self.descriptor(
                    deviceAddress: deviceAddress,
                    serviceUUID: serviceUUID,
                    characteristicUUID: characteristicUUID,
                    descriptorUUID: descriptorUUID
                )
            else {
                self.sendError(id: requestId, code: "not_found", message: "Descriptor not found")
                return
            }

            guard
                let characteristic = descriptor.characteristic,
                let service = characteristic.service,
                let peripheral = service.peripheral
            else {
                self.sendError(id: requestId, code: "invalid_state", message: "Descriptor is detached from its peripheral")
                return
            }

            peripheral.delegate = self
            self.pendingOperation = PendingOperation(
                requestId: requestId,
                kind: .readDescriptor(
                    deviceAddress,
                    self.canonicalUUID(serviceUUID),
                    self.canonicalUUID(characteristicUUID),
                    self.canonicalUUID(descriptorUUID)
                )
            )
            peripheral.readValue(for: descriptor)
        }
    }

    private func handleWriteDescriptor(requestId: String, params: [String: Any]) {
        performWhenPoweredOn(requestId: requestId) {
            guard self.pendingOperation == nil else {
                self.sendError(id: requestId, code: "invalid_state", message: "Another CoreBluetooth operation is already in progress")
                return
            }

            guard
                let deviceAddress = params["device_address"] as? String,
                let serviceUUID = params["service_uuid"] as? String,
                let characteristicUUID = params["characteristic_uuid"] as? String,
                let descriptorUUID = params["descriptor_uuid"] as? String,
                let dataString = params["data"] as? String,
                let data = Data(base64Encoded: dataString),
                let descriptor = self.descriptor(
                    deviceAddress: deviceAddress,
                    serviceUUID: serviceUUID,
                    characteristicUUID: characteristicUUID,
                    descriptorUUID: descriptorUUID
                )
            else {
                self.sendError(id: requestId, code: "not_found", message: "Descriptor not found")
                return
            }

            guard
                let characteristic = descriptor.characteristic,
                let service = characteristic.service,
                let peripheral = service.peripheral
            else {
                self.sendError(id: requestId, code: "invalid_state", message: "Descriptor is detached from its peripheral")
                return
            }

            peripheral.delegate = self
            self.pendingOperation = PendingOperation(
                requestId: requestId,
                kind: .writeDescriptor(
                    deviceAddress,
                    self.canonicalUUID(serviceUUID),
                    self.canonicalUUID(characteristicUUID),
                    self.canonicalUUID(descriptorUUID)
                )
            )
            peripheral.writeValue(data, for: descriptor)
        }
    }

    private func performWhenPoweredOn(requestId: String, work: @escaping () -> Void) {
        switch central.state {
        case .poweredOn:
            work()
        case .unknown, .resetting:
            queuedActions.append(QueuedAction(requestId: requestId, work: work))
        case .poweredOff:
            sendError(id: requestId, code: "invalid_state", message: "Bluetooth is powered off")
        case .unauthorized:
            sendError(id: requestId, code: "security", message: bluetoothUnauthorizedMessage())
        case .unsupported:
            sendError(id: requestId, code: "unsupported", message: "CoreBluetooth is not supported on this device")
        @unknown default:
            sendError(id: requestId, code: "unsupported", message: "Unsupported CoreBluetooth state")
        }
    }

    private func failQueuedActions(code: String, message: String) {
        let actions = queuedActions
        queuedActions.removeAll()
        actions.forEach { sendError(id: $0.requestId, code: code, message: message) }
    }

    private func finishScan() {
        central.stopScan()
        scanTimer?.cancel()
        scanTimer = nil

        guard case .scan = pendingOperation?.kind else {
            return
        }

        sendPendingResponse(Array(discoveredDevices.values))
    }

    private func cancelPendingOperation() {
        guard let operation = pendingOperation else {
            return
        }

        cancelSideEffects(for: operation)
        pendingOperation = nil
    }

    private func cancelSideEffects(for operation: PendingOperation) {
        switch operation.kind {
        case .scan:
            central.stopScan()
            scanTimer?.cancel()
            scanTimer = nil
        case .connect(let deviceAddress):
            if let peripheral = peripheral(deviceAddress: deviceAddress) {
                central.cancelPeripheralConnection(peripheral)
            }
        default:
            break
        }
    }

    private func resetOperationTimer() {
        operationTimer?.cancel()
        operationTimer = nil

        guard let operation = pendingOperation else {
            return
        }

        guard case .scan = operation.kind else {
            startOperationTimer(for: operation)
            return
        }
    }

    private func startOperationTimer(for operation: PendingOperation) {
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + operationTimeout)
        timer.setEventHandler { [weak self] in
            self?.expireOperation(requestId: operation.requestId)
        }
        operationTimer = timer
        timer.resume()
    }

    private func expireOperation(requestId: String) {
        guard let operation = pendingOperation, operation.requestId == requestId else {
            return
        }

        cancelSideEffects(for: operation)
        pendingOperation = nil
        sendError(
            id: operation.requestId,
            code: "timeout",
            message: "CoreBluetooth helper timed out waiting for a Bluetooth callback"
        )
    }

    private func sendPendingResponse(_ result: Any) {
        guard let pendingOperation else {
            return
        }

        self.pendingOperation = nil
        sendResponse(id: pendingOperation.requestId, result: result)
    }

    private func sendPendingError(code: String, message: String) {
        guard let pendingOperation else {
            return
        }

        self.pendingOperation = nil
        sendError(id: pendingOperation.requestId, code: code, message: message)
    }

    private func sendResponse(id: String, result: Any) {
        writer.send(["type": "response", "id": id, "result": result])
    }

    private func sendError(id: String, code: String, message: String) {
        writer.send([
            "type": "error",
            "id": id,
            "error": [
                "code": code,
                "message": message
            ]
        ])
    }

    private func sendEvent(name: String, payload: [String: Any]) {
        writer.send(["type": "event", "name": name, "payload": payload])
    }

    private func bluetoothUnauthorizedMessage() -> String {
        "Bluetooth access is not authorized. Enable Bluetooth permissions for the Ruby process in System Settings > Privacy & Security > Bluetooth."
    }

    private func peripheral(deviceAddress: String) -> CBPeripheral? {
        if let peripheral = peripherals[deviceAddress] {
            return peripheral
        }

        guard let identifier = UUID(uuidString: deviceAddress) else {
            return nil
        }

        let retrieved = central.retrievePeripherals(withIdentifiers: [identifier])
        guard let peripheral = retrieved.first else {
            return nil
        }

        peripherals[deviceAddress] = peripheral
        return peripheral
    }

    private func connectedPeripheral(deviceAddress: String) -> CBPeripheral? {
        guard let peripheral = peripheral(deviceAddress: deviceAddress), peripheral.state == .connected else {
            return nil
        }

        return peripheral
    }

    private func service(deviceAddress: String, serviceUUID: String) -> CBService? {
        let key = serviceKey(deviceAddress: deviceAddress, serviceUUID: serviceUUID)
        if let service = services[key] {
            return service
        }

        guard let peripheral = peripheral(deviceAddress: deviceAddress) else {
            return nil
        }

        return Array(peripheral.services ?? []).first { canonicalUUID($0.uuid.uuidString) == canonicalUUID(serviceUUID) }
    }

    private func characteristic(deviceAddress: String, serviceUUID: String, characteristicUUID: String) -> CBCharacteristic? {
        let key = characteristicKey(
            deviceAddress: deviceAddress,
            serviceUUID: serviceUUID,
            characteristicUUID: characteristicUUID
        )
        if let characteristic = characteristics[key] {
            return characteristic
        }

        guard let service = service(deviceAddress: deviceAddress, serviceUUID: serviceUUID) else {
            return nil
        }

        return Array(service.characteristics ?? []).first { canonicalUUID($0.uuid.uuidString) == canonicalUUID(characteristicUUID) }
    }

    private func descriptor(deviceAddress: String, serviceUUID: String, characteristicUUID: String, descriptorUUID: String) -> CBDescriptor? {
        let key = descriptorKey(
            deviceAddress: deviceAddress,
            serviceUUID: serviceUUID,
            characteristicUUID: characteristicUUID,
            descriptorUUID: descriptorUUID
        )
        if let descriptor = descriptors[key] {
            return descriptor
        }

        guard let characteristic = characteristic(
            deviceAddress: deviceAddress,
            serviceUUID: serviceUUID,
            characteristicUUID: characteristicUUID
        ) else {
            return nil
        }

        return Array(characteristic.descriptors ?? []).first { canonicalUUID($0.uuid.uuidString) == canonicalUUID(descriptorUUID) }
    }

    private func cache(service: CBService) {
        guard let context = serviceContext(service) else {
            return
        }

        services[serviceKey(deviceAddress: context.deviceAddress, serviceUUID: context.serviceUUID)] = service
    }

    private func cache(characteristic: CBCharacteristic) {
        guard let context = characteristicContext(characteristic) else {
            return
        }

        characteristics[characteristicKey(
            deviceAddress: context.deviceAddress,
            serviceUUID: context.serviceUUID,
            characteristicUUID: context.characteristicUUID
        )] = characteristic
    }

    private func cache(descriptor: CBDescriptor) {
        guard let context = descriptorContext(descriptor) else {
            return
        }

        descriptors[descriptorKey(
            deviceAddress: context.deviceAddress,
            serviceUUID: context.serviceUUID,
            characteristicUUID: context.characteristicUUID,
            descriptorUUID: context.descriptorUUID
        )] = descriptor
    }

    private func clearCachedObjects(deviceAddress: String) {
        let prefix = "\(deviceAddress.lowercased())|"
        services = services.filter { !$0.key.hasPrefix(prefix) }
        characteristics = characteristics.filter { !$0.key.hasPrefix(prefix) }
        descriptors = descriptors.filter { !$0.key.hasPrefix(prefix) }
        subscribedCharacteristics = subscribedCharacteristics.filter { !$0.hasPrefix(prefix) }
    }

    private func serviceKey(deviceAddress: String, serviceUUID: String) -> String {
        [deviceAddress.lowercased(), canonicalUUID(serviceUUID)].joined(separator: "|")
    }

    private func characteristicKey(deviceAddress: String, serviceUUID: String, characteristicUUID: String) -> String {
        [deviceAddress.lowercased(), canonicalUUID(serviceUUID), canonicalUUID(characteristicUUID)].joined(separator: "|")
    }

    private func descriptorKey(deviceAddress: String, serviceUUID: String, characteristicUUID: String, descriptorUUID: String) -> String {
        [
            deviceAddress.lowercased(),
            canonicalUUID(serviceUUID),
            canonicalUUID(characteristicUUID),
            canonicalUUID(descriptorUUID)
        ].joined(separator: "|")
    }

    private func serializeDevice(peripheral: CBPeripheral, advertisementData: [String: Any], rssi: NSNumber) -> [String: Any] {
        let localName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let serviceUUIDs = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? [])
            .map { canonicalUUID($0.uuidString) }

        var payload: [String: Any] = [
            "address": peripheral.identifier.uuidString.lowercased(),
            "name": localName ?? peripheral.name as Any,
            "services": serviceUUIDs,
            "manufacturer_data": manufacturerDataPayload(advertisementData)
        ]

        if rssi.intValue != 127 {
            payload["rssi"] = rssi.intValue
        }

        return payload
    }

    private func manufacturerDataPayload(_ advertisementData: [String: Any]) -> [String: String] {
        guard
            let data = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data,
            data.count >= 2
        else {
            return [:]
        }

        let companyId = Int(UInt16(data[data.startIndex]) | (UInt16(data[data.startIndex + 1]) << 8))
        let payload = data.dropFirst(2)
        return [String(companyId): Data(payload).base64EncodedString()]
    }

    private func serialize(service: CBService) -> [String: Any] {
        [
            "uuid": canonicalUUID(service.uuid.uuidString),
            "primary": service.isPrimary
        ]
    }

    private func serialize(characteristic: CBCharacteristic) -> [String: Any] {
        [
            "uuid": canonicalUUID(characteristic.uuid.uuidString),
            "properties": characteristicProperties(characteristic.properties)
        ]
    }

    private func serialize(descriptor: CBDescriptor) -> [String: Any] {
        ["uuid": canonicalUUID(descriptor.uuid.uuidString)]
    }

    private func characteristicProperties(_ properties: CBCharacteristicProperties) -> [String: Bool] {
        [
            "broadcast": properties.contains(.broadcast),
            "read": properties.contains(.read),
            "write_without_response": properties.contains(.writeWithoutResponse),
            "write": properties.contains(.write),
            "notify": properties.contains(.notify),
            "indicate": properties.contains(.indicate),
            "authenticated_signed_writes": properties.contains(.authenticatedSignedWrites),
            "extended_properties": properties.contains(.extendedProperties)
        ]
    }

    private func canonicalUUID(_ uuidString: String) -> String {
        let normalized = uuidString.lowercased()

        switch normalized.count {
        case 4:
            return "0000\(normalized)-0000-1000-8000-00805f9b34fb"
        case 8:
            return "\(normalized)-0000-1000-8000-00805f9b34fb"
        default:
            return normalized
        }
    }

    private func descriptorValue(_ value: Any?) -> Data {
        switch value {
        case let data as Data:
            return data
        case let string as String:
            return Data(string.utf8)
        case let number as NSNumber:
            return Data(number.stringValue.utf8)
        case let uuid as CBUUID:
            return Data(canonicalUUID(uuid.uuidString).utf8)
        default:
            return Data()
        }
    }

    private func serviceContext(_ service: CBService) -> (deviceAddress: String, serviceUUID: String)? {
        guard let peripheral = service.peripheral else {
            return nil
        }

        return (
            peripheral.identifier.uuidString.lowercased(),
            canonicalUUID(service.uuid.uuidString)
        )
    }

    private func characteristicContext(_ characteristic: CBCharacteristic) -> (
        deviceAddress: String,
        serviceUUID: String,
        characteristicUUID: String
    )? {
        guard let service = characteristic.service, let serviceContext = serviceContext(service) else {
            return nil
        }

        return (
            serviceContext.deviceAddress,
            serviceContext.serviceUUID,
            canonicalUUID(characteristic.uuid.uuidString)
        )
    }

    private func descriptorContext(_ descriptor: CBDescriptor) -> (
        deviceAddress: String,
        serviceUUID: String,
        characteristicUUID: String,
        descriptorUUID: String
    )? {
        guard
            let characteristic = descriptor.characteristic,
            let characteristicContext = characteristicContext(characteristic)
        else {
            return nil
        }

        return (
            characteristicContext.deviceAddress,
            characteristicContext.serviceUUID,
            characteristicContext.characteristicUUID,
            canonicalUUID(descriptor.uuid.uuidString)
        )
    }
}

Bridge().start()
