import 'dart:io';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

class PermissionScreen extends StatefulWidget {
  final VoidCallback onPermissionsGranted;

  const PermissionScreen({super.key, required this.onPermissionsGranted});

  @override
  State<PermissionScreen> createState() => _PermissionScreenState();
}

class _PermissionScreenState extends State<PermissionScreen> {
  bool _bluetoothScanGranted = false;
  bool _bluetoothConnectGranted = false;
  bool _locationGranted = false;
  bool _isChecking = false;

  @override
  void initState() {
    super.initState();
    _checkPermissions();
  }

  Future<void> _checkPermissions() async {
    if (!Platform.isAndroid) {
      widget.onPermissionsGranted();
      return;
    }

    setState(() => _isChecking = true);

    print('=== Checking permissions ===');

    final bluetoothScan = await Permission.bluetoothScan.status;
    final bluetoothConnect = await Permission.bluetoothConnect.status;
    final location = await Permission.location.status;

    print('Bluetooth Scan status: $bluetoothScan');
    print('Bluetooth Connect status: $bluetoothConnect');
    print('Location status: $location');

    setState(() {
      _bluetoothScanGranted = bluetoothScan.isGranted;
      _bluetoothConnectGranted = bluetoothConnect.isGranted;
      _locationGranted = location.isGranted;
      _isChecking = false;
    });

    // Nếu tất cả đều được cấp, tự động chuyển
    if (_bluetoothScanGranted && _bluetoothConnectGranted && _locationGranted) {
      print('All permissions granted! Proceeding...');
      widget.onPermissionsGranted();
    } else {
      print('Some permissions missing:');
      if (!_bluetoothScanGranted) print('  - Bluetooth Scan missing');
      if (!_bluetoothConnectGranted) print('  - Bluetooth Connect missing');
      if (!_locationGranted) print('  - Location missing');
    }
  }

  Future<void> _requestBluetoothPermissions() async {
    print('=== Requesting Bluetooth permissions ===');

    final statuses = await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
    ].request();

    print('Bluetooth Scan: ${statuses[Permission.bluetoothScan]}');
    print('Bluetooth Connect: ${statuses[Permission.bluetoothConnect]}');

    setState(() {
      _bluetoothScanGranted =
          statuses[Permission.bluetoothScan]?.isGranted ?? false;
      _bluetoothConnectGranted =
          statuses[Permission.bluetoothConnect]?.isGranted ?? false;
    });

    // Kiểm tra nếu bị deny permanently
    if (statuses[Permission.bluetoothScan]?.isPermanentlyDenied == true ||
        statuses[Permission.bluetoothConnect]?.isPermanentlyDenied == true) {
      _showSettingsDialog('Bluetooth');
      return;
    }

    _checkIfAllGranted();
  }

  Future<void> _requestLocationPermission() async {
    print('=== Requesting Location permission ===');

    final status = await Permission.location.request();

    print('Location: $status');

    setState(() {
      _locationGranted = status.isGranted;
    });

    // Kiểm tra nếu bị deny permanently
    if (status.isPermanentlyDenied) {
      _showSettingsDialog('Location');
      return;
    }

    _checkIfAllGranted();
  }

  void _showSettingsDialog(String permissionName) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Cần cấp quyền $permissionName'),
        content: Text(
          'Quyền $permissionName đã bị từ chối. Vui lòng vào Cài đặt để cấp quyền thủ công.\n\n'
          'Cài đặt → Ứng dụng → Bot App → Quyền',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Đóng'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              await openAppSettings();
              // Kiểm tra lại sau khi mở settings
              Future.delayed(const Duration(seconds: 2), () {
                _checkPermissions();
              });
            },
            child: const Text('Mở Cài đặt'),
          ),
        ],
      ),
    );
  }

  void _checkIfAllGranted() {
    if (_bluetoothScanGranted && _bluetoothConnectGranted && _locationGranted) {
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) {
          widget.onPermissionsGranted();
        }
      });
    }
  }

  Widget _buildPermissionTile({
    required String title,
    required String subtitle,
    required bool isGranted,
    required VoidCallback onRequest,
    required IconData icon,
  }) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: ListTile(
        leading: Icon(
          icon,
          size: 40,
          color: isGranted ? Colors.green : Colors.orange,
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(subtitle),
        trailing: isGranted
            ? const Icon(Icons.check_circle, color: Colors.green, size: 32)
            : ElevatedButton(
                onPressed: onRequest,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Cấp quyền'),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isChecking) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: const [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Đang kiểm tra quyền...'),
            ],
          ),
        ),
      );
    }

    final allGranted =
        _bluetoothScanGranted && _bluetoothConnectGranted && _locationGranted;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 32),
            const Icon(Icons.verified_user, size: 80, color: Colors.blue),
            const SizedBox(height: 16),
            const Text(
              'Cấp quyền cần thiết',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                'App cần các quyền sau để quét thiết bị BLE và mạng Wi-Fi',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
            ),
            const SizedBox(height: 32),
            Expanded(
              child: ListView(
                children: [
                  _buildPermissionTile(
                    title: 'Quét Bluetooth',
                    subtitle: 'Để tìm và kết nối với thiết bị ESP32 qua BLE',
                    isGranted:
                        _bluetoothScanGranted && _bluetoothConnectGranted,
                    onRequest: _requestBluetoothPermissions,
                    icon: Icons.bluetooth_searching,
                  ),
                  _buildPermissionTile(
                    title: 'Vị trí (Location)',
                    subtitle:
                        'Android yêu cầu quyền này để quét Wi-Fi (không thu thập vị trí)',
                    isGranted: _locationGranted,
                    onRequest: _requestLocationPermission,
                    icon: Icons.location_on,
                  ),
                  if (allGranted)
                    Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Card(
                        color: Colors.green.shade50,
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Row(
                            children: const [
                              Icon(
                                Icons.check_circle,
                                color: Colors.green,
                                size: 32,
                              ),
                              SizedBox(width: 16),
                              Expanded(
                                child: Text(
                                  'Tất cả quyền đã được cấp!\nĐang chuyển sang màn hình chính...',
                                  style: TextStyle(
                                    color: Colors.green,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (!allGranted)
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      if (!_bluetoothScanGranted || !_bluetoothConnectGranted) {
                        await _requestBluetoothPermissions();
                      }
                      if (!_locationGranted) {
                        await _requestLocationPermission();
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.verified_user),
                    label: const Text(
                      'CẤP TẤT CẢ QUYỀN',
                      style: TextStyle(fontSize: 16),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
