import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../utils/snackbar.dart';
import 'provisioning_screen.dart';

class BlePairScreen extends StatefulWidget {
  const BlePairScreen({super.key});

  @override
  State<BlePairScreen> createState() => _BlePairScreenState();
}

class _BlePairScreenState extends State<BlePairScreen> {
  final List<ScanResult> _scanResults = [];
  StreamSubscription<List<ScanResult>>? _scanResultsSub;
  StreamSubscription<bool>? _isScanningSub;
  StreamSubscription<BluetoothAdapterState>? _adapterStateSub;

  BluetoothAdapterState _adapterState = BluetoothAdapterState.unknown;
  bool _isScanning = false;
  String? _connectingDeviceId;

  @override
  void initState() {
    super.initState();
    _listenToAdapterState();
    _scanResultsSub = FlutterBluePlus.scanResults.listen(
      (results) {
        if (!mounted) return;
        _scanResults
          ..clear()
          ..addAll(results);
        setState(() {});
      },
      onError: (e) {
        Snackbar.show(ABC.b, prettyException('Scan Error:', e), success: false);
      },
    );

    _isScanningSub = FlutterBluePlus.isScanning.listen((state) {
      if (!mounted) return;
      setState(() => _isScanning = state);
    });

    // Tự động quét khi Bluetooth đã bật
    if (_adapterState == BluetoothAdapterState.on) {
      _startScan();
    }
  }

  void _listenToAdapterState() {
    _adapterStateSub = FlutterBluePlus.adapterState.listen((state) {
      if (!mounted) return;
      setState(() => _adapterState = state);
      // Tự động quét khi Bluetooth vừa được bật
      if (state == BluetoothAdapterState.on && _scanResults.isEmpty) {
        _startScan();
      }
    });
  }

  Future<void> _startScan() async {
    // Chỉ kiểm tra Bluetooth adapter đã bật chưa
    if (_adapterState != BluetoothAdapterState.on) {
      Snackbar.show(
        ABC.b,
        'Vui lòng bật Bluetooth để quét thiết bị',
        success: false,
      );
      return;
    }

    try {
      setState(() {
        _scanResults.clear();
      });

      await FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 15),
        androidUsesFineLocation: false, // Không yêu cầu location
      );

      if (mounted) {
        Snackbar.show(ABC.b, 'Đang quét thiết bị BLE...', success: true);
      }
    } catch (e) {
      if (mounted) {
        Snackbar.show(ABC.b, prettyException('Lỗi quét:', e), success: false);
      }
    }
  }

  Future<void> _connectToDevice(BluetoothDevice device) async {
    setState(() => _connectingDeviceId = device.remoteId.str);
    await FlutterBluePlus.stopScan();
    try {
      await device.connect(license: License.free);
      if (!mounted) return;
      Snackbar.show(ABC.b, 'Pair BLE thành công', success: true);
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => ProvisioningScreen(device: device)),
      );
    } catch (e) {
      Snackbar.show(ABC.b, prettyException('Lỗi kết nối:', e), success: false);
    } finally {
      if (mounted) {
        setState(() => _connectingDeviceId = null);
      }
    }
  }

  Widget _buildBluetoothOff() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.bluetooth_disabled, size: 80, color: Colors.grey),
          const SizedBox(height: 16),
          const Text(
            'Bluetooth đang tắt',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            'Vui lòng bật Bluetooth để quét thiết bị',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, color: Colors.black54),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () async {
              if (Platform.isAndroid) {
                try {
                  await FlutterBluePlus.turnOn();
                } catch (e) {
                  if (mounted) {
                    Snackbar.show(
                      ABC.b,
                      'Vui lòng bật Bluetooth thủ công trong Cài đặt',
                      success: false,
                    );
                  }
                }
              } else {
                if (mounted) {
                  Snackbar.show(
                    ABC.b,
                    'Vui lòng bật Bluetooth trong Cài đặt',
                    success: false,
                  );
                }
              }
            },
            icon: const Icon(Icons.bluetooth),
            label: const Text('Bật Bluetooth'),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultTile(ScanResult result) {
    final name = result.device.platformName.isNotEmpty
        ? result.device.platformName
        : 'Thiết bị không tên';
    final isConnecting = _connectingDeviceId == result.device.remoteId.str;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: ListTile(
        leading: const Icon(Icons.bluetooth, color: Colors.blue),
        title: Text(name),
        trailing: isConnecting
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : ElevatedButton(
                onPressed: () => _connectToDevice(result.device),
                child: const Text('Pair'),
              ),
      ),
    );
  }

  Widget _buildBody() {
    if (_adapterState != BluetoothAdapterState.on) {
      return _buildBluetoothOff();
    }

    if (_scanResults.isEmpty && !_isScanning) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: const [
            Icon(Icons.devices_other, size: 72, color: Colors.grey),
            SizedBox(height: 16),
            Text('Không tìm thấy thiết bị, nhấn QUÉT lại'),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () async => _startScan(),
      child: ListView(
        padding: const EdgeInsets.only(top: 12, bottom: 80),
        children: _scanResults.map(_buildResultTile).toList(),
      ),
    );
  }

  @override
  void dispose() {
    _scanResultsSub?.cancel();
    _isScanningSub?.cancel();
    _adapterStateSub?.cancel();
    FlutterBluePlus.stopScan();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaffoldMessenger(
      key: Snackbar.snackBarKeyB,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Quét và pair thiết bị'),
          actions: [
            if (_isScanning)
              const Padding(
                padding: EdgeInsets.only(right: 16.0),
                child: Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ),
          ],
        ),
        body: _buildBody(),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _startScan,
          icon: const Icon(Icons.refresh),
          label: const Text('Quét lại'),
        ),
      ),
    );
  }
}
