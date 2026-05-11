import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

void main() {
  runApp(const BluetoothCarApp());
}

class BluetoothCarApp extends StatelessWidget {
  const BluetoothCarApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '蓝牙小车控制',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      home: const CarControlScreen(),
    );
  }
}

class CarControlScreen extends StatefulWidget {
  const CarControlScreen({super.key});

  @override
  State<CarControlScreen> createState() => _CarControlScreenState();
}

class _CarControlScreenState extends State<CarControlScreen> {
  BluetoothDevice? _connectedDevice;
  BluetoothCharacteristic? _writeCharacteristic;
  List<ScanResult> _scanResults = [];
  bool _isScanning = false;
  StreamSubscription? _scanSubscription;

  @override
  void initState() {
    super.initState();
    _requestPermissions();
  }

  Future<void> _requestPermissions() async {
    if (Platform.isIOS) {
      await [Permission.bluetooth].request();
    } else {
      await [
        Permission.bluetooth,
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
        Permission.location,
      ].request();
    }
  }

  void _startScan() async {
    if (_isScanning) return;
    
    setState(() {
      _scanResults.clear();
      _isScanning = true;
    });

    _scanSubscription = FlutterBluePlus.scanResults.listen((results) {
      setState(() {
        _scanResults = results;
      });
    });

    await FlutterBluePlus.startScan(timeout: const Duration(seconds: 5));
    
    await Future.delayed(const Duration(seconds: 5));
    setState(() {
      _isScanning = false;
    });
  }

  Future<void> _connectToDevice(BluetoothDevice device) async {
    try {
      await device.connect();
      setState(() {
        _connectedDevice = device;
      });
      
      // 寻找可写的特征值 (Characteristic)
      List<BluetoothService> services = await device.discoverServices();
      for (var service in services) {
        for (var characteristic in service.characteristics) {
          if (characteristic.properties.write || characteristic.properties.writeWithoutResponse) {
            _writeCharacteristic = characteristic;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('连接成功，已找到控制通道！')),
            );
            return;
          }
        }
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('连接失败: $e')),
      );
    }
  }

  void _disconnect() async {
    if (_connectedDevice != null) {
      await _connectedDevice!.disconnect();
      setState(() {
        _connectedDevice = null;
        _writeCharacteristic = null;
      });
    }
  }

  // 发送指令给小车
  void _sendCommand(String command) async {
    if (_writeCharacteristic != null) {
      try {
        // 将字符串转换为字节发送
        List<int> bytes = utf8.encode(command);
        await _writeCharacteristic!.write(bytes, withoutResponse: true);
        print("发送指令: $command");
      } catch (e) {
        print("发送失败: $e");
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('未连接到小车')),
      );
    }
  }

  @override
  void dispose() {
    _scanSubscription?.cancel();
    _disconnect();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('蓝牙小车遥控器'),
        actions: [
          if (_connectedDevice != null)
            IconButton(
              icon: const Icon(Icons.bluetooth_disabled),
              onPressed: _disconnect,
            )
        ],
      ),
      body: Column(
        children: [
          // 状态栏
          Container(
            padding: const EdgeInsets.all(16),
            color: _connectedDevice == null ? Colors.red.shade100 : Colors.green.shade100,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(_connectedDevice == null ? Icons.bluetooth_disabled : Icons.bluetooth_connected),
                const SizedBox(width: 8),
                Text(
                  _connectedDevice == null ? '未连接' : '已连接: ${_connectedDevice!.platformName}',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
          
          // 扫描与设备列表
          if (_connectedDevice == null) ...[
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: ElevatedButton.icon(
                onPressed: _isScanning ? null : _startScan,
                icon: _isScanning ? const CircularProgressIndicator(color: Colors.white) : const Icon(Icons.search),
                label: Text(_isScanning ? '扫描中...' : '扫描蓝牙设备'),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: _scanResults.length,
                itemBuilder: (context, index) {
                  final result = _scanResults[index];
                  final name = result.device.platformName.isNotEmpty 
                      ? result.device.platformName 
                      : '未知设备';
                  return ListTile(
                    title: Text(name),
                    subtitle: Text(result.device.remoteId.toString()),
                    trailing: ElevatedButton(
                      onPressed: () => _connectToDevice(result.device),
                      child: const Text('连接'),
                    ),
                  );
                },
              ),
            ),
          ],

          // 控制面板
          if (_connectedDevice != null) ...[
            Expanded(
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // 前进
                    _buildControlButton(Icons.arrow_upward, 'F', '前进'),
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        // 左转
                        _buildControlButton(Icons.arrow_back, 'L', '左转'),
                        const SizedBox(width: 20),
                        // 停止
                        _buildControlButton(Icons.stop, 'S', '停止', color: Colors.red),
                        const SizedBox(width: 20),
                        // 右转
                        _buildControlButton(Icons.arrow_forward, 'R', '右转'),
                      ],
                    ),
                    const SizedBox(height: 20),
                    // 后退
                    _buildControlButton(Icons.arrow_downward, 'B', '后退'),
                  ],
                ),
              ),
            )
          ]
        ],
      ),
    );
  }

  Widget _buildControlButton(IconData icon, String command, String label, {Color color = Colors.blue}) {
    return GestureDetector(
      // 按下时发送指令
      onTapDown: (_) => _sendCommand(command),
      // 松开时发送停止指令
      onTapUp: (_) => _sendCommand('S'),
      onTapCancel: () => _sendCommand('S'),
      child: Container(
        width: 80,
        height: 80,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Colors.black26,
              blurRadius: 5,
              offset: const Offset(0, 5),
            )
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Colors.white, size: 36),
            Text(label, style: const TextStyle(color: Colors.white, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}
