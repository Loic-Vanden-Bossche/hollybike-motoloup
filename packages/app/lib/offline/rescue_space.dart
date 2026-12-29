import 'package:flutter/services.dart';

const rescueDevice = MethodChannel('com.hollybike/offline_device');

Future<int?> rescueFreeBytes() async {
  try {
    return await rescueDevice.invokeMethod<int>('space');
  } on PlatformException {
    return null;
  } on MissingPluginException {
    return null;
  }
}
