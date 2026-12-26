import 'package:dio/dio.dart';

// Bound the actual HTTP request while the picker waits for confirmation.
Options photoUploadOptions() => Options(
  connectTimeout: const Duration(seconds: 15),
  sendTimeout: const Duration(minutes: 2),
  receiveTimeout: const Duration(seconds: 45),
);
