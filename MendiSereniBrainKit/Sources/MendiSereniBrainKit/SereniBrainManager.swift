//
//  MendiBLE.swift
//  NIRS_EEG
//
//  Created by Theodore Huppert on 8/4/26.
//

import Foundation
import CoreBluetooth
import Combine

public final class EEGManager: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    
    // Shared instance so the device-connect screen and the data acquisition view control the
    // same BLE session instead of each creating (and re-scanning with) their own manager.
    public static let shared = EEGManager()
    
    private var centralManager: CBCentralManager!
    private var peripheral: CBPeripheral?
    
    @Published public var MarkEvent = false
    @Published public var isBluetoothOn = false
    @Published public var connectionStatus = "Disconnected"
    @Published public private(set) var batteryPercent: Int?
    @Published public private(set) var isDeviceInRange = false
    @Published public private(set) var isConnected = false
    @Published public private(set) var deviceInfo = "Not connected"
    
    @Published public var eegdata = [Double]()
    @Published public var accdata = Array(repeating: [Double](), count: 6)
    
    @Published public var collecting = false
    @Published public var eeg_data_cnt = 0
    @Published public var acc_data_cnt = 0
    
    private var dataCharacteristic: CBCharacteristic?
    private var commandCharacteristic: CBCharacteristic?
    
    // UUIDs from Python
    let dataUUID = CBUUID(string: "8653000b-43e6-47b7-9cb0-5fc21d4ae340")
    let commandUUID = CBUUID(string: "8653000c-43e6-47b7-9cb0-5fc21d4ae340")
    private let batteryLevelUUID = CBUUID(string: "2A19")

    let startCommand = Data([
        0x43,0x54,0x52,0x4c,0x00,0x03,0x00,0x03
    ])

    let stopCommand = Data([
       0x43,0x54,0x52,0x4c,0x00,0x03,0x00,0x03
    ])

    public func startCollection() {

            guard let peripheral,
                  let cmd = commandCharacteristic,
                  let dataChar = dataCharacteristic else {
                return
            }

            self.accdata =
              Array(repeating: [Double](), count: 6)
            self.eegdata = [Double]()
        
            self.acc_data_cnt = -1
            self.eeg_data_cnt = -1
        
            collecting = true

            peripheral.setNotifyValue(true,
                                      for: dataChar)

            peripheral.writeValue(startCommand,
                                  for: cmd,
                                  type: .withResponse)
            
        }

    public func stopCollection() {

            collecting = false

            guard let peripheral,
                  let cmd = commandCharacteristic,
                  let dataChar = dataCharacteristic else {
                return
            }

            peripheral.setNotifyValue(false,
                                      for: dataChar)

            peripheral.writeValue(stopCommand,
                                  for: cmd,
                                  type: .withResponse)
        }
    
    override init() {
        super.init()
        // 1. Initialize the Central Manager
        self.centralManager = CBCentralManager(delegate: self, queue: nil)
    }
    
    // 2. REQUIRED: Check the Bluetooth hardware state
    public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn {
            isBluetoothOn = true
            connectionStatus = "Scanning..."
            // 3. Start scanning for peripherals
            // Pass specific CBUUIDs instead of nil to scan for targeted hardware
            centralManager.scanForPeripherals(withServices: nil, options: nil)
        } else {
            isBluetoothOn = false
            isDeviceInRange = false
            connectionStatus = "Bluetooth Unavailable"
        }
    }
    
    // 4. Handle discovered peripherals
    public func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String : Any], rssi RSSI: NSNumber) {
        print("Discovered: \(peripheral.name ?? "Unknown Device")")
        
        // Example logic: Connect to a specific device by matching its name
        if let deviceName = peripheral.name, deviceName.contains("TH21A") {
            isDeviceInRange = true
            // Keep a strong reference to the peripheral, otherwise it gets deallocated
            self.peripheral = peripheral
            self.peripheral?.delegate = self
            
            // Stop scanning to preserve battery life
            centralManager.stopScan()
            
            // 5. Connect to the peripheral
            centralManager.connect(peripheral, options: nil)
            connectionStatus = "Connecting..."
        }
    }
    
    // 6. Handle successful connection
    public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        connectionStatus = "Connected"
        print("Successfully connected!")
        deviceInfo = "EEG connected"
        isConnected = true
        // 7. Optional: Discover services offered by the peripheral
        peripheral.discoverServices(nil)
    }
    
    // 8. Handle connection failures
    public func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        connectionStatus = "Connection Failed"
        print("Failed to connect: \(String(describing: error?.localizedDescription))")
    }
    
    // 9. Handle disconnections
    public func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        connectionStatus = "Disconnected"
        self.peripheral = nil
        isDeviceInRange = false
        self.dataCharacteristic = nil
        self.commandCharacteristic = nil
        self.batteryPercent = nil
        isConnected = false
        deviceInfo = "Not connected"
        print("Disconnected from peripheral")
    }
    
    /// Forgets any current/pending peripheral and restarts scanning. The EEG and fNIRS boards
    /// share a single power switch, so a full reconnect (used when the EEG headset isn't found)
    /// always requires physically power-cycling both devices; this just puts the BLE session
    /// back into a scanning state so the app picks the devices back up once they reboot.
    public func reconnect() {
        if let peripheral {
            centralManager.cancelPeripheralConnection(peripheral)
        }
        self.peripheral = nil
        isDeviceInRange = false
        self.dataCharacteristic = nil
        self.commandCharacteristic = nil
        self.batteryPercent = nil
        isConnected = false
        deviceInfo = "Not connected"
        
        if centralManager.state == .poweredOn {
            connectionStatus = "Scanning..."
            centralManager.scanForPeripherals(withServices: nil, options: nil)
        }
    }
    
    // 10. Handle service discovery (CBPeripheralDelegate)
    public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let services = peripheral.services else { return }
        for service in services {
            print("Discovered service: \(service.uuid)")
            // Optional: Discover characteristics for the service
            peripheral.discoverCharacteristics(nil, for: service)
            
            
        }
        
    }
    public func peripheral(_ peripheral: CBPeripheral,
                        didDiscoverCharacteristicsFor service: CBService,
                        error: Error?) {

            guard let chars = service.characteristics else { return }

            for c in chars {

                if c.uuid == dataUUID {
                    dataCharacteristic = c
                }

                if c.uuid == commandUUID {
                    commandCharacteristic = c
                }

                if c.uuid == batteryLevelUUID {
                    peripheral.readValue(for: c)
                    if c.properties.contains(.notify) {
                        peripheral.setNotifyValue(true, for: c)
                    }
                }
            }
        }
    public func peripheral(_ peripheral: CBPeripheral,
                        didUpdateValueFor characteristic: CBCharacteristic,
                        error: Error?) {

            if characteristic.uuid == batteryLevelUUID {
                guard error == nil, let byte = characteristic.value?.first else { return }
                batteryPercent = min(Int(byte), 100)
                return
            }

            guard characteristic.uuid == dataUUID,
                  let packet = characteristic.value else {
                return
            }

            decodePacket(packet)
        }
    func decodePacket(_ packet: Data) {
        
        
        
         
        DispatchQueue.main.async {
            let decoded = decode_eeg(packet)
            
            let acc = decoded["acc"] ?? []
            let eeg = decoded["eeg"] ?? []
            
            // decode_eeg returns empty arrays for a truncated/malformed packet (e.g. one that
            // arrives right as the BLE link drops) -- skip this sample rather than crashing on
            // an out-of-range index below.
            guard acc.count == 6, eeg.count == 10 else {
                return
            }
            
            let acc_x = acc[0]
            let acc_y = acc[1]
            let acc_z = acc[2]
            let ang_x = acc[3]
            let ang_y = acc[4]
            let ang_z = acc[5]
            
            for i in 0..<10 {
                self.eegdata.append(eeg[i])
                self.eeg_data_cnt = self.eeg_data_cnt + 1
            }
            
            self.accdata[0].append(acc_x)
            self.accdata[1].append(acc_y)
            self.accdata[2].append(acc_z)
            self.accdata[3].append(ang_x)
            self.accdata[4].append(ang_y)
            self.accdata[5].append(ang_z)
            
            
            self.acc_data_cnt = self.acc_data_cnt + 1
           
        }
    }
    
  
}
