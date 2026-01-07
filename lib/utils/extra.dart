import 'package:flutter_blue_plus/flutter_blue_plus.dart';

extension DeviceConnectionExtras on BluetoothDevice {
  Future<void> connectAndUpdateStream({required License license}) async {
    if (connectionState == BluetoothConnectionState.connected) {
      return;
    }
    await connect(license: license);
  }

  Future<void> disconnectAndUpdateStream({bool queue = true}) async {
    if (connectionState == BluetoothConnectionState.disconnected) {
      return;
    }
    await disconnect(queue: queue);
  }
}
