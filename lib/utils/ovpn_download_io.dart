import 'dart:async';
import 'dart:io';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart' show kDebugMode, debugPrint;

Future<String?> downloadOvpnImpl(String user) async {
  final filename = '$user.ovpn';
  String content;
  try {
    final storage = Supabase.instance.client.storage;
    final response = await storage
        .from('client_templates')
        .download('ovpn_template.txt');
    content = String.fromCharCodes(response);
  } catch (e) {
    if (kDebugMode) {
      debugPrint('Failed to load OVPN template from Supabase: $e');
    }
    return null;
  }
  content = content.replaceAll('{{user}}', user);
  try {
    final dir = await Directory.systemTemp.createTemp('geolink_ovpn_');
    final file = File('${dir.path}${Platform.pathSeparator}$filename');
    await file.writeAsString(content);
    try {
      final x = XFile(file.path);
      await Share.shareXFiles([x], text: 'OpenVPN profile');
    } catch (e) {
      if (kDebugMode) {
        debugPrint('sharing failed: $e');
      }
    }
    return file.path;
  } catch (e) {
    if (kDebugMode) {
      debugPrint('io download/share failed: $e');
    }
    return null;
  }
}
