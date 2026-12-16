// Calls into this app's own Android code (MainActivity.kt): saving files to
// Download so they survive an uninstall, and the payment capture settings.
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:universal_io/io.dart';

const MethodChannel _channel = MethodChannel("cashew_wise/native");

bool get nativeBridgeAvailable => kIsWeb == false && Platform.isAndroid;

class DownloadFile {
  DownloadFile(
      {required this.id,
      required this.name,
      required this.size,
      required this.modified,
      this.path});
  final int id;
  final String name;
  final int size;
  final DateTime modified;
  // Android 9 and older
  final String? path;
}

// Saves into Download/<subdir> and returns the path shown to the user
Future<String> saveToDownloads({
  required String subdir,
  required String name,
  required Uint8List bytes,
  String mime = "application/octet-stream",
  // Android 9 and older: ask for storage access when it's missing. Off for
  // backups at start up, which shouldn't pop a permission dialog
  bool askPermission = true,
  // With the backup key stored on the phone (see backupEncryption.dart)
  bool encrypt = false,
}) async {
  return (await _channel.invokeMethod<String>("saveToDownloads", {
    "subdir": subdir,
    "name": name,
    "bytes": bytes,
    "mime": mime,
    "askPermission": askPermission,
    "encrypt": encrypt,
  }))!;
}

// Files this app saved in Download/<subdir>
Future<List<DownloadFile>> listDownloads(String subdir) async {
  List<dynamic> files =
      await _channel.invokeMethod<List<dynamic>>("listDownloads", {
            "subdir": subdir,
          }) ??
          [];
  return [
    for (dynamic file in files)
      DownloadFile(
        id: (file["id"] as num).toInt(),
        name: file["name"].toString(),
        size: (file["size"] as num).toInt(),
        modified: DateTime.fromMillisecondsSinceEpoch(
            (file["modified"] as num).toInt()),
        path: file["path"]?.toString(),
      )
  ];
}

Future deleteDownload(DownloadFile file) =>
    _channel.invokeMethod("deleteDownload", {"id": file.id, "path": file.path});

Future<bool> paymentCaptureAccessEnabled() async {
  if (!nativeBridgeAvailable) return false;
  try {
    return await _channel.invokeMethod<bool>("captureAccessEnabled") ?? false;
  } catch (e) {
    return false;
  }
}

Future openPaymentCaptureSettings() =>
    _channel.invokeMethod("openCaptureSettings");

// Android's background job that backs up while the app is closed
Future scheduleNativeAutoBackups(bool enabled) async {
  if (!nativeBridgeAvailable) return;
  try {
    await _channel.invokeMethod("scheduleAutoBackups", {"enabled": enabled});
  } catch (e) {
    print("Couldn't schedule automatic backups: " + e.toString());
  }
}

// This app's page in Android settings
Future openAppInfo() => _channel.invokeMethod("openAppInfo");
