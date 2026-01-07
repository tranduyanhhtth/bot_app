import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:wifi_scan/wifi_scan.dart';

import '../utils/extra.dart';
import '../utils/snackbar.dart';

class ProvisioningScreen extends StatefulWidget {
  final BluetoothDevice device;

  const ProvisioningScreen({super.key, required this.device});

  @override
  State<ProvisioningScreen> createState() => _ProvisioningScreenState();
}

class _ProvisioningScreenState extends State<ProvisioningScreen> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _ssidController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _otpController = TextEditingController();

  final String _serviceUuid = '1234';
  final String _customDataCharacteristicUuid = '5678';

  bool _isSending = false;
  BluetoothCharacteristic? _customDataCharacteristic;
  StreamSubscription<List<int>>? _notifySubscription;
  DateTime? _requestStartTime;

  final List<WiFiAccessPoint> _wifiNetworks = [];
  StreamSubscription<List<WiFiAccessPoint>>? _wifiSubscription;
  bool _isWifiScanning = false;

  @override
  void initState() {
    super.initState();
    _prepareConnection();
    _startWifiScan();
  }

  Future<void> _prepareConnection() async {
    try {
      if (widget.device.connectionState ==
          BluetoothConnectionState.disconnected) {
        await widget.device.connectAndUpdateStream(license: License.free);
      }
      try {
        await widget.device.requestMtu(512);
      } catch (e) {
        print(
          "Không thể request MTU (có thể do iOS hoặc thiết bị không hỗ trợ): $e",
        );
      }
      await _discoverServices();
    } catch (e) {
      if (mounted) {
        Snackbar.show(ABC.c, "Lỗi kết nối: $e", success: false);
      }
    }
  }

  Future<void> _discoverServices() async {
    try {
      List<BluetoothService> services = await widget.device.discoverServices();

      for (var service in services) {
        if (service.uuid.toString().toLowerCase().contains(
          _serviceUuid.toLowerCase(),
        )) {
          for (var characteristic in service.characteristics) {
            if (characteristic.uuid.toString().toLowerCase().contains(
              _customDataCharacteristicUuid.toLowerCase(),
            )) {
              setState(() {
                _customDataCharacteristic = characteristic;
              });
              print("Đã tìm thấy Characteristic ghi cấu hình!");
              return;
            }
          }
        }
      }

      if (_customDataCharacteristic == null && mounted) {
        Snackbar.show(
          ABC.c,
          "Không tìm thấy Service/Characteristic phù hợp",
          success: false,
        );
      }
    } catch (e) {
      print("Lỗi discovery: $e");
    }
  }

  Future<void> _startWifiScan() async {
    setState(() => _isWifiScanning = true);

    // Kiểm tra xem có thể quét WiFi không (permissions đã được cấp từ PermissionScreen)
    final canStart = await WiFiScan.instance.canStartScan();
    if (canStart != CanStartScan.yes) {
      if (mounted) {
        String message = 'Không thể quét Wi-Fi';
        if (canStart == CanStartScan.notSupported) {
          message = 'Thiết bị không hỗ trợ quét Wi-Fi';
        } else if (canStart == CanStartScan.noLocationServiceDisabled) {
          message = 'Vui lòng bật Location/GPS trong Cài đặt';
        } else {
          message = 'Vui lòng bật Wi-Fi trong Cài đặt để quét mạng';
        }
        Snackbar.show(ABC.c, message, success: false);
      }
      setState(() => _isWifiScanning = false);
      return;
    }

    // Bước 3: Bắt đầu quét
    try {
      final result = await WiFiScan.instance.startScan();
      if (result) {
        await _listenWifiResults();
      } else {
        if (mounted) {
          Snackbar.show(ABC.c, 'Không thể bắt đầu quét Wi-Fi', success: false);
        }
        setState(() => _isWifiScanning = false);
      }
    } catch (e) {
      if (mounted) {
        Snackbar.show(ABC.c, 'Lỗi quét Wi-Fi: $e', success: false);
      }
      setState(() => _isWifiScanning = false);
    }
  }

  Future<void> _listenWifiResults() async {
    _wifiSubscription ??= WiFiScan.instance.onScannedResultsAvailable.listen((
      result,
    ) {
      if (!mounted) return;
      _wifiNetworks
        ..clear()
        ..addAll(result.where((ap) => ap.ssid.isNotEmpty));
      setState(() => _isWifiScanning = false);
    });

    final canGet = await WiFiScan.instance.canGetScannedResults();
    if (canGet == CanGetScannedResults.yes) {
      final results = await WiFiScan.instance.getScannedResults();
      if (!mounted) return;
      _wifiNetworks
        ..clear()
        ..addAll(results.where((ap) => ap.ssid.isNotEmpty));
      setState(() => _isWifiScanning = false);
    } else {
      if (mounted) {
        Snackbar.show(
          ABC.c,
          'Chưa thể lấy danh sách Wi-Fi: $canGet',
          success: false,
        );
      }
      setState(() => _isWifiScanning = false);
    }
  }

  void _selectNetwork(WiFiAccessPoint ap) {
    _ssidController.text = ap.ssid;
    Snackbar.show(ABC.c, 'Đã chọn SSID ${ap.ssid}', success: true);
  }

  Future<void> _sendData() async {
    if (!_formKey.currentState!.validate()) return;
    if (_customDataCharacteristic == null) {
      Snackbar.show(ABC.c, "Chưa sẵn sàng...", success: false);
      return;
    }

    setState(() {
      _isSending = true;
    });

    _requestStartTime = DateTime.now();

    await _notifySubscription?.cancel();
    await _customDataCharacteristic!.setNotifyValue(true);

    _notifySubscription = _customDataCharacteristic!.lastValueStream.listen((
      value,
    ) async {
      String response = utf8.decode(value);
      print("Firmware response: $response");
      if (response.isEmpty) return;

      if (response == "CHECKING") {
        if (mounted) {
          Snackbar.show(ABC.c, "Đang kiểm tra kết nối...", success: true);
        }
      } else if (response == "SUCCESS") {
        if (mounted) {
          Snackbar.show(ABC.c, "Kết nối thành công!", success: true);
          await _notifySubscription?.cancel();
          // Về home screen (pop tất cả screens)
          Navigator.of(context).popUntil((route) => route.isFirst);
        }
      } else if (response == "FAIL") {
        if (_requestStartTime != null &&
            DateTime.now().difference(_requestStartTime!).inMilliseconds <
                1000) {
          print("Bỏ qua tin nhắn FAIL cũ tồn đọng");
          return;
        }

        if (mounted) {
          Snackbar.show(ABC.c, "Sai mật khẩu hoặc lỗi Wifi!", success: false);
          setState(() => _isSending = false);
          await _notifySubscription?.cancel();
        }
      }
    });

    try {
      Map<String, String> data = {
        "ssid": _ssidController.text.trim(),
        "password": _passwordController.text,
        "otp": _otpController.text.trim(),
      };

      await Future.delayed(const Duration(milliseconds: 100));

      await _customDataCharacteristic!.write(utf8.encode(jsonEncode(data)));
    } catch (e) {
      if (mounted) Snackbar.show(ABC.c, "Lỗi: $e", success: false);
      setState(() => _isSending = false);
      await _notifySubscription?.cancel();
    }
  }

  @override
  void dispose() {
    _wifiSubscription?.cancel();
    _notifySubscription?.cancel();
    _ssidController.dispose();
    _passwordController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  Widget _buildWifiList() {
    if (_isWifiScanning) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Đang quét Wi-Fi...'),
          ],
        ),
      );
    }
    if (_wifiNetworks.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.wifi_off, size: 64, color: Colors.grey),
            const SizedBox(height: 16),
            const Text(
              'Không tìm thấy mạng Wi-Fi',
              style: TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 8),
            const Text(
              'Vui lòng bật Wi-Fi và Location, sau đó nhấn nút refresh',
              style: TextStyle(fontSize: 12, color: Colors.grey),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _startWifiScan,
              icon: const Icon(Icons.refresh),
              label: const Text('Quét lại'),
            ),
          ],
        ),
      );
    }
    return ListView.builder(
      itemCount: _wifiNetworks.length,
      itemBuilder: (context, index) {
        final ap = _wifiNetworks[index];
        // Xác định icon dựa trên signal strength
        IconData icon;
        Color iconColor;
        if (ap.level >= -50) {
          icon = Icons.wifi;
          iconColor = Colors.green;
        } else if (ap.level >= -70) {
          icon = Icons.wifi_2_bar;
          iconColor = Colors.orange;
        } else {
          icon = Icons.wifi_1_bar;
          iconColor = Colors.red;
        }

        return Card(
          margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
          child: ListTile(
            leading: Icon(icon, color: iconColor),
            title: Text(
              ap.ssid,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text('Signal: ${ap.level} dBm'),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () => _selectNetwork(ap),
          ),
        );
      },
    );
  }

  Widget _buildForm() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _ssidController,
            decoration: const InputDecoration(
              labelText: "SSID (tự động điền khi chọn Wi-Fi)",
              prefixIcon: Icon(Icons.wifi),
            ),
            validator: (value) =>
                value == null || value.isEmpty ? "Nhập SSID" : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _passwordController,
            decoration: const InputDecoration(
              labelText: "Password",
              prefixIcon: Icon(Icons.lock),
            ),
            obscureText: true,
            validator: (value) =>
                value == null || value.isEmpty ? "Nhập Password" : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _otpController,
            decoration: const InputDecoration(
              labelText: "OTP",
              prefixIcon: Icon(Icons.key),
            ),
            validator: (value) =>
                value == null || value.isEmpty ? "Nhập OTP" : null,
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: _isSending ? null : _sendData,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue,
                foregroundColor: Colors.white,
              ),
              child: _isSending
                  ? const CircularProgressIndicator(color: Colors.white)
                  : const Text("GỬI CẤU HÌNH", style: TextStyle(fontSize: 16)),
            ),
          ),
          if (_customDataCharacteristic == null)
            const Padding(
              padding: EdgeInsets.only(top: 20),
              child: Text(
                "Đang tìm kiếm Service...",
                style: TextStyle(
                  color: Colors.grey,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ScaffoldMessenger(
      key: Snackbar.snackBarKeyC,
      child: Scaffold(
        appBar: AppBar(
          title: const Text("Cấu hình ESP32"),
          actions: [
            IconButton(
              onPressed: _startWifiScan,
              icon: const Icon(Icons.refresh),
              tooltip: 'Quét lại Wi-Fi',
            ),
          ],
        ),
        body: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Chọn mạng Wi-Fi để thiết bị kết nối, SSID sẽ tự động điền vào form bên dưới.',
                style: TextStyle(color: Colors.black87),
              ),
              const SizedBox(height: 12),
              Expanded(flex: 3, child: _buildWifiList()),
              const SizedBox(height: 12),
              Expanded(
                flex: 4,
                child: SingleChildScrollView(child: _buildForm()),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
